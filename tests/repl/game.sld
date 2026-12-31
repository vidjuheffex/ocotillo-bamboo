;; Nested paths exercise lookup by Scheme library name.
(define-library (repl game)
  (export game-environment tick! make-counter revision)
  (import (ocotillo reload) (only (ocotillo scheduler) make-scheduler) (scheme base) (ocotillo python) (repl state))
  (begin
    ;; Read the previous revision before its bindings are redefined.
    (define previous ((vector-ref snapshot 0)))
    (define revision (+ 1 (car previous)))
    (vector-set! snapshot 0 (lambda () (cons revision 'saved-field)))
    (define committed? #f)
    (when (> revision 1) (reload-on-commit! (lambda () (set! committed? #t))))
    (define (increment n) (+ n 1))
    (define (make-counter report!)
      (let ((count 0))
        (define (step!) (set! count (increment count)))
        (lambda (dt) (step!) (report! count))))
    (define (game-environment) (globals))
    (define (step-world!) (vector-set! world 0 (+ 1 (vector-ref world 0))))
    (define (tick!) (step-world!))))
