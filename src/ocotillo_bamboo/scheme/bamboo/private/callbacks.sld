;; Only an identifier can be looked up again without replaying a factory.
;; Preserve the original value for validation, static flows and normal runs.
(define-library (bamboo private callbacks)
  (export live-callback current-label-binding current-row-refresh)
  (import (scheme base) (srfi 211 syntax-case)
          (only (scheme process-context) get-environment-variable))
  (begin
    (define current-label-binding (make-parameter #f))
    (define current-row-refresh (make-parameter #f))
    (define-syntax live-callback
      (lambda (form)
        (syntax-case form ()
          ((_ fn (arg ...))
           (identifier? #'fn)
           #'(if (and (equal? (get-environment-variable "BAMBOO_DEV") "1")
                      (procedure? fn))
                 (lambda (arg ...) (fn arg ...))
                 fn))
          ((_ value args) #'value))))))
