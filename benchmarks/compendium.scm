;; Included by the demo so the benchmark exercises its actual renderer,
;; actions and frame callbacks. Leave the window alone during the run.
(define (benchmark-compendium!)
  (define out (application-output app))
  (define scale (application-display-scale app))
  (define xy (list (* scale 100) (* scale 240)))
  (define (tick!)
    (if updates-only? (advance! app (/ 1. 60)) (step! app)))
  (define (window! offset) (ui-scroll! view 'catalog offset))
  (define (window-counts)
    (display "  Last grid paint    ") (write (ui-stats view)) (newline))
  (define (report name times)
    (let* ((sorted (list-sort < times)) (n (length times))
           (at (lambda (p) (list-ref sorted (- (exact (ceiling (* p n))) 1)))))
      (when (positive? n)
        (display (call-method "{:<20} {:4d} {:8.1f} {:8.2f} {:8.2f} {:8.2f} {:8.2f} {:7d}"
                   'format name n (/ (* 1000. n) (apply + times))
                   (at 1/2) (at 95/100) (at 99/100) (at 1)
                   (count (lambda (ms) (> ms (/ 1000. 60))) times)))
        (newline))))
  ;; A range can stay numerically identical while an index swap changes
  ;; every item. Split those trials by selection instead of range.
  (define (measure-trial name frames act swapping?)
    (define (range)
      (let ((obj (placement-object (grid-placement))))
        (cons (property obj 'scroll-start) (property obj 'scroll-end))))
    (let ((times '()) (changed '()) (stable '()) (handlers '())
          (before (if swapping? selected (range))))
      (do ((i 0 (+ i 1))) ((= i frames))
        (let ((t (perf-counter)))
          (act i)
          (when swapping? (set! handlers (cons (* 1000. (- (perf-counter) t)) handlers)))
          (tick!)
          (let* ((ms (* 1000. (- (perf-counter) t))) (after (if swapping? selected (range))))
            (when swapping?
              (unless (and (index) (= (vector-ref rows (index)) selected) (ui-node view selected))
                (error "index swap lost the selected item" name i)))
            (set! times (cons ms times))
            (if (equal? before after)
                (set! stable (cons ms stable))
                (set! changed (cons ms changed)))
            (set! before after))))
      (report name times)
      (when swapping? (report "  input only" handlers))
      (when (and (pair? stable) (pair? changed))
        (report (if swapping? "  same selection" "  same window") stable)
        (report (if swapping? "  new selection" "  window changes") changed))
      (flush-output-port)))
  (define (trial name frames act)
    (measure-trial name frames act #f))
  ;; A rebuild of the search field or the notes on a sort is a regression
  ;; even on machines fast enough to hide it in a frame time.
  (define (index-trial name frames act)
    (let* ((book-paints 0) (notes-paints 0) (changes 0)
           (stop-book (on-ui-paint! frame (lambda () (set! book-paints (+ 1 book-paints)))))
           (stop-notes (on-ui-paint! notes-view (lambda () (set! notes-paints (+ 1 notes-paints))))))
      (measure-trial name frames
        (lambda (i)
          (let ((prior selected))
            (act i)
            (unless (= prior selected) (set! changes (+ 1 changes))))) #t)
      (stop-book) (stop-notes)
      (unless (and (zero? book-paints) (= changes notes-paints))
        (error "unexpected catalog repaints" name book-paints notes-paints changes))))
  ;; The script calls the demo's handlers directly. A real Tab or click
  ;; during the run must not silently change the collection being timed.
  (set-active-contexts! inputs '())
  (display (call-method (call-method out 'get-gsg) 'get-driver-renderer))
  (display "   ") (display (call-method out 'get-fb-x-size))
  (display " x ") (display (call-method out 'get-fb-y-size)) (newline)
  (display (if updates-only? "Update times in milliseconds, 60 Hz simulation without rendering"
               "Frame times in milliseconds")) (newline)
  (display "Scenario                N")
  (display (if updates-only? "    upd/s" "      FPS"))
  (display "      p50      p95      p99      max  >16.67") (newline)
  (do ((i 0 (+ i 1))) ((= i 40)) (tick!))
  (trial "Idle" 120 values)
  (trial "Gentle scroll" 240 (lambda (i) (apply ui-scroll-by! view (append xy '(12.)))))
  (trial "Wheel stress" 120 (lambda (i) (point! 'wheel-down xy)))
  (trial "Jump" 12 (lambda (i) (move! (if (even? i) 'end 'home))))
  (trial "Select" 12 (lambda (i) (move! 'right)))
  (index-trial "Sort" 10 (lambda (i) (choose! 'sort)))
  (index-trial "Filter" 10 (lambda (i) (command! 'filter)))
  (unless (= total (vector-length rows)) (error "expected the full catalog after filtering"))
  ;; Keep selection and field notes fixed for both grid-only trials. Move
  ;; by a whole number of rows so the window contains the same card count.
  (window! 19600) (tick!)
  (trial "Large offsets" 16 (lambda (i) (window! (* (+ i 2) 19600))))
  (window-counts)
  ;; Visit the same two disjoint windows repeatedly. Only their layout
  ;; data can survive a return. The scene must still replace every key.
  (trial "Return visits" 16 (lambda (i) (window! (* (if (even? i) 16 17) 19600))))
  (window-counts)
  ;; Exercise both sort orders in all five categories, including windows
  ;; beyond the preceding layout saved by the two-order sort trial.
  (index-trial "Mixed catalog" 40
    (lambda (i) (if (even? i) (choose! 'sort) (command! 'filter)))))
