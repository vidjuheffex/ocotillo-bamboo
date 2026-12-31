;; The live object must outlast every recompile of (repl game).
(define-library (repl state)
  (export world)
  (import (scheme base))
  (begin (define world (vector 0))))
