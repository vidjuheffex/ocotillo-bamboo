;; Shared by the UI painters and the isolated island mesh worker.
(define (swatch hex)
  (map (lambda (i) (/ (string->number (substring hex i (+ i 2)) 16) 255.))
       '(0 2 4)))
