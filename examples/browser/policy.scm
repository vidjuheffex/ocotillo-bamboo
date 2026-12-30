;; Example-only motion policy, not an engine controller.
;; Each pixel turns the triangle half a degree. Screen Y increases down,
;; so subtract vertical motion and limit the tilt to keep the face visible.
(define (example-heading heading dx) (+ heading (* dx 0.5)))
(define (example-pitch pitch dy) (max -60.0 (min 60.0 (- pitch (* dy 0.5)))))
