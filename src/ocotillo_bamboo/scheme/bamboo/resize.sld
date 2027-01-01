;; Rectangles use (left top width height). Keep pointer capture and history
;; with the host so the same geometry works in screen or document units.
(define-library (bamboo resize)
  (export resize-handles resize-hit resize-rect)
  (import (scheme base) (scheme cxr) (only (srfi 1) find))
  (begin
    (define (resize-handles rect)
      (let* ((x (car rect)) (y (cadr rect))
             (r (+ x (caddr rect))) (b (+ y (cadddr rect)))
             (cx (/ (+ x r) 2)) (cy (/ (+ y b) 2)))
        (list (list 'nw x y) (list 'ne r y) (list 'sw x b) (list 'se r b)
              (list 'n cx y) (list 's cx b) (list 'w x cy) (list 'e r cy))))

    ;; Prefer corners, then the entire edge between handles.
    (define (resize-hit rect x y tolerance)
      (define (near? a b) (<= (abs (- a b)) tolerance))
      (let* ((l (car rect)) (t (cadr rect))
             (r (+ l (caddr rect))) (b (+ t (cadddr rect)))
             (corner (find (lambda (p) (and (near? x (cadr p)) (near? y (caddr p))))
                           (resize-handles rect))))
        (cond (corner (car corner))
              ((<= l x r) (cond ((near? t y) 'n) ((near? b y) 's)
                                ((near? l x) 'w) ((near? r x) 'e) (else #f)))
              ((<= t y b) (cond ((near? l x) 'w) ((near? r x) 'e) (else #f)))
              (else #f))))

    ;; Always measure from pointer-down. Clamping at the minimum is reversible.
    (define (resize-rect rect handle dx dy min-width min-height centered?)
      (define (axis start size delta low high minimum)
        (let* ((sign (cond ((memq handle low) -1) ((memq handle high) 1) (else 0)))
               (span (max minimum (+ size (* sign delta (if centered? 2 1))))))
          (cond ((eq? handle 'move) (cons (+ start delta) size))
                ((zero? sign) (cons start size))
                (else (cons (+ start (* (- size span)
                                        (cond (centered? 1/2) ((negative? sign) 1) (else 0))))
                            span)))))
      (let ((x (axis (car rect) (caddr rect) dx '(nw w sw) '(ne e se) min-width))
            (y (axis (cadr rect) (cadddr rect) dy '(nw n ne) '(sw s se) min-height)))
        (list (car x) (car y) (cdr x) (cdr y))))))
