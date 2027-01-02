;; A desktop launch owns one pending setup per application. Keep the UI and
;; application libraries independent of the development library at import.
(define-library (bamboo private live)
  (export schedule-development! claim-development! track-view! forget-view! live-views)
  (import (scheme base) (only (scheme eval) environment) (scheme process-context)
          (only operator getitem) (only ocotillo.names munge)
          (only (srfi 1) filter) (bamboo scene) (ocotillo python)
          (only importlib import-module) (only builtins vars))
  (begin
    (define pending '())
    (define views '())
    (define (live-views app)
      (map cdr (filter (lambda (pair) (eq? app (car pair))) views)))
    (define (track-view! app view)
      (set! views (cons (cons app view) views)))
    (define (forget-view! view)
      (unless (null? views)
        (set! views (filter (lambda (pair) (not (eq? view (cdr pair)))) views))))
    (define (claim-development! app ready!)
      (let ((entry (assq app pending)))
        (when entry (set-cdr! entry ready!))))
    (define (forget! app)
      (set! pending (filter (lambda (item) (not (eq? app (car item)))) pending)))
    ;; Resolve the host lazily. Calling eval here would compile the native
    ;; startup path with continuation support even in normal runs.
    (define (start! app)
      (let* ((env (environment '(only (bamboo development) enable-ui-reload!)))
             (start (getitem (attribute-ref env 'bindings) (munge "enable-ui-reload!")))
             (mounted (live-views app)))
        (start app (and (pair? mounted) (car mounted)) (vars (import-module "__main__")))))
    (define (schedule-development! app scene subscribe)
      (when (and (equal? (get-environment-variable "BAMBOO_DEV") "1")
                 (get-environment-variable "BAMBOO_RESTART_FILE"))
        (set! pending (cons (cons app #f) pending))
        (on-dispose! scene (lambda () (forget! app)))
        ;; Wait for startup registrations, including any explicit watch policy.
        (letrec ((cancel
                  (subscribe app
                    (lambda (dt)
                      (cancel)
                      (let ((entry (assq app pending)))
                        (when entry
                          (unless (cdr entry) (start! app))
                          (forget! app)
                          (when (cdr entry) ((cdr entry)))))))))
          #t)))))
