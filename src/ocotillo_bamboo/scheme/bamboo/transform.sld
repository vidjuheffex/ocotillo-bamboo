(define-library (bamboo transform)
  (export set-position! set-hpr! set-scale!)
  (import (scheme base) (ocotillo python))
  (begin
    ;; All transforms use the parent's coordinates and the host's axes.
    (define (check-path node)
      (when (call-method node 'is-empty) (error "empty transform target")))

    (define (set-position! node x y z)
      (check-path node)
      (call-method node 'set-pos x y z))

    (define (set-hpr! node heading pitch roll)
      (check-path node)
      (call-method node 'set-hpr heading pitch roll))

    (define (set-scale! node x y z)
      (check-path node)
      (call-method node 'set-scale x y z))))
