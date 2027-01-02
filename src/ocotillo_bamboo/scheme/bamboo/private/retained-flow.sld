;; The widget mount owns the lifetime of each retained branch. Layout
;; and paint can reuse its last placement until the builder expires it.
(define-library (bamboo private retained-flow)
  (export retained-flow retained-flow? retained-content retained-scope
          make-scope scope-live? expire-scope! scope-placement remember-placement!
          saved-offset remember-offset!)
  (import (scheme base))
  (begin
    (define-record-type <retained-flow>
      (retained-flow scope body) retained-flow?
      (scope retained-scope) (body retained-content))
    (define-record-type <scope>
      (scope live placement offsets) scope?
      (live scope-live? set-live!) (placement scope-placement remember-placement!)
      (offsets offsets set-offsets!))
    (define (make-scope) (scope #t #f '()))
    (define (expire-scope! s)
      (set-live! s #f)
      (remember-placement! s #f)
      (set-offsets! s '()))
    (define (saved-offset s id)
      (let ((pair (assoc id (offsets s)))) (and pair (cdr pair))))
    (define (remember-offset! s id value)
      (let ((pair (assoc id (offsets s))))
        (if pair (set-cdr! pair value)
            (set-offsets! s (cons (cons id value) (offsets s))))))))
