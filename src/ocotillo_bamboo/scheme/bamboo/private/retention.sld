;; A screen or tab bar supplies its own identity. A conditional body
;; instead supplies a selector and may bind its value locally.
(define-library (bamboo private retention)
  (export retain retaining? retained-body)
  (import (scheme base) (only (bamboo layout) @))
  (begin
    (define retaining? (make-parameter #f))
    (define retained-body
      (make-parameter (lambda args (error "keyed retain requires a widget builder"))))
    (define-syntax retain
      (syntax-rules (@ key)
        ((_ (@ (key name selector)) body)
         ((retained-body) (lambda () selector) (lambda (name) body)))
        ((_ (@ (key selector)) body)
         ((retained-body) (lambda () selector) (lambda (_) body)))
        ((_ content)
         (parameterize ((retaining? #t)) content))))))
