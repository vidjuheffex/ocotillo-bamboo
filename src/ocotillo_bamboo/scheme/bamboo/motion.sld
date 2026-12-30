;;> Frame-rate independent timing for layout and presence transitions.
(define-library (bamboo motion)
  (export tween spring motion-profile motion-duration motion-weights)
  (import (scheme base) (scheme inexact) (scheme cxr) (scheme case-lambda))
  (begin
    (define-record-type <timing>
      (timing profile) timing? (profile profile))
    (define (seconds n)
      (unless (and (real? n) (finite? n) (>= n 0)) (error "invalid duration" n)) n)
    ;;> Choose linear, smooth, ease-in, ease-out or ease-in-out interpolation.
    (define tween
      (case-lambda
        ((s) (tween s 'smooth))
        ((s curve)
         (unless (memq curve '(linear smooth ease-in ease-out ease-in-out))
           (error "unknown easing curve" curve))
         (timing (list curve (seconds s))))))
    ;;> A damped spring with a fixed settling deadline. A ratio of one
    ;;> is critically damped. Smaller ratios allow overshoot.
    (define spring
      (case-lambda
        ((s) (spring s .82))
        ((s ratio)
         (unless (and (positive? (seconds s)) (real? ratio) (< 0 ratio) (<= ratio 1))
           (error "expected positive duration and damping in (0,1]"))
         (timing (list 'spring s ratio)))))
    (define (motion-profile v) (if (timing? v) (profile v) (seconds v)))
    (define (motion-duration p) (if (number? p) p (cadr p)))
    ;; Position = start + delta * progress + initial-velocity * carry.
    ;; Return both weights and their time derivatives. All dimensions
    ;; share one evaluation, even when a spring changes direction.
    (define (motion-weights p elapsed)
      (define d (motion-duration p))
      (define (curve value slope) (values value 0 (/ slope d) 0))
      (if (>= elapsed d) (values 1 0 0 0)
          (let ((t (/ elapsed d)))
            (case (if (pair? p) (car p) 'smooth)
              ((linear) (curve t 1))
              ((ease-in) (curve (* t t t) (* 3 t t)))
              ((ease-out) (let ((u (- 1 t))) (curve (- 1 (* u u u)) (* 3 u u))))
              ((ease-in-out) (if (< t .5) (curve (* 4 t t t) (* 12 t t))
                                 (let ((u (- 1 t))) (curve (- 1 (* 4 u u u)) (* 12 u u)))))
              ((spring)
               ;; Solve the homogeneous oscillator analytically. Fade the
               ;; residual to zero over the last fifth with zero end slope.
               (let* ((ratio (caddr p)) (a (/ 8. d)) (omega (/ a ratio))
                      (b (* omega (sqrt (- 1. (* ratio ratio)))))
                      (c (cos (* b elapsed))) (s (if (zero? b) elapsed (/ (sin (* b elapsed)) b)))
                      (u (max 0 (- (* 5 t) 4))) (decay (exp (* -8. t)))
                      (w (* decay (- 1 (* u u (- 3 (* 2 u))))))
                      (dw (* decay (/ (* -30 u (- 1 u)) d)))
                      (rest (+ c (* a s))))
                 (values (- 1 (* w rest)) (* w s)
                         (- (* w omega omega s) (* dw rest))
                         (+ (* w (- c (* a s))) (* dw s)))))
              (else (curve (* t t (- 3 (* 2 t))) (* 6 t (- 1 t))))))))))
