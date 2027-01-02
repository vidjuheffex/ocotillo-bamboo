;; A desktop launch owns one pending setup per application. Keep the UI and
;; application libraries independent of the development library at import.
(define-library (bamboo private live)
  (export schedule-development! claim-development! track-view! forget-view! live-views
          set-view-refresh! component-refreshes track-refresh!)
  (import (scheme base) (only (scheme eval) environment) (scheme process-context)
          (only operator getitem) (only ocotillo.names munge)
          (only (srfi 1) filter filter-map find) (bamboo scene) (ocotillo python)
          (only importlib import-module) (only builtins vars))
  (begin
    (define pending '())
    (define-record-type <mount>
      (mount owner view refresh) mount?
      (owner owner) (view mounted-view) (refresh refresh set-refresh!))
    (define views '())
    (define (live-views app)
      (filter-map (lambda (entry) (and (eq? app (owner entry)) (mounted-view entry))) views))
    (define (track-view! app view)
      (set! views (cons (mount app view #f) views)))
    ;; Nonvisual subscriptions participate in the same committed batch.
    ;; A detached subscription may still be in the batch snapshot.
    (define (track-refresh! app run!)
      (let ((entry (mount app #f (lambda () (when run! (run!))))))
        (set! views (cons entry views))
        (lambda ()
          (set! run! #f)
          (set! views (filter (lambda (item) (not (eq? entry item))) views)))))
    ;; A mount may cache data outside its builder. Replace its refresh
    ;; callback on reassignment and release it with the owning view.
    (define (set-view-refresh! view callback)
      (let ((entry (find (lambda (item) (eq? view (mounted-view item))) views)))
        (when entry (set-refresh! entry callback))))
    (define (component-refreshes app)
      (filter-map (lambda (entry) (and (eq? app (owner entry)) (refresh entry))) views))
    (define (forget-view! view)
      (unless (null? views)
        (set! views (filter (lambda (entry) (not (eq? view (mounted-view entry)))) views))))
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
