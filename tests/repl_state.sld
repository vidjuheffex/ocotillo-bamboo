;; The live object must outlast every recompile of (repl game).
(define-library (repl state)
  (export world snapshot)
  (import (scheme base))
  (begin (define snapshot (vector (lambda () (cons 0 0))))
         (define world (vector 0))))
