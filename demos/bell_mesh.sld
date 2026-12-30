;; Only plain data crosses the interpreter boundary. The worker can
;; resolve this library without importing the menu or opening Panda.
(define-library (bell mesh)
  (export island-jobs build-batch join-island)
  (import (scheme base) (scheme cxr) (scheme inexact) (only (srfi 1) take drop-right last)
          (scheme vector f32) (scheme vector u32))
  (include "swatch.scm")
  (include "island-art.scm")
  (begin
    ;; The shore accounts for most of the vertices. Four independent
    ;; slices give us progress and cancellation points during that work.
    (define island-jobs '(0 1 2 3 props))
    (define slices (- (length island-jobs) 1))
    (define (blocks paint)
      (let ((out '()))
        (paint (lambda args (set! out (cons args out))))
        (reverse out)))
    (define (build-batch id)
      (if (eq? id 'props)
          (map (lambda (name paint) (cons name (pack-blocks (blocks paint) 0)))
               '(treasure lid tower bell notes keeper boot blade longbow)
               (list treasure lid tower bell notes keeper boot blade longbow))
          (let* ((all (blocks shore)) (n (length all))
                 (start (quotient (* n id) slices))
                 (end (quotient (* n (+ id 1)) slices)))
            ;; Index the final mesh directly. Each block has six faces
            ;; with four vertices apiece, even at the slice boundaries.
            (pack-blocks (take (list-tail all start) (- end start)) (* 24 start)))))

    ;; Bulk concatenation preserves one draw for the whole shoreline.
    (define (join-island batches)
      (let ((parts (drop-right batches 1)))
        (cons (list 'shore (f32vector-concatenate (map car parts))
                           (u32vector-concatenate (map cadr parts))
                           (f32vector-concatenate (map caddr parts)))
              (last batches))))))
