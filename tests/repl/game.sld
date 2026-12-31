;; Nested paths exercise lookup by Scheme library name.
(define-library (repl game)
  (export game-environment tick!)
  (import (scheme base) (ocotillo python) (repl state))
  (begin
    (define (game-environment) (globals))
    (define (step-world!) (vector-set! world 0 (+ 1 (vector-ref world 0))))
    (define (tick!) (step-world!))))
