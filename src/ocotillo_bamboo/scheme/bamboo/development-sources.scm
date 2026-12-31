;; Follow declarations without evaluating top-level forms. Selection of
;; stable libraries belongs to the application that registered the tree.
(define (library-imports path observe!)
  (define parent (attribute-ref (Path path) 'parent))
  (define imports '())
  (define (record! spec)
    (when (pair? spec)
      (case (car spec)
        ((only except rename prefix) (record! (cadr spec)))
        (else (set! imports (cons spec imports))))))
  (define (read-file file)
    (observe! file)
    (let ((text (call-method (Path file) 'read-text "utf8")))
      (tuple->list (tuple (read-source text file)))))
  (define (visit form stack)
    (when (pair? form)
      (define (recurse item) (visit item stack))
      (case (car form)
        ((define-library) (for-each recurse (cddr form)))
        ((begin) (for-each recurse (cdr form)))
        ((cond-expand)
         (for-each recurse (tuple->list (tuple (cond-expand-body (list->vector (cdr form)))))))
        ((import) (for-each record! (cdr form)))
        ((include include-ci include-library-declarations)
         ;; Ocotillo resolves nested includes against the declaring library.
         (for-each
           (lambda (name)
             (let ((file (str (.resolve (.joinpath parent (str name))))))
               (when (member file stack) (error "include cycle" file))
               (for-each (lambda (item) (visit item (cons file stack))) (read-file file))))
           (cdr form))))))
  (for-each (lambda (form) (visit form (list path))) (read-file path))
  imports)

;; One root owns its import policy. Two roots may reach the same module
;; through different paths. Read it once, but apply both policies.
(define-record-type <root>
  (root key follow after) root?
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
                                               (library-imports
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
  (when (any (lambda (entry) (equal? key (root-key entry))) (roots dev))
    (error "library already watched" key))
  (unless (repl-library-loaded? (development-repl dev) key)
    (error "expected a loaded library with Scheme source" key))
  (let ((registration (root key follow? after!)))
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
                 (plan (affected-libraries graph created))
                 (names (map name plan)))
            ;; Fresh imports are initialized by their first consumer. Do
            ;; not run the new module twice or load it before validation.
            (repl-reload-libraries! console
              (filter (lambda (key) (repl-library-loaded? console key)) names))
            (install-graph! dev (roots dev) graph)
            (for-each (lambda (item) (refresh-library! dev item)) plan)
            names)))))
