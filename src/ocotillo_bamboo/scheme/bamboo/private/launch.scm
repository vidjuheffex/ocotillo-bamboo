;; Development child only. The application still runs as the real __main__
;; with its own filename, arguments and module search path.
(import (scheme base) (scheme cxr) (scheme process-context) (srfi 177) (ocotillo python)
        (only pathlib Path) (only builtins tuple) (only (srfi 1) any every) (only sys argv)
        (only ocotillo.lang.read read-source) (only ocotillo.lang.derived cond-expand-body)
        (only ocotillo.lang.expand import-spec) (only ocotillo.libraries find load discover)
        (only ocotillo.cli run) (only ocotillo_reactive LIVE_DIR)
        (reactive revision) (only (bamboo private revisions) install-revisions!))
(include "declarations.scm")

(define entry (cadr (command-line)))
(define arguments (list->vector (cddr (command-line))))
(define paths (make-tuple LIVE_DIR))
;; Initializers see the application's command line, without this driver.
(.pop argv 0)
(call/kw discover entry (library-path paths source-libraries #t))

(define (initial-members)
  (define directory (attribute-ref (Path entry) 'parent))
  (define seen '())
  (define members '())
  (define (ignore file) #f)
  ;; Never pull a startup module into the revision transaction through
  ;; a transitive import. Still search below it for independent state.
  (define (visit key)
    (cond
      ((or (memq (car key) '(scheme srfi)) (equal? key '(reactive))) #t)
      ((assoc key seen) => cdr)
      (else
       (let ((result (cons key #f)) (file (attribute-ref (find (import-spec key)) 'path)))
         (set! seen (cons result seen))
         (unless (none? file)
           (let ((path (.resolve (Path file))))
             (when (and (call-method path 'is-relative-to directory)
                        (.endswith (str path) ".sld"))
               (let ((safe? #t) (state? #f))
                 (define imports
                   (inspect-application-source (str path) ignore
                     (lambda () (set! safe? #f)) (lambda (kind) (set! state? #t))))
                 (for-each (lambda (dep) (unless (visit dep) (set! safe? #f))) (reverse imports))
                 (set-cdr! result safe?)
                 (when (and safe? state?)
                   (set! members (cons (cons key (str path)) members)))))))
         (cdr result)))))
  (for-each visit (reverse (library-imports entry ignore)))
  (reverse members))

(let ((members (initial-members)))
  (when (pair? members)
    (let ((scope (make-revision-scope)))
      (call-with-revision scope
        (lambda () (for-each (lambda (entry) (load (import-spec (car entry)))) members)))
      (install-revisions! members
        (lambda (compile!) (stage-revision! scope compile!))
        (lambda () (dispose-revision-scope! scope))))))
(call/kw run entry arguments (library-path paths source-libraries #t))
