(define-library (bamboo application)
  (export open-tool-window! tool-window? application-button-throwers application-key-prefix make-application title size output-mode coordinate-system borrow-host
          open-application! close-application! application-host application-scene
          application-output application-camera application-lens application-display-scale
          on-update! on-frame! on-frame-sync! after-paint! set-paused! advance! request-stop! step! run!
          before-stop! application-has-stop-checks? reset-elapsed-time!)
  (import (scheme base) (only (bamboo private live) schedule-development!) (scheme inexact) (srfi 211 syntax-case)
          (only (scheme process-context) get-environment-variable) (only (srfi 1) filter every)
          (only (scheme write) display)
          (srfi 177) (ocotillo python) (only importlib import-module)
          (only builtins hasattr len) (only sys platform)
          (only (ocotillo scheduler) make-scheduler scheduler-required?)
          (only ocotillo.scheduler ScheduledHandler)
          (only queue SimpleQueue) (only time monotonic) (bamboo scene) (bamboo profile))
  (begin
    (define-record-type <option>
      (option name value) option?
      (name option-name) (value option-value))
    (define (title text)
      (unless (and (string? text) (positive? (string-length text))
                   (not (memv #\newline (string->list text)))
                   (not (memv #\return (string->list text))))
        (error "expected a single-line window title"))
      (option 'title text))
    (define (size width height)
      (unless (and (exact-integer? width) (positive? width)
                   (exact-integer? height) (positive? height))
        (error "expected positive window dimensions"))
      (option 'size (cons width height)))
    (define (output-mode mode)
      (unless (memq mode '(offscreen onscreen)) (error "unknown output mode" mode))
      (option 'mode mode))
    (define (coordinate-system axes)
      (unless (memq axes '(z-up y-up-left)) (error "unsupported coordinate system" axes))
      (option 'axes axes))
    (define (borrow-host host)
      (unless host (error "expected an existing ShowBase"))
      (option 'borrow host))

    (define-record-type <application>
      (new-app options state host scene page scale task subscriptions paused stopped dispatching stepping failure children checks checking pending)
      application?
      (pending pending-paint set-pending-paint!)
      (checks stop-checks set-stop-checks!)
      (checking checking-stop? set-checking-stop!)
      (children children set-children!)
      (options options set-options!)
      (state state set-state!)
      (host host-of set-host!)
      (scene scene-of set-scene!)
      (page page-of set-page!)
      (scale scale-of set-scale!)
      (task task-of set-task!)
      (subscriptions subscriptions set-subscriptions!)
      (paused paused? set-paused-state!)
      (stopped stopped? stop!)
      (dispatching dispatching? set-dispatching!)
      (stepping stepping? set-stepping!)
      (failure failure-of set-failure!))

    (define (make-application . settings)
      (let ((config '()))
        (for-each
          (lambda (setting)
            (unless (option? setting) (error "unknown application option" setting))
            (let ((key (option-name setting)))
              (when (assq key config) (error "duplicate application option" key))
              (set! config (cons (cons key (option-value setting)) config))))
          settings)
        (when (and (assq 'borrow config)
                   (or (assq 'size config) (assq 'title config) (assq 'mode config)))
          (error "borrowed host owns its window settings"))
        (new-app config 'new #f #f #f 1. #f '() #f #f #f #f #f '() '() #f '())))

    (define (setting app name fallback)
      (let ((item (assq name (options app))))
        (if item (cdr item) fallback)))
    (define (require-open app)
      (unless (eq? 'open (state app)) (error "application is not open")))
    (define (application-host app) (require-open app) (host-of app))
    (define (application-scene app) (require-open app) (scene-of app))
    (define (application-output app)
      (require-open app)
      (or (setting app 'tool-output #f) (attribute-ref (host-of app) 'win)))
    ;;> Native window pixels per logical unit at startup, before UI fitting.
    (define (application-display-scale app) (require-open app) (scale-of app))
    (define (application-camera app)
      (when (tool-window? app) (error "tool windows have no default camera"))
      (attribute-ref (application-host app) 'camera))
    (define (application-lens app)
      (when (tool-window? app) (error "tool windows have no default lens"))
      (call-method (attribute-ref (application-host app) 'camNode) 'get-lens))
    (define (set-paused! app value)
      (require-open app)
      (unless (boolean? value) (error "expected a pause flag"))
      (set-paused-state! app value))
    ;;> Return whether any ordinary quit checks are currently registered.
    (define (application-has-stop-checks? app) (pair? (stop-checks app)))
    ;;> Run a synchronous check before a requested stop. Return #f or raise
    ;;> to keep running. The result of registration cancels the check.
    (define (before-stop! app check)
      (require-open app)
      (unless (procedure? check) (error "expected a stop check"))
      (let ((entry (list check)))
        (set-stop-checks! app (append (stop-checks app) (list entry)))
        (lambda ()
          (set-stop-checks! app (filter (lambda (item) (not (eq? item entry))) (stop-checks app))))))

    ;;> Return #t if the stop was accepted. An optional final action runs
    ;;> once after all checks succeed, before dispatch stops.
    (define (request-stop! app . accepted)
      (define (approve? entry)
        (guard (e (else
                    (display (string-append "Bamboo stop cancelled: " (str e) "\n")
                             (current-error-port))
                    #f))
          ((car entry))))
      (require-open app)
      (unless (or (null? accepted) (and (null? (cdr accepted)) (procedure? (car accepted))))
        (error "expected one stop action"))
      (cond ((stopped? app) #t)
            ((checking-stop? app) #f)
            (else
              (dynamic-wind
                (lambda () (set-checking-stop! app #t))
                (lambda ()
                  (and (every approve? (stop-checks app))
                       (begin
                         (when (pair? accepted) ((car accepted)))
                         (stop! app #t)
                         #t)))
                (lambda () (set-checking-stop! app #f))))))

    ;; The list changes only on registration and cancellation. Clearing
    ;; a slot also cancels it in a dispatch already walking the old list.
    (define-record-type <subscription>
      (subscribe always callback close) subscription?
      (always always?) (callback callback set-callback!) (close close-of set-close!))
    (define (cancel-entry! entry)
      (let ((close (close-of entry)))
        (set-callback! entry #f)
        (set-close! entry #f)
        (when close (close))))

    ;; Each subscription can park once. Only the owner consumes the queue
    ;; and manages its deadline. Workers only post a notification.
    (define (scheduled-entry always proc name)
      (let ((ready (SimpleQueue)) (deadline #f) (expire #f) (failure #f))
        (define (later seconds callback)
          (set! deadline (+ (monotonic) seconds))
          (set! expire callback)
          (lambda () (set! deadline #f) (set! expire #f)))
        (let* ((scheduler (make-scheduler ready.put ready.put later))
               (handler (call/kw ScheduledHandler scheduler (worker-producers #t))))
          ;; Raise in the dispatcher's context, including after a resume.
          (define (invoke dt)
            (guard (e (else (set! failure (list e)))) (proc dt)))
          (define (turn dt)
            (cond ((zero? (len handler.pending)) (handler (lambda () (invoke dt))))
                  ((not (.empty ready)) ((.get ready #f)))
                  ((and deadline (>= (monotonic) deadline)) (expire)))
            (when failure
              (let ((e (car failure)))
                (set! failure #f)
                (raise e))))
          (subscribe always (frame-callback turn name) handler.close))))
    (define callbacks-timer (make-timer "App:Bamboo:Callbacks"))
    ;; Wrap only named callbacks at registration. Dispatch needs no per-entry
    ;; timer lookup, and canceling the entry releases its timer as well.
    (define (frame-callback proc name)
      (cond ((null? name) proc)
            ((and (null? (cdr name)) (string? (car name)) (positive? (string-length (car name))))
             (let ((timer (make-timer (string-append "App:Bamboo:Callbacks:" (car name)))))
               (lambda (dt) (with-timer timer (proc dt)))))
            (else (error "expected one nonempty callback name" name))))
    (define (register! app always proc name synchronous?)
      (require-open app)
      (unless (procedure? proc) (error "expected a frame procedure"))
      (let ((entry (if (or synchronous? (string=? platform "emscripten") (not (scheduler-required? proc)))
                       (subscribe always (frame-callback proc name) #f)
                       (scheduled-entry always proc name))))
        (set-subscriptions! app (append (subscriptions app) (list entry)))
        (lambda ()
          (when (callback entry)
            (set-subscriptions! app (filter (lambda (item) (not (eq? entry item)))
                                            (subscriptions app)))
            (cancel-entry! entry)))))
    (define (register-frame! app proc . name) (register! app #t proc name #f))
    (define (on-update! app proc . name) (register! app #f proc name #f))
    ;;> Register a frame callback that always completes synchronously.
    ;;> No scheduler is installed. Use on-frame! for code that can await.
    (define (on-frame-sync! app proc . name) (register! app #t proc name #t))

    ;; A detached batch keeps callbacks registered during dispatch for the
    ;; next draw. Tool windows share their owner's graphics engine.
    (define (after-paint! app action)
      (require-open app)
      (unless (procedure? action) (error "expected after-paint callback"))
      (set-pending-paint! app (cons action (pending-paint app))))
    (define (waiting? app)
      (or (pair? (pending-paint app))
          (not (every (lambda (a) (null? (pending-paint a))) (children app)))))
    (define (await-host-draw! app)
      ;; Borrowers never render shared outputs. Register a one-shot task
      ;; after ShowBase's igLoop and retire it on early close.
      (when (and (waiting? app) (not (task-of app)))
        (set-task! app
          (call-method (attribute-ref (host-of app) 'taskMgr) 'add
            (lambda (task)
              (set-task! app #f)
              (dynamic-wind
                (lambda () (set-dispatching! app #t))
                (lambda () (finish-paint! app #f))
                (lambda () (set-dispatching! app #f)))
              (attribute-ref task 'done))
            "bamboo-after-paint" 55))))
    (define (finish-paint! app manual?)
      (when (and (not (stopped? app)) (waiting? app))
        (let ((engine (attribute-ref (host-of app) 'graphicsEngine)))
          ;; A standalone advance has no ShowBase draw task.
          (when manual? (call-method engine 'render-frame))
          (call-method engine 'sync-frame)
          (call-method engine 'flip-frame))
        (let ((batches (map (lambda (a)
                              (let ((batch (reverse (pending-paint a))))
                                (set-pending-paint! a '())
                                (cons a batch))) (cons app (children app)))))
          (for-each
            (lambda (batch)
              (for-each (lambda (run)
                          (when (and (eq? 'open (state (car batch)))
                                     (not (stopped? (car batch)))) (run)))
                        (cdr batch)))
            batches))))
    (define (advance! app seconds)
      (require-open app)
      (unless (and (real? seconds) (finite? seconds) (>= seconds 0))
        (error "expected finite nonnegative seconds" seconds))
      (when (dispatching? app) (error "recursive frame dispatch"))
      (dynamic-wind
        (lambda () (set-dispatching! app #t))
        (lambda ()
          (with-timer callbacks-timer
            (for-each
              (lambda (entry)
                (let ((proc (callback entry)))
                  (when (and proc (not (stopped? app))
                             (or (always? entry) (not (paused? app))))
                    (proc seconds))))
              (subscriptions app)))
          (unless (or (stepping? app) (tool-window? app))
            (if (setting app 'borrow #f) (await-host-draw! app) (finish-paint! app #t))))
        (lambda () (set-dispatching! app #f))))

    (define (step! app)
      (require-open app)
      (when (setting app 'borrow #f) (error "only the host may step Panda"))
      (when (or (stepping? app) (dispatching? app)) (error "recursive application step"))
      (unless (stopped? app)
        (dynamic-wind
          (lambda () (set-stepping! app #t))
          (lambda ()
            (call-method (attribute-ref (host-of app) 'taskMgr) 'step)
            (let ((failure (failure-of app)))
              (when failure
                (set-failure! app #f)
                (raise (car failure))))
            (finish-paint! app #f))
          (lambda () (set-stepping! app #f)))))
    (define (run! app)
      (require-open app)
      (let loop () (unless (stopped? app) (step! app) (loop))))

    ;; Match TaskManager.run's reset after a long pause. The task clock, not
    ;; a browser timestamp or a capped callback dt, owns elapsed time.
    (define (reset-elapsed-time! app)
      (require-open app)
      (when (setting app 'borrow #f) (error "only the host may reset Panda's clock"))
      (when (or (stepping? app) (dispatching? app))
        (error "cannot reset elapsed time during a frame"))
      (let* ((host (host-of app))
             (clock (attribute-ref (attribute-ref host 'taskMgr) 'globalClock))
             (time (call-method clock 'get-frame-time))
             (delta (- time (call-method clock 'get-real-time))))
        (call-method clock 'set-real-time time)
        (call-method (attribute-ref host 'messenger) 'send
          "resetClock" (list->python-list (list delta)))))

    ;; Delay Panda imports until opening. Scope startup overrides to the
    ;; owned session so later hosts can choose their own configuration.
    (define (core name) (attribute-ref (import-module "panda3d.core") name))
    (define (configure-display! app)
      (define page (page-of app))
      (define dims (setting app 'size '(800 . 600)))
      (define (pixels n) (number->string (exact (round (* n (scale-of app))))))
      (when (and (string=? platform "darwin")
                 (>= (call-method (core 'PandaSystem) 'get-minor-version) 11))
        ;; The macOS development build can abort in the PStats writer thread.
        (when (and (string=? (call-method (core 'PandaSystem) 'get-git-commit)
                             "86d0376054173b993a3d329a36fb7e994a12b880")
                   (not (call-method ((core 'ConfigVariableBool) "pstats-threaded-write") 'has-value)))
          (call-method page 'make-declaration "pstats-threaded-write" "false"))
        (when (eq? (setting app 'mode 'onscreen) 'onscreen)
          ;; With dpi-aware enabled Cocoa takes pixel dimensions. Query the
          ;; display before ShowBase opens the window to avoid a resize flash.
          (unless (call-method ((core 'ConfigVariableBool) "dpi-aware") 'has-value)
            (call-method page 'make-declaration "dpi-aware" "true"))
          (let* ((selection (call-method (core 'GraphicsPipeSelection) 'get-global-ptr))
                 (pipe (call-method selection 'make-default-pipe)))
            (unless (none? pipe)
              (let ((zoom (call-method pipe 'get-display-zoom)))
                (when (> zoom 0) (set-scale! app zoom)))))))
      (call-method page 'make-declaration "win-size"
        (str (string-append (pixels (car dims)) " " (pixels (cdr dims))))))
    (define (start-host! app)
      (let ((builtins (import-module "builtins")))
        (when (hasattr builtins "base") (error "ShowBase already exists, use borrow-host"))
        (set-page! app
          ((core 'loadPrcFileData) "bamboo"
           (str (string-append "window-title " (setting app 'title "Bamboo")
                               "\ncoordinate-system " (symbol->string (setting app 'axes 'z-up))))))
        (configure-display! app)
        (let ((constructor (attribute-ref (import-module "direct.showbase.ShowBase") 'ShowBase)))
          (guard (failure
                   (else
                     (when (hasattr builtins "base") (set-host! app (attribute-ref builtins 'base)))
                     (raise failure)))
            (set-host! app
              (call/kw constructor (windowType (str (symbol->string (setting app 'mode 'onscreen))))))))
        (call-method (host-of app) 'disable-mouse)
        ;; Cocoa may process Quit inside renderFrame. Defer closing the
        ;; native window until the owner has stepped out of the draw loop.
        (let* ((host (host-of app)) (win (attribute-ref host 'win)))
          (define (finish!)
            ;; Returning from userExit does not end the current Panda step.
            (when (request-stop! app)
              (call-method (attribute-ref host 'taskMgr) 'remove "igLoop")))
          (attribute-set! host 'finalizeExit finish!)
          (when (and (string=? platform "darwin") (hasattr win "set_close_request_event"))
            (call-method host 'accept "bamboo-close-request" (lambda () (call-method host 'userExit)))
            (call-method win 'set-close-request-event "bamboo-close-request")))))

    (define (validate-axes! app)
      (let ((axes (setting app 'axes (if (setting app 'borrow #f) #f 'z-up))))
        (when (and axes (not (= ((core 'getDefaultCoordinateSystem))
                                (core (if (eq? axes 'z-up) 'CS-zup-right 'CS-yup-left)))))
          (error "incompatible host coordinate system" axes))))

    (include "tool-window.scm")
    (define (open-application! app)
      (unless (eq? (state app) 'new) (error "application already opened or closed"))
      (let ((borrowed (setting app 'borrow #f)))
        (set-state! app 'opening)
        (guard (failure (else (close-application! app) (raise failure)))
          (if borrowed (set-host! app borrowed) (start-host! app))
          (validate-axes! app)
          (let ((host (host-of app)))
            (when (none? (attribute-ref host 'win)) (error "host has no graphics output"))
            (set-scene! app (make-scene (if (tool-window? app) ((core 'NodePath) "Window")
                                             (attribute-ref host 'render)) "bamboo"))
            (unless borrowed
              ;; After Panda input events and before the normal draw task.
              (let ((clock (attribute-ref (attribute-ref host 'taskMgr) 'globalClock)))
                (set-task! app
                  (call-method (attribute-ref host 'taskMgr) 'add
                    (lambda (task)
                      ;; Panda removes a task that raises. Report the error
                      ;; from step! once control returns to Scheme.
                      (guard (e (else (set-failure! app (list e))))
                        (advance! app (call-method clock 'get-dt)))
                      (attribute-ref task 'cont))
                    "bamboo-update" 0)))))
          (set-state! app 'open)
          (unless (setting app 'borrow #f)
            (schedule-development! app (application-scene app) on-frame-sync!))
          app)))

    (define (close-application! app)
      (when (or (dispatching? app) (stepping? app))
        (error "use request-stop! during a frame"))
      (unless (memq (state app) '(closing closed))
        (let ((errors '()))
          (define (attempt proc)
            (guard (e (else (set! errors (cons e errors)))) (proc)))
          (set-state! app 'closing)
          (set-pending-paint! app '())
          (set-stop-checks! app '())
          (for-each (lambda (entry) (attempt (lambda () (cancel-entry! entry))))
                    (subscriptions app))
          (set-subscriptions! app '())
          (when (task-of app) (attempt (lambda () (call-method (task-of app) 'remove))))
          (for-each (lambda (child) (attempt (lambda () (close-application! child)))) (children app))
          (set-children! app '())
          (when (scene-of app) (attempt (lambda () (dispose! (scene-of app)))))
          (when (and (host-of app) (not (setting app 'borrow #f)))
            (attempt (lambda () (call-method (host-of app) 'destroy))))
          (when (page-of app) (attempt (lambda () ((core 'unloadPrcFile) (page-of app)))))
          (set-options! app '())
          (set-failure! app #f)
          (set-host! app #f)
          (set-task! app #f)
          (set-scene! app #f)
          (set-page! app #f)
          (set-state! app 'closed)
          (unless (null? errors) (error "application cleanup failed" (reverse errors))))))

    ;; Keep procedural syntax last so it does not split the compiler’s definition batch.
    ;; Keep the original registration and scheduler across library edits.
    ;; Factories and higher-order calls still supply a single procedure value.
    (define-syntax on-frame!
      (lambda (form)
        (syntax-case form ()
          ((_ app handler name ...)
           (identifier? #'handler)
           #'(register-frame! app
               (if (and (equal? (get-environment-variable "BAMBOO_DEV") "1")
                        (procedure? handler))
                   (lambda (dt) (handler dt))
                   handler)
               name ...))
          ((_ args ...) #'(register-frame! args ...))
          (_ #'register-frame!))))))
