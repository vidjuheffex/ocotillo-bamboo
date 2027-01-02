;; Each automatic development session owns the Reactive disposers installed
;; by its library revisions. Explicit REPL edits keep their ambient scope.
(define-library (bamboo private revisions)
  (export current-revision-owner make-revision-owner install-revisions! revision-members
          stage-batch! current-procedure-libraries prepare-mixed! revise-body!)
  (import (scheme base) (scheme case-lambda) (only (srfi 1) filter any every)
          (only (reactive) on-dispose) (only importlib import-module) (only builtins getattr)
          (only ocotillo.libraries REGISTRY) (ocotillo python) (srfi 177)
          (only (ocotillo reload) reload-on-commit! reload-on-rollback!))
  (begin
    (define current-revision-owner (make-parameter #f))
    ;; Older editable environments can lack these two host primitives. Never
    ;; substitute a full reload when preparation or revision is refused.
    (define current-procedure-libraries (make-parameter '()))
    (define runtime (import-module "ocotillo.runtime.reload"))
    (define prepare (getattr runtime "prepare_procedures" #f))
    (define revise-body! (getattr runtime "revise_procedures" #f))
    (define (prepare-mixed! namespace key)
      (and prepare revise-body!
           (guard (e (else #f))
             (let ((registry (.get namespace REGISTRY #f)))
               (if registry (call/kw prepare key (registry registry)) (prepare key))
               #t))))
    ;; The launcher captures declarations before any window exists. Hand
    ;; the scope to exactly one application, never to an embedded REPL.
    (define-record-type <unit>
      (revision-unit members stage dispose) unit?
      (members unit-members) (stage unit-stage) (dispose unit-dispose))
    (define pending #f)
    (define (install-revisions! members stage dispose)
      (set! pending (revision-unit members stage dispose)))
    (define (revision-members owner)
      (let ((unit (and owner (owner 'unit))))
        (if unit (unit-members unit) '())))
    (define (stage-batch! names compile!)
      (let* ((owner (current-revision-owner)) (members (revision-members owner)))
        ;; Missing declarations are retired on publication. Never stage
        ;; a partial unit, even if a loaded module has disappeared.
        (define (included? entry) (member (car entry) names))
        (cond ((not (any included? members)) (compile!))
              ((every included? members) ((unit-stage (owner 'unit)) compile!))
              (else (error "incomplete reactive revision" names)))))
    (define (make-revision-owner)
      (define unit pending)
      (define active '())
      (define (dispose! stops) (for-each (lambda (stop) (stop)) stops))
      (define (ordinary! key compile!)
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
          (parameterize ((on-dispose retain!)) (compile!))))
      (set! pending #f)
      (case-lambda
        ((query) (and (eq? query 'unit) unit))
        (()
         (when unit ((unit-dispose unit)) (set! unit #f))
         (let ((previous active))
           (set! active '())
           (for-each (lambda (entry) (dispose! (cdr entry))) previous)))
        ((key compile!)
         (if (and unit (assoc key (unit-members unit)))
             (compile!)
             (ordinary! key compile!)))))))
