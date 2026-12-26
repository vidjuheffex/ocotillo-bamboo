(define-library (bamboo profile)
  (export enable-profiling! disable-profiling! profiling-enabled? make-timer with-timer)
  (import (scheme base) (ocotillo python) (only importlib import-module))
  (begin
    ;; Panda3D loads on the first enable, so importing Bamboo stays headless.
    ;; A disabled timer costs one variable check and creates no collector.
    (define enabled #f)
    (define collector-class #f)
    (define start! #f)
    (define stop! #f)

    (define (enable-profiling!)
      (unless collector-class
        (let ((class (attribute-ref (import-module "panda3d.core") 'PStatCollector)))
          (set! start! (attribute-ref class 'start))
          (set! stop! (attribute-ref class 'stop))
          (set! collector-class class)))
      (set! enabled #t))
    (define (disable-profiling!) (set! enabled #f))
    (define (profiling-enabled?) enabled)

    (define-record-type <timer>
      (new-timer name collector) timer?
      (name timer-name)
      (collector timer-collector set-timer-collector!))

    (define (make-timer name)
      (unless (and (string? name) (positive? (string-length name)))
        (error "expected a nonempty PStats collector name" name))
      (new-timer name #f))

    (define (run-timed timer thunk)
      (let ((collector
              (or (timer-collector timer)
                  (let ((made (collector-class (str (timer-name timer)))))
                    (set-timer-collector! timer made)
                    made))))
        (dynamic-wind (lambda () (start! collector)) thunk (lambda () (stop! collector)))))

    (define-syntax with-timer
      (syntax-rules ()
        ((_ timer body ...)
         (if enabled (run-timed timer (lambda () body ...)) (begin body ...)))))))
