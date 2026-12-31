;;> Connect slider gestures to a document's Reactive history.
(define-library (bamboo edits)
  (export edit-history)
  (import (scheme base) (only (bamboo interaction) slider-gesture)
          (only (reactive) begin-edit! update-edit! commit-edit! cancel-edit! edit-active?))
  (begin
    ;;> Use the slider label by default or supply a document command label.
    (define (edit-history history . label)
      (unless (or (null? label) (and (null? (cdr label)) (string? (car label))))
        (error "expected an optional edit label"))
      (slider-gesture history
        (lambda (title)
          (let ((edit (begin-edit! history (if (null? label) title (car label)))))
            (lambda (phase write!)
              ;; An external undo can close the gesture before pointer up.
              (when (edit-active? edit)
                (case phase
                  ((preview) (update-edit! edit write!))
                  ((commit) (commit-edit! edit))
                  ((cancel) (cancel-edit! edit)))))))))))
