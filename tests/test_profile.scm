;; A local text-stats server shows which PStats collectors Bamboo runs.
(import (scheme base) (scheme process-context) (scheme vector f32) (scheme vector u32)
        (srfi 64) (srfi 177) (ocotillo python)
        (only operator contains getitem) (only builtins tuple) (only pathlib Path)
        (only socket socket) (only importlib.resources files) (only sys platform)
        (only subprocess Popen DEVNULL)
        (only tempfile TemporaryDirectory) (only time sleep)
        (only panda3d.core loadPrcFileData PStatClient PStatCollector)
        (bamboo profile) (bamboo scene) (bamboo application) (bamboo mesh))

(test-begin "profile")
(define results (test-runner-current))
(test-equal "off by default" #f (profiling-enabled?))
(test-error "empty timer name" #t (make-timer ""))
(test-error "timer name must be a string" #t (make-timer 'work))
(define work (make-timer "App:Test:Work"))
(test-equal "value passes through while off" 7 (with-timer work (+ 3 4)))
;; This test connects before the application opens. Use the synchronous
;; writer here too, avoiding the mutex assertion in macOS dev3895.
(loadPrcFileData "" "load-display p3tinydisplay\naudio-library-name null\nsync-video false\npstats-threaded-write false")

(define (free-port)
  (let ((probe (socket)))
    (dynamic-wind
      (lambda () #f)
      (lambda ()
        (call-method probe 'bind (tuple (vector "127.0.0.1" 0)))
        (getitem (call-method probe 'getsockname) 1))
      (lambda () (call-method probe 'close)))))

(define (stop-server! server)
  (call-method server 'terminate)
  (guard (timeout (else (call-method server 'kill) (call-method server 'wait)))
    (call-method server 'wait 5)))

;; Collectors activate on a later tick. Bound connection and report waits too.
(define (eventually? check)
  (let retry ((n 0))
    (cond ((check) #t)
          ((= n 100) #f)
          (else (sleep 0.03) (retry (+ n 1))))))
(define (started? name) (call-method (PStatCollector name) 'is-started))

(define (exercise-timer!)
  (test-assert "disabled timer stays stopped" (not (with-timer work (started? "App:Test:Work"))))
  (enable-profiling!)
  (test-assert "enabled" (profiling-enabled?))
  (test-assert "enabled timer runs during its body"
    (eventually?
      (lambda ()
        (call-method PStatClient 'main-tick)
        (with-timer work (started? "App:Test:Work")))))
  (test-equal "enabled timer returns last value" 7 (with-timer work #f (+ 3 4)))
  (test-assert "stopped after its body" (not (started? "App:Test:Work")))
  (test-error "propagates body error" #t (with-timer work (error "probe")))
  (test-assert "stopped after a raise" (not (started? "App:Test:Work")))
  (disable-profiling!)
  (test-assert "disabled again" (not (with-timer work (started? "App:Test:Work")))))

(define app (make-application (size 32 32) (output-mode 'offscreen)))
(define positions (f32vector 0.0 0.0 0.0  1.0 0.0 0.0  0.0 1.0 0.0))
(define indices (u32vector 0 1 2))
(define (exercise-app! report)
  (define seen #f)
  (define frame #f)
  (define cancel
    (on-update! app
      (lambda (dt)
        (set! seen (and (started? "App:Bamboo:Callbacks")
                        (started? "App:Bamboo:Callbacks:Movement"))))
      "Movement"))
  (on-frame! app (lambda (dt) (set! frame (started? "App:Bamboo:Callbacks:HUD"))) "HUD")
  (test-error "empty callback name" #t (on-update! app (lambda (dt) #f) ""))
  (test-error "callback name must be a string" #t (on-frame! app (lambda (dt) #f) 'movement))
  (test-error "only one callback name" #t (on-update! app (lambda (dt) #f) "a" "b"))
  (step! app)
  (test-assert "named callbacks untimed while off" (not (or seen frame)))
  (enable-profiling!)
  (test-assert "both named timers run inside dispatch"
    (eventually? (lambda () (step! app) (and seen frame))))
  (set-paused! app #t)
  (set! seen #f)
  (set! frame #f)
  (step! app)
  (test-assert "only frame callback runs while paused" (and frame (not seen)))
  (set-paused! app #f)
  ;; text-stats can drop early frames. Keep submitting until the report arrives.
  (test-assert "server receives application and scene data"
    (eventually?
      (lambda ()
        (let ((scene (make-scene (scene-root (application-scene app)) "probe")))
          (remove-node! (attach-geometry! (scene-root scene) "mesh" (make-geometry positions indices)))
          (dispose! scene))
        (step! app)
        (and (call-method report 'exists)
             (let ((text (call-method report 'read-text)))
               (and (contains text "Dispose") (contains text "Movement")))))))
  (cancel)
  (set! seen #f)
  (step! app)
  (test-assert "named update canceled" (not seen))
  (let ((fail (on-update! app (lambda (dt) (error "test failure")) "Movement")))
    (test-error "named callback propagates failure" #t (step! app))
    (test-assert "failure stops both timers"
      (not (or (started? "App:Bamboo:Callbacks") (started? "App:Bamboo:Callbacks:Movement"))))
    (fail)))

(define (capture! file)
  ;; The console script starts a child process. Own the actual server so
  ;; terminate and wait close its report handle before Windows cleanup.
  (let* ((port (free-port))
         (tool (if (string=? platform "win32") "text-stats.exe" "text-stats"))
         (executable (call-method (files "panda3d_tools") 'joinpath tool))
         (server (call/kw Popen
                   (vector (str executable) "-p" (number->string port) "-o" file)
                   (stdout DEVNULL stderr DEVNULL))))
    (dynamic-wind
      (lambda () #f)
      (lambda ()
        (test-assert "connected to text-stats"
          (eventually? (lambda () (call-method PStatClient 'connect "127.0.0.1" port))))
        (exercise-timer!)
        (dynamic-wind
          (lambda () (open-application! app))
          (lambda () (exercise-app! (Path file)))
          (lambda () (close-application! app))))
      (lambda ()
        (disable-profiling!)
        (dynamic-wind
          (lambda () #f)
          (lambda () (call-method PStatClient 'disconnect))
          (lambda () (stop-server! server)))))))

(define tmp (TemporaryDirectory))
(dynamic-wind
  (lambda () #f)
  (lambda ()
    (let ((file (string-append (attribute-ref tmp 'name) "/stats.txt")))
      (capture! file)
      (let ((text (call-method (Path file) 'read-text)))
        (for-each
          (lambda (name) (test-assert (string-append "report names " name) (contains text name)))
          '("Bamboo" "Mesh" "Build" "Indices" "Channels" "Attach" "Scene" "Remove" "Dispose"
            "Callbacks" "Movement" "HUD")))))
  (lambda () (call-method tmp 'cleanup)))
(test-end "profile")
(exit (zero? (test-runner-fail-count results)))
