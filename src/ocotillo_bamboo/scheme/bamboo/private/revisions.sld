;; Each automatic development session owns the Reactive disposers installed
;; by its library revisions. Explicit REPL edits keep their ambient scope.
(define-library (bamboo private revisions)
  (export current-revision-owner make-revision-owner)
  (import (scheme base) (scheme case-lambda) (only (srfi 1) filter)
          (only (reactive) on-dispose)
          (only (ocotillo reload) reload-on-commit! reload-on-rollback!))
  (begin
    (define current-revision-owner (make-parameter #f))
    (define (make-revision-owner)
      (define active '())
      (define (dispose! stops) (for-each (lambda (stop) (stop)) stops))
      (case-lambda
        (()
         (let ((previous active))
           (set! active '())
           (for-each (lambda (entry) (dispose! (cdr entry))) previous)))
        ((key compile!)
         (let ((candidate '()))
           (define (retain! stop) (set! candidate (cons stop candidate)))
           (reload-on-rollback! (lambda () (dispose! candidate)))
           (reload-on-commit!
             (lambda ()
               (let ((old (assoc key active)))
                 (when old
                   (set! active (filter (lambda (pair) (not (eq? pair old))) active)))
                 (when (pair? candidate) (set! active (cons (cons key candidate) active)))
                 (when old (dispose! (cdr old))))))
           (parameterize ((on-dispose retain!)) (compile!))))))))
