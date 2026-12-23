;; Test-only additions supplied by the headless harness, never manual example.
(import (only panda3d.core PNMImage))
(define example-step probe-step!)
(set! probe-step! (lambda (dx dy)
  (example-step dx dy)
  (let ((image (PNMImage)))
    (unless (call-method win 'get-screenshot image) (error "example screenshot missing"))
    (unless (and (= (call-method image 'get-x-size) (call-method win 'get-x-size))
                 (= (call-method image 'get-y-size) (call-method win 'get-y-size)))
      (error "example screenshot dimensions"))
    (let ((pixel (call-method image 'get-xel (quotient (call-method image 'get-x-size) 2)
                                              (quotient (call-method image 'get-y-size) 2))))
      (unless (or (< frames 3) (and (< (abs (- (attribute-ref pixel 'x) 0.25)) 0.006)
                   (< (abs (- (attribute-ref pixel 'y) 0.5)) 0.006)
                   (< (abs (- (attribute-ref pixel 'z) 0.75)) 0.006)))
      ;; Initial WebGL/window-event warmup can yield black; require actual RGB
      ;; on every step from frame 3 onward, including all pause/resize recovery.
        (error "world-projected example RGB mismatch" pixel frames))))))
