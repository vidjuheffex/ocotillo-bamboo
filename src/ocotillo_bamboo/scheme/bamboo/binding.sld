;; Internal checks shared by render-state operations.
(define-library (bamboo binding)
  (export check-path check-resource)
  (import (scheme base) (ocotillo python) (only builtins isinstance))
  (begin
    (define (check-path path)
      (when (call-method path 'is-empty) (error "empty render path")))
    (define (check-resource value kind)
      (unless (isinstance value kind) (error "wrong render resource type" kind value)))))
