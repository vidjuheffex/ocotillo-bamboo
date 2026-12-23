(define-library (bamboo browser-audio)
  (export own-browser-audio!)
  (import (scheme base) (ocotillo python) (bamboo scene))
  (begin
    ;; Explicit checkout-page backend transfer, NOT a Panda AudioManager.
    ;; dispose must synchronously invalidate/stop/disconnect. The page separately
    ;; awaits backend.finished before releasing its session/interop proxies.
    (define (own-browser-audio! scene backend)
      (unless (procedure? (attribute-ref backend 'dispose))
        (error "expected browser backend dispose method" backend))
      (guard (reason
              (else
                (guard (cleanup-error (else #f))
                  (call-method backend 'dispose))
                (raise reason)))
        (on-dispose! scene (lambda () (call-method backend 'dispose))))
      backend)))
