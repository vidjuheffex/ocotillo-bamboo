;; One root owns its import policy. Two roots may reach the same module
;; through different paths. Read it once, but apply both policies.
(define-record-type <root>
  (root key follow after automatic) root?
  (automatic automatic?)
  (key root-key) (follow follow) (after after))
(define (library-table items)
  (let ((table (dict)))
    (for-each (lambda (item)
                (when (name item) (setitem table (import-spec (name item)) item))) items)
    table))

(define (dependencies item table)
  (filter-map (lambda (key) (.get table (import-spec key) #f)) (imports item)))

(define (library-graph dev registrations pending created!)
  (define console (development-repl dev))
  (define previous (library-table (watches dev)))
  (define selected (dict))
  (define nodes '())
  (define (select! key)
    (let* ((spec (import-spec key)) (cached (.get previous spec #f)))
      (or (.get selected spec #f)
          (let ((item
                  (if (and cached (not (memq cached pending))) cached
                      (let ((next (watch key (lambda (observe!)
                                               ((read-library dev)
                                                 (repl-library-path console key observe!)
                                                 observe!))
                                         '() '() #f #f)))
                        (created! next)
                        (discover! next)
                        next))))
            (setitem selected spec item)
            (set! nodes (cons item nodes))
            item))))
  (define (select-root! registration)
    (let ((seen (dict)) (include? (follow registration)))
      (define (visit key)
        (let ((spec (import-spec key)))
          (unless (contains seen spec)
            (setitem seen spec #t)
            (let ((item (select! key)))
              (when include?
                (for-each (lambda (other) (when (include? other) (visit other)))
                          (imports item)))))))
      (visit (root-key registration))))
  ;; Order the union, including edges between independently watched roots.
  (define ordered '())
  (define (order! item stack)
    (let ((key (name item)))
      (when (member key stack) (error "library import cycle" (reverse (cons key stack))))
      (unless (memq item ordered)
        (for-each (lambda (other) (order! other (cons key stack)))
                  (dependencies item selected))
        (set! ordered (cons item ordered)))))
  (for-each select-root! registrations)
  (for-each (lambda (item) (order! item '())) (reverse nodes))
  (reverse ordered))

(define (install-graph! dev registrations libraries)
  (set-roots! dev registrations)
  (set-watches! dev (append libraries (filter (lambda (item) (not (name item))) (watches dev)))))

(define (register-library! dev key follow? after!)
  (check-open! dev)
  ;; Explicit registrations can add hooks to an automatically reached
  ;; dependency. Removing the hook leaves the automatic watch intact.
  (when (any (lambda (entry) (and (not (automatic? entry)) (equal? key (root-key entry)))) (roots dev))
    (error "library already watched" key))
  (unless (repl-library-loaded? (development-repl dev) key)
    (error "expected a loaded library with Scheme source" key))
  (let ((registration (root key follow? after! #f)))
    (define (change! next)
      (let ((libraries (library-graph dev next '() (lambda (item) #f))))
        (install-graph! dev next libraries)
        (if (null? (watches dev)) (stop-poll! dev)
            (begin (start-poll! dev) (rebuild-checks! dev)))))
    (change! (cons registration (roots dev)))
    (lambda ()
      (check-owner! dev)
      (when (memq registration (roots dev))
        (change! (filter (lambda (other) (not (eq? registration other))) (roots dev)))))))

;; A previously detached module may still have an instance in the REPL.
;; Treat every newly reached library as changed, even if already loaded.
(define (affected-libraries libraries created)
  (let ((table (library-table libraries)) (plan '()))
    (for-each
      (lambda (item)
        (when (or (memq item created)
                  (any (lambda (other) (memq other plan)) (dependencies item table)))
          (set! plan (cons item plan))))
      libraries)
    (reverse plan)))

;; Keep the last working graph on failure. Merge candidate inputs into a
;; pending watch so creating a missing module or fixing a new cycle retries
;; the whole transaction without requiring another save of its importer.
(define (retain-inputs! pending created)
  (let ((item (car pending)) (seen (dict)) (entries '()))
    (define (add! entry)
      (unless (contains seen (car entry))
        (setitem seen (car entry) #t)
        (set! entries (cons entry entries))))
    (for-each add! (stamps item))
    (for-each (lambda (node) (for-each add! (stamps node))) created)
    (set-stamps! item entries)))

(define (refresh-library! dev item)
  (for-each
    (lambda (entry)
      (when (and (after entry) (equal? (root-key entry) (name item)))
        (guard (e (else (report! (list item) (list (name item)) e))) ((after entry)))))
    (roots dev)))

(define (reload-code! dev edits)
  (if (null? edits) '()
      (let ((pending (delete-duplicates
                       (append edits (filter (lambda (x) (and (name x) (problem x)))
                                             (watches dev))) eq?))
            (created '()) (console (development-repl dev)))
        ;; Consume all edits, even if the first declaration fails to parse.
        (for-each resample! edits)
        (guard (e (else (retain-inputs! pending created)
                        (report! pending (map name pending) e) '()))
          (let* ((graph (library-graph dev (roots dev) pending
                          (lambda (item) (set! created (cons item created)))))
                 (affected (affected-libraries graph created))
                 (members (revision-members (revision-owner dev)))
                 (owned? (lambda (item) (assoc (name item) members)))
                 (plan (if (any owned? affected)
                           (affected-libraries graph (append created (filter owned? graph)))
                           affected))
                 (names (map name plan)))
            ;; Fresh imports are initialized by their first consumer. Do
            ;; not run the new module twice or load it before validation.
            (parameterize ((current-revision-owner (revision-owner dev)))
              (repl-reload-libraries! console
                (filter (lambda (key) (repl-library-loaded? console key)) names)))
            (install-graph! dev (roots dev) graph)
            (for-each (lambda (item) (refresh-library! dev item)) plan)
            names)))))

;; PEP 610 records the checkout even when the import provider lives in
;; site-packages. Only local editable directories are source roots.
(define (editable-roots)
  (define (checkout dist)
    (guard (e (else #f))
      (let ((text (call-method dist 'read-text "direct_url.json")))
        (and (not (none? text))
             (let* ((data (loads text)) (info (.get data "dir_info" (dict)))
                    (url (urlsplit (.get data "url" ""))))
               (and (eq? (.get info "editable" #f) #t)
                    (equal? url.scheme "file") (equal? url.netloc "")
                    (let ((dir (Path (url2pathname url.path))))
                      (and (call-method dir 'is-absolute) (.resolve dir)))))))))
  (filter-map checkout (tuple->list (tuple (distributions)))))

(define (discover-application! dev entry)
  (define console (development-repl dev))
  (define source (.resolve (Path entry)))
  (define directories (cons (attribute-ref source 'parent) (editable-roots)))
  (define seen '())
  (define selected '())
  (define members (revision-members (revision-owner dev)))
  (define (inspect path observe! boundary!)
    (inspect-application-source path observe! boundary!
      (lambda (kind)
        (when (and (eq? kind 'state)
                   (not (any (lambda (entry) (equal? (cdr entry) path)) members)))
          (boundary!)))))
  (define (local? path)
    (and (.endswith (str path) ".sld")
         (not (contains (attribute-ref path 'parts) "site-packages"))
         (any (lambda (dir) (call-method path 'is-relative-to dir)) directories)))
  (define (follow? key)
    (if (member key seen) (member key selected)
        (guard (e (else #f))
          (local? (.resolve (Path (repl-library-path console key)))))))
  (define (visit key)
    (unless (member key seen)
      (set! seen (cons key seen))
      (when (repl-library-loaded? console key)
        (let ((path (.resolve (Path (repl-library-path console key)))))
          (when (local? path)
            (let ((safe? #t) (paths '()))
              (define (observe! file) (set! paths (cons file paths)))
              (define imports
                (inspect (str path) observe! (lambda () (set! safe? #f))))
              (if safe? (set! selected (cons key selected))
                  (watch-startup! dev (str path) paths "Library owns state or runs startup forms."))
              (for-each visit imports)))))))
  (let ((paths '()))
    (for-each visit (library-imports (str source) (lambda (file) (set! paths (cons file paths)))))
    (watch-startup! dev (str source) paths "Startup code runs once per application."))
  ;; Recheck the candidate before the transaction. A newly added initializer
  ;; must not run just because the previous version contained only procedures.
  (set-read-library! dev
    (lambda (path observe!)
      (inspect path observe!
        (lambda () (error "New state or startup forms require a restart" path)))))
  (let ((registrations (map (lambda (key) (root key follow? #f #t)) selected)))
    (install-graph! dev registrations
      (library-graph dev registrations '() (lambda (item) #f)))
    (rebuild-checks! dev)
    (when (pair? selected) (start-poll! dev))))
