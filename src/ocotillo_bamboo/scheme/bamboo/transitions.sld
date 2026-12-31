;;> Prepare data in a worker, then replace a scene on the application thread.
(define-library (bamboo transitions)
  (export scene-definition scene-jobs make-scene-director active-scene
          preload-scene! transition-to! cancel-transition! leave-scene!
          transition-state transition-progress transition-opacity transition-error)
  (import (scheme base) (scheme case-lambda) (scheme inexact)
          (ocotillo python) (only queue SimpleQueue) (only threading Event get-ident)
          (only (ocotillo executors) make-bounded-executor executor-submit! executor-shutdown!)
          (only (ocotillo futures) future? future-ready? touch)
          (only (reactive) define-reactive batch current-history)
          (bamboo scene) (only (bamboo application) application-scene on-frame-sync!))
  (begin
    (define-record-type <definition>
      (spec name prepare enter) definition?
      (name name) (prepare prepare) (enter enter))
    (define-record-type <jobs>
      (jobs inputs submit) jobs?
      (inputs inputs) (submit submit))
    ;;> Submit one input at a time on the scene thread. Return an Ocotillo
    ;;> future or #f to retry later. Entry receives results in input order.
    (define (scene-jobs work submit!)
      (unless (and (pair? work) (list? work) (procedure? submit!))
        (error "expected a nonempty job list and a submission procedure"))
      (jobs (list-copy work) submit!))
    ;;> Prepare is a scene-jobs plan or a procedure taking report! and
    ;;> cancelled?. Enter receives a hidden scene and the returned data.
    (define (scene-definition id prepare enter)
      (unless (and (symbol? id) (or (procedure? prepare) (jobs? prepare)) (procedure? enter))
        (error "expected a scene name, preparation and entry procedures"))
      (spec id prepare enter))

    ;; Only the current ticket can reach the scene thread. An abandoned
    ;; producer can finish without touching the director or its successor.
    (define-record-type <ticket>
      (ticket definition cancel poll data) ticket?
      (definition destination) (cancel stop!) (poll poll set-poll!) (data result set-result!))
    (define (local-ticket spec pool)
      (let ((prepare! (prepare spec)) (stop (Event)) (q (SimpleQueue)) (job #f))
        (define (producer)
          ;; Bound notifications even for generators reporting every vertex.
          (define last -1)
          (define (cancelled?) (call-method stop 'is-set))
          (define (report! value)
            (unless (and (real? value) (finite? value) (<= 0 value 1))
              (error "expected scene progress from zero through one" value))
            (let ((bucket (floor (* 100 value))))
              (when (and (> bucket last) (not (cancelled?)))
                (set! last bucket)
                (.put q value))))
          (and (not (cancelled?)) (prepare! report! cancelled?)))
        (define (step! report! done!)
          (unless job (set! job (executor-submit! pool producer 0)))
          (let loop ()
            (unless (.empty q) (report! (.get q #f)) (loop)))
          (when (and job (future-ready? job)) (done! (touch job))))
        (ticket spec (lambda () (.set stop)) step! #f)))

    ;; The application owns the pool. Retiring this ticket simply drops
    ;; its future. Neither cancellation nor shutdown affects other clients.
    (define (jobs-ticket spec)
      (let* ((plan (prepare spec)) (todo (inputs plan)) (total (length todo))
             (completed 0) (results '()) (job #f))
        (define (step! report! done!)
          (when (and job (future-ready? job))
            (set! results (cons (touch job) results))
            (set! job #f)
            (set! todo (cdr todo))
            (set! completed (+ completed 1))
            (report! (/ completed total)))
          ;; At most one admission per frame, even for cached futures.
          (cond ((null? todo) (done! (reverse results)))
                ((not job)
                 (set! job ((submit plan) (car todo)))
                 (unless (or (not job) (future? job))
                   (error "expected a future or #f from scene job submission")))))
        (ticket spec (lambda () #f) step! #f)))

    (define-record-type <director>
      (director request cancel leave current state progress opacity failure) director?
      (request request) (cancel cancel-transition) (leave leave)
      (current current) (state state-of) (progress progress-of)
      (opacity opacity-of) (failure failure-of))
    (define (active-scene d) ((current d)))
    (define (transition-state d) ((state-of d)))
    (define (transition-progress d) ((progress-of d)))
    (define (transition-opacity d) ((opacity-of d)))
    (define (transition-error d) ((failure-of d)))
    ;;> Prepare one destination without constructing native resources.
    (define (preload-scene! d spec) ((request d) spec #f))
    ;;> Switch after preparation. Optional seconds span both halves of a
    ;;> fade. Present transition-opacity in a persistent layer of your choice.
    (define transition-to!
      (case-lambda
        ((d spec) (transition-to! d spec 0.))
        ((d spec seconds)
         (unless (and (real? seconds) (finite? seconds) (>= seconds 0))
           (error "invalid transition duration" seconds))
         ((request d) spec seconds))))
    (define (cancel-transition! d) ((cancel-transition d)))
    (define (leave-scene! d) ((leave d)))

    ;;> Own one active child scene and at most one pending destination.
    (define (make-scene-director app)
      ;; The director can outlive any document edit open during scene changes.
      (parameterize ((current-history #f)) (new-director app)))
    (define (new-director app)
      (define owner (get-ident))
      (define parent (application-scene app))
      (define pool (make-bounded-executor 1 0))
      (define-reactive active #f)
      (define-reactive state 'idle)
      (define-reactive progress 0.)
      (define-reactive opacity 0.)
      (define-reactive failure #f)
      (define pending #f)
      (define duration #f)
      (define unsubscribe #f)
      (define busy? #f)
      (define (check!)
        (unless (= owner (get-ident)) (error "expected the scene thread"))
        (when (or busy? (eq? state 'closed)) (error "director unavailable" state)))
      (define (sleep!)
        (when unsubscribe (unsubscribe) (set! unsubscribe #f)))
      (define (abandon!)
        (when pending
          ((stop! pending))
          (set! pending #f))
        (sleep!)
        (set! opacity 0.)
        (set! progress 0.)
        (set! failure #f))
      (define (cancel!)
        (check!)
        (batch (abandon!) (set! state 'idle)))
      (define (leave!)
        (check!)
        (batch
          (abandon!)
          (let ((old active))
            (set! active #f)
            (set! state 'idle)
            (when old (dispose! old)))))
      (define (close!)
        (batch
          (abandon!)
          (set! state 'closed)
          ;; No join on the frame thread. The job owns only detached data.
          (executor-shutdown! pool)
          (let ((old active))
            (set! active #f)
            (when old (dispose! old)))))
      (define (finish!)
        (sleep!)
        (set! state 'idle)
        (set! opacity 0.))
      (define (install!)
        (let* ((spec (destination pending)) (data (result pending))
               (old active) (next (make-scene (scene-root parent) (symbol->string (name spec)))))
          (guard (e (else (guard (ignored (else #f)) (dispose! next)) (raise e)))
            (call-method (scene-root next) 'hide)
            ((enter spec) next data)
            (when (scene-disposed? next) (error "scene disposed during entry"))
            (call-method (scene-root next) 'show))
          (set! active next)
          (set! pending #f)
          ;; After commit, retiring the previous scene cannot roll back
          ;; the new one. Still surface any cleanup failure to its owner.
          (when old (guard (e (else (set! failure e))) (dispose! old)))
          (if (zero? duration) (finish!) (set! state 'revealing))))
      (define (poll!)
        (when (poll pending)
          ((poll pending)
           (lambda (value) (set! progress value))
           (lambda (data) (set-result! pending data) (set-poll! pending #f))))
        (unless (poll pending)
          (set! progress 1.)
          (cond ((not duration) (sleep!) (set! state 'ready))
                ((zero? duration) (install!))
                (else (set! state 'covering)))))
      (define (tick! dt)
        (batch
          (dynamic-wind
            (lambda () (set! busy? #t))
            (lambda ()
              (guard (e (else (abandon!) (set! failure e) (set! state 'failed)))
                (case state
                  ((loading preloading) (poll!))
                  ((covering)
                   (set! opacity (min 1. (+ opacity (/ (* 2. dt) duration))))
                   (when (= 1 opacity) (install!)))
                  ((revealing)
                   (set! opacity (max 0. (- opacity (/ (* 2. dt) duration))))
                   (when (zero? opacity) (finish!))))))
            (lambda () (set! busy? #f)))))
      (define (start! definition seconds)
        (check!)
        (unless (definition? definition) (error "expected a scene definition"))
        (batch
          (unless (and pending (eq? definition (destination pending)))
            (abandon!)
            (set! pending (if (jobs? (prepare definition))
                              (jobs-ticket definition)
                              (local-ticket definition pool))))
          (set! duration seconds)
          (set! opacity 0.)
          (set! state (if seconds 'loading 'preloading))
          (unless unsubscribe
            (set! unsubscribe (on-frame-sync! app tick! "Scene transition")))))
      (on-dispose! parent close!)
      (director start! cancel! leave! (lambda () active) (lambda () state)
                (lambda () progress) (lambda () opacity) (lambda () failure)))))
