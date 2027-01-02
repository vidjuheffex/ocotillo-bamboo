;;> Watch selected live libraries and assets on an application's scene thread.
(define-library (bamboo development)
  (export enable-ui-reload! make-development-session close-development-session! development-repl
          application-development development-restart-files
          watch-library! watch-library-tree! development-libraries
          watch-shader! watch-files! on-reload! reload-changed! development-error
          development-indicator development-status development-files development-restarts
          development-duration before-restart! watch-restart! watch-restart-source! watch-restart-library!)
  (import (only (bamboo private live) claim-development! live-views component-refreshes automatic-application)
          (bamboo private revisions) (scheme base) (scheme case-lambda) (scheme write) (ocotillo python)
          (only (scheme process-context) get-environment-variable command-line)
          (only (scheme file) file-exists?)
          (only (bamboo ui) invalidate-ui! mount-ui-sync! close-ui! ui-point
                ui-development-handler set-ui-development-handler!)
          (only (bamboo layout) @ style row column stack box text offset width height background radius
                border font-size font-weight color align justify padding gap space clip)
          (only (scheme cxr) caddr cadddr) (only (srfi 152) string-split)
          (only time monotonic) (only os.path relpath)
          (only (srfi 1) any every find filter filter-map delete-duplicates append-map take drop)
          (only operator contains setitem delitem) (only gc collect)
          (only pathlib Path) (only os stat) (only threading get-ident) (only builtins tuple)
          (only importlib.metadata distributions) (only json loads)
          (only urllib.parse urlsplit) (only urllib.request url2pathname)
          (only ocotillo.lang.read read-source) (only ocotillo.lang.derived cond-expand-body)
          (only ocotillo.lang.expand import-spec)
          (only (bamboo application) application-scene on-frame-sync! request-stop! application-has-stop-checks?)
          (only (bamboo scene) on-dispose!)
          (only (bamboo shader-source) with-shader-source-observer)
          (bamboo repl))
  (begin
    (define-record-type <development>
      (session app owner repl watches cancel busy index checks remaining elapsed
               roots hooks deferred-files deferred-libraries hook-error monitor reader revisions) development?
      (monitor monitor-of)
      (reader read-library set-read-library!)
      (revisions revision-owner set-revision-owner!)
      (app app set-app!) (owner owner) (repl development-repl)
      (watches watches set-watches!) (cancel cancel set-cancel!) (busy busy? set-busy!)
      (index path-index) (checks checks set-checks!) (remaining remaining set-remaining!)
      (elapsed elapsed set-elapsed!)
      (roots roots set-roots!) (hooks hooks set-hooks!)
      (deferred-files deferred-files set-deferred-files!)
      (deferred-libraries deferred-libraries set-deferred-libraries!)
      (hook-error hook-error set-hook-error!))
    (define-record-type <watch>
      (watch name action stamps imports problem refresh) watch?
      (name name) (action action) (stamps stamps set-stamps!)
      (imports imports set-imports!) (problem problem set-problem!) (refresh refresh))
    (define (check-owner! dev)
      (unless (and (development? dev) (= (owner dev) (get-ident)))
        (error "expected a development session on its scene thread")))
    (define (check-open! dev)
      (check-owner! dev)
      (unless (app dev) (error "closed development session"))
      (when (busy? dev) (error "recursive development reload")))
    (define startup-cleanup? #t)
    (define sessions '())
    ;;> Return the application's current development session or #f.
    (define (application-development application)
      (and application (find (lambda (dev) (eq? application (app dev))) sessions)))
    ;;> Under bamboo dev, watch named libraries for one view or omit names
    ;;> to discover local and editable libraries and refresh all mounted views.
    ;;> Return the scene-owned session or #f.
    (define (enable-ui-reload! application view namespace . libraries)
      (and (equal? (get-environment-variable "BAMBOO_DEV") "1")
           (let ((dev (make-development-session application namespace)))
             (if (null? libraries)
                 (begin
                   (set-revision-owner! dev (make-revision-owner))
                   (discover-application! dev (car (command-line)) namespace)
                   (on-reload! dev (lambda (paths names)
                                     (for-each invalidate-ui! (live-views application)))))
                 (for-each (lambda (name) (watch-library! dev name)) libraries))
             (when view
               (when (pair? libraries)
                 (on-reload! dev (lambda (paths names) (invalidate-ui! view))))
               (mount-indicator! dev view))
             (when (and view (pair? libraries))
               (let ((entry (car (command-line))))
                 (when (and (file-exists? entry) (.endswith (str entry) ".scm"))
                   (watch-restart-source! dev entry "Startup code runs once per application."))))
             ;; Source compilation leaves cycles that can otherwise trigger a
             ;; full collection on the first interaction. Leave GC policy intact.
             (when startup-cleanup?
               (set! startup-cleanup? #f)
               (collect))
             dev)))
    ;; A manually attached socket wins. Failure to bind or publish its
    ;; credentials must leave file watching and application startup intact.
    (define (connect-repl! dev)
      (let ((console (development-repl dev)))
        (when (and (app dev) (not (repl-socket-port console))
                   (not (equal? (get-environment-variable "BAMBOO_DEV_REPL") "0")))
          (guard (e (else
                      (display (string-append "Bamboo REPL unavailable: " (str e) "\n")
                               (current-error-port))))
            (attach-repl-socket! console)
            (display (string-append "Bamboo REPL on port "
                                    (number->string (repl-socket-port console)) "\n")
                     (current-error-port))
            (flush-output-port (current-error-port))))))
    ;;> Create a scene-owned REPL. Watching starts with the first registration.
    (define (make-development-session application namespace)
      (let ((dev (session application (get-ident) (make-repl application namespace)
                          '() #f #f (dict) '() '() 0.0 '() '() '() '() #f (make-monitor) library-imports #f)))
        (claim-development! application (lambda () (connect-repl! dev)))
        (on-dispose! (application-scene application) (lambda () (close-development-session! dev)))
        (set! sessions (cons dev sessions))
        dev))
    (define (stop-poll! dev)
      (when (cancel dev) ((cancel dev)) (set-cancel! dev #f))
      (clear-batch! dev)
      (.clear (path-index dev))
      (set-checks! dev '())
      (set-remaining! dev '())
      (set-elapsed! dev 0.0))
    (define (close-development-session! dev)
      (check-owner! dev)
      (set! sessions (filter (lambda (other) (not (eq? dev other))) sessions))
      (close-indicator! dev)
      (stop-poll! dev)
      (when (revision-owner dev) ((revision-owner dev)))
      (set-watches! dev '())
      (set-roots! dev '())
      (set-hooks! dev '())
      (set-app! dev #f)
      (close-repl! (development-repl dev)))
    (define (development-error dev)
      (or (any (lambda (item) (and (string? (problem item)) (problem item))) (watches dev))
          (hook-error dev) (build-error (monitor-of dev))))

    ;; Include inode and size to notice atomic saves and rapid replacements.
    (define (stamp path)
      (guard (e ((isinstance e OSError) #f))
        (let ((info (stat (str path))))
          (list info.st_mtime_ns info.st_size info.st_ino))))
    ;; Resolved paths are native strings. Index them once per snapshot so
    ;; a large set of files never has to search through all earlier reads.
    (define (sample-once add!)
      (let ((seen (dict)))
        (lambda (path)
          (unless (contains seen path)
            (setitem seen path #t)
            (add! (cons path (stamp path)))))))
    (define (snapshot paths)
      (let ((entries '()))
        (for-each (sample-once (lambda (entry) (set! entries (cons entry entries)))) paths)
        (reverse entries)))
    (define (resample! item)
      (define (sample entry) (cons (car entry) (stamp (car entry))))
      (set-stamps! item (map sample (stamps item))))
    (define (edited? entry) (not (equal? (cdr entry) (stamp (car entry)))))
    ;; With no listeners the first changed input identifies its owner.
    ;; Otherwise collect every changed path during that same pass.
    (define (changed-watches dev paths)
      (define (changed? item)
        (if (or (name item) (string? (refresh item)) (pair? (hooks dev)))
            (let ((changed #f))
              (for-each (lambda (entry)
                          (when (edited? entry)
                            (setitem paths (car entry) #t)
                            (set! changed #t)))
                        (stamps item))
              changed)
            (any (lambda (entry)
                   (and (edited? entry) (begin (setitem paths (car entry) #t) #t)))
                 (stamps item))))
      (filter changed? (watches dev)))
    (define (report! items labels reason)
      (let ((out (open-output-string)))
        (display "Bamboo reload " out)
        (write labels out)
        (display " failed. " out)
        (display (str reason) out)
        (let ((text (get-output-string out)))
          (for-each (lambda (item) (set-problem! item text)) items)
          (display text (current-error-port)) (newline (current-error-port))
          text)))

    ;; A failed read may name a new include. Watch both the last good set
    ;; and paths reached during this attempt so creating it retries the edit.
    (define (discover! item)
      (let ((reads '()))
        ;; Sample before reading so edits during a build are still visible
        ;; to the next poll. Keep the first stamp for repeated includes.
        (define observe! (sample-once (lambda (entry) (set! reads (cons entry reads)))))
        (guard (e (else
                    (for-each (lambda (entry) (observe! (car entry))) (stamps item))
                    (set-stamps! item reads)
                    (raise e)))
          (let ((deps ((action item) observe!)))
            (when (null? reads) (error "watch did not read any source files"))
            (set-stamps! item reads)
            (set-imports! item deps)))))

    ;; Build the idle scan only when registrations or their inputs change.
    ;; A shared include normally has one stamp. Keep distinct baselines if
    ;; the file was edited between registrations so neither owner misses it.
    (define (index-watch! dev item)
      (let ((seen (path-index dev)) (entries (checks dev)))
        (define (add! entry)
          (let ((path (car entry)) (before (cdr entry)))
            (unless (equal? before (.get seen path #t))
              (setitem seen path before)
              (set! entries (cons entry entries)))))
        (for-each add! (reverse (stamps item)))
        (set-checks! dev entries)))
    (define (rebuild-checks! dev)
      (.clear (path-index dev))
      (set-checks! dev '())
      (set-remaining! dev '())
      (for-each (lambda (item) (index-watch! dev item)) (reverse (watches dev))))

    ;; Spend at most 32 metadata reads per idle frame, even for one large
    ;; watch. Count the interval from the start of a pass. A long pass
    ;; finishes before the next one starts, even at low frame rates.
    (define (poll! dev dt)
      (set-elapsed! dev (+ (elapsed dev) dt))
      (when (and (null? (remaining dev)) (>= (elapsed dev) .25))
        (set-elapsed! dev 0.0)
        (set-remaining! dev (checks dev)))
      (let loop ((todo (remaining dev)) (budget 32))
        (cond ((or (null? todo) (zero? budget)) (set-remaining! dev todo))
              ;; Check all owners together, including files saved after
              ;; their turn in this pass, before invoking any callbacks.
              ((edited? (car todo)) (reload-changed! dev))
              (else (loop (cdr todo) (- budget 1))))))

    (define (start-poll! dev)
      (unless (cancel dev)
        (set-cancel! dev (on-frame-sync! (app dev) (lambda (dt) (poll! dev dt))))))
    (define (register! dev item)
      (define (stop!)
        (check-owner! dev)
        (when (memq item (watches dev))
          (set-watches! dev (filter (lambda (x) (not (eq? item x))) (watches dev)))
          (if (null? (watches dev)) (stop-poll! dev) (rebuild-checks! dev))))
      (start-poll! dev)
      (set-watches! dev (cons item (watches dev)))
      (index-watch! dev item)
      stop!)
    ;;> Watch a loaded library, its includes and its explicitly watched importers.
    ;;> The optional zero-argument procedure refreshes the scene after a successful batch.
    (define watch-library!
      (case-lambda
        ((dev key) (register-library! dev key #f #f))
        ((dev key after!)
         (unless (procedure? after!) (error "expected a refresh procedure"))
         (register-library! dev key #f after!))))
    ;;> Follow selected Scheme imports recursively, starting at a loaded root.
    (define (watch-library-tree! dev key follow?)
      (unless (procedure? follow?) (error "expected a library name predicate"))
      (register-library! dev key follow? #f))
    ;;> Return the currently watched library names, dependencies first.
    (define (development-libraries dev)
      (check-owner! dev)
      (filter-map name (watches dev)))
    ;;> Prepare a shader set now and again when shader-source reads change.
    (define (watch-shader! dev prepare!)
      (check-open! dev)
      (let ((item (watch #f (lambda (observe!)
                              (with-shader-source-observer observe! prepare!) '()) '() '() #f #f)))
        (discover! item)
        (register! dev item)))
    ;;> Run a zero-argument callback once per set of changed files.
    (define (watch-files! dev files reload!)
      (check-open! dev)
      (unless (and (pair? files) (list? files) (procedure? reload!))
        (error "expected files and a reload procedure"))
      (let ((paths (map (lambda (file) (str (.resolve (Path file)))) files)))
        (register! dev (watch #f #f (snapshot paths) '() #f reload!))))

    (define (reload-asset! item)
      (let ((before (stamps item)))
        ;; Only diagnostics need the exact list of changed files.
        (guard (e (else (report! (list item) (map car (filter edited? before)) e)))
          (if (action item)
              (discover! item)
              ;; A fixed list is already unique. Sample it before the
              ;; handler so another save during the handler stays visible.
              (begin
                (resample! item)
                ((refresh item))))
          (set-problem! item #f))))

    (define (clear-batch! dev)
      (set-deferred-files! dev '())
      (set-deferred-libraries! dev '())
      (set-hook-error! dev #f))
    ;;> Receive absolute changed paths and rebuilt library names once after
    ;;> a successful batch. Returns an idempotent cancellation procedure.
    (define (on-reload! dev notify!)
      (check-open! dev)
      (unless (procedure? notify!) (error "expected a reload callback"))
      (let ((entry (list notify!)))
        (set-hooks! dev (cons entry (hooks dev)))
        (lambda ()
          (check-owner! dev)
          (set-hooks! dev (filter (lambda (other) (not (eq? entry other))) (hooks dev)))
          (when (null? (hooks dev)) (clear-batch! dev)))))
    (define (notify-batch! dev paths names)
      ;; A deferred consumer may precede its dependency in the edit log.
      ;; Always use the committed graph's order for the combined batch.
      (for-each (lambda (file) (setitem paths file #t)) (deferred-files dev))
      (let* ((files (tuple->list (tuple (.keys paths))))
             (combined (append (deferred-libraries dev) names))
             (libraries (if (null? (deferred-libraries dev)) names
                            (filter (lambda (key) (member key combined))
                                    (development-libraries dev)))))
        (if (any problem (watches dev))
            (begin
              (set-deferred-files! dev files)
              (set-deferred-libraries! dev libraries))
            (begin
              (clear-batch! dev)
              (when (pair? libraries)
                (for-each
                  (lambda (refresh!)
                    (guard (e (else (set-hook-error! dev (report! '() '(components) e))))
                      (refresh!)))
                  (component-refreshes (app dev))))
              (for-each
                (lambda (entry)
                  (guard (e (else (set-hook-error! dev (report! '() '(on-reload!) e))))
                    ((car entry) files libraries)))
                (reverse (hooks dev)))))))
    ;;> Check immediately and return the names of successfully reloaded libraries.
    (define (reload-changed! dev)
      (check-open! dev)
      (set-remaining! dev '())
      (set-elapsed! dev 0.0)
      (dynamic-wind
        (lambda () (set-busy! dev #t))
        (lambda ()
          (let* ((start (monotonic))
                 (files (dict))
                 (dirty (changed-watches dev files))
                 (changed (filter (lambda (item) (not (string? (refresh item)))) dirty))
                 (plan (reload-code! dev (filter name changed))))
            (for-each (lambda (item) (unless (name item) (reload-asset! item))) changed)
            (when (pair? dirty)
              (record-restarts! dev dirty files)
              (rebuild-checks! dev)
              (when (pair? changed)
                (notify-batch! dev files plan)
                (set-files! (monitor-of dev) (tuple->list (tuple (.keys files))))
                (set-duration! (monitor-of dev) (exact (round (* 1000 (- (monotonic) start))))))
              (refresh-indicator! dev)
              (maybe-restart! dev dirty))
            plan))
        (lambda () (set-busy! dev #f)))))
  (include "private/declarations.scm" "development-sources.scm" "development-indicator.scm"))
