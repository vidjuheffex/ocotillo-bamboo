;; Example-only motion policy, not an engine controller.
(define (example-heading heading dx) (+ heading (* dx 0.5)))
(define (example-pitch pitch dy) (max -60.0 (min 60.0 (- pitch (* dy 0.5)))))
