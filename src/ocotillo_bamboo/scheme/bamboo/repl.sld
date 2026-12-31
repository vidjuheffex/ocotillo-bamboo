;;> Trusted development commands in an open application's live module.
(define-library (bamboo repl)
  (export make-repl close-repl! repl-eval! repl-submit! repl-reload!
          repl-library-path repl-library-loaded? repl-reload-libraries!
          repl-output repl-error repl-history attach-repl-input! attach-repl-terminal!
          attach-repl-socket! repl-socket-port)
  (import (scheme base) (scheme write) (scheme case-lambda)
          (only (srfi 1) take filter) (ocotillo python)
          (only threading get-ident Thread Event) (only queue SimpleQueue)
          (srfi 177) (bamboo repl-wire)
          (only importlib import-module) (only operator getitem setitem contains)
          (only sys stdin platform modules exception) (only os isatty)
          (rename (only os read) (read read-bytes))
          (only builtins bytearray len getattr vars bytes tuple)
          (only ocotillo.names demunge PRIVATE KEYWORD_PREFIX)
          (only ocotillo.lang.syntax ENVIRONMENT IMPORTED_VALUES)
          (only ocotillo.libraries find REGISTRY)
          (only ocotillo.lang.expand import-spec)
          (only ocotillo.lang.module Compiler compile-library publish)
          (rename (only ocotillo.lang.cps_modules evaluate) (evaluate evaluate-in-module))
          (only (bamboo application) application-scene on-frame-sync!)
          (only (bamboo scene) on-dispose!))
  (begin
    (define-record-type <repl>
      (session app thread env busy history detach readers queue cancel port) repl?
      (app app set-app!) (thread owner) (env environment set-environment!)
      (busy busy? set-busy!) (history history set-history!) (detach detach set-detach!)
      (readers readers set-readers!) (queue mailbox set-mailbox!)
      (cancel cancel set-cancel!) (port repl-socket-port set-port!))

    ;;> Create a trusted session on the scene thread of an open application.
    ;;> Pass (globals) from the module you want to edit.
    (define (make-repl application namespace)
      (let ((scene (application-scene application)))
        (unless (isinstance namespace dict) (error "expected a module's globals"))
        (let ((r (session application (get-ident) namespace #f '() #f '() #f #f #f)))
          (on-dispose! scene (lambda () (close-repl! r)))
          r)))
    (define (check-owner! r)
      (unless (and (repl? r) (= (owner r) (get-ident)))
        (error "expected a REPL on its scene thread")))
    (define (check-open! r)
      (check-owner! r)
      (unless (app r) (error "closed REPL")))
    ;;> Stop polling and release the namespace and history. Scene disposal
    ;;> calls this automatically. Repeated calls are harmless.
    (define (close-repl! r)
      (check-owner! r)
      (when (detach r) ((detach r)))
      (for-each (lambda (entry) ((cdr entry))) (readers r))
      (set-app! r #f)
      (set-environment! r #f)
      (set-history! r '()))

    ;; Use Ocotillo's CLI entry point. Compiler.evaluate_source can attach
    ;; a private registry, changing which state a later import resolves to.
    ;;> Evaluate source in the live module, returning the final value.
    ;;> Errors propagate to the caller. The optional filename labels diagnostics.
    (define repl-eval!
      (case-lambda
        ((r source) (repl-eval! r source "<bamboo>.scm"))
        ((r source filename)
         (check-open! r)
         (when (busy? r) (error "recursive REPL evaluation"))
         (dynamic-wind
           (lambda () (set-busy! r #t))
           (lambda ()
             (evaluate-in-module (Compiler (environment r)) (str source) (str filename)))
           (lambda () (set-busy! r #f))))))

    ;; Resolve the declared name in the caller's registry. A path's stem
    ;; need not match the loaded module, especially for nested libraries.
    (define (lookup-library r name)
      (check-open! r)
      (unless (and (pair? name) (list? name)) (error "expected a library name" name))
      (let* ((spec (import-spec name))
             (registry (call-method (environment r) 'get REGISTRY #f))
             (library (if registry (call-method registry 'find spec) (find spec)))
             (table (if registry (attribute-ref registry 'modules) modules))
             (target (call-method table 'get (attribute-ref library 'name) #f))
             (path (attribute-ref library 'path)))
        (cons target path)))

    (define (resolve-library r name)
      (let ((entry (lookup-library r name)))
        (unless (and (car entry) (not (none? (cdr entry))))
          (error "expected a loaded library with Scheme source" name))
        entry))

    ;;> Has this session already instantiated the Scheme library?
    (define (repl-library-loaded? r name)
      (let ((entry (lookup-library r name)))
        (and (car entry) (not (none? (cdr entry))))))

    ;;> Locate Scheme source without running its initializers. On a missing
    ;;> import, optionally report Ocotillo's candidate paths before raising.
    (define repl-library-path
      (case-lambda
        ((r name) (repl-library-path r name #f))
        ((r name missing!)
         (let ((path (cdr (lookup-library r name))))
           (when (none? path)
             (when missing!
               (let ((registry (.get (environment r) REGISTRY #f))
                     (observe (lambda (file) (missing! (str file)))))
                 (if registry
                     (call/kw find (import-spec name)
                       (configuration (attribute-ref registry 'configuration) watch observe))
                     (call/kw find (import-spec name) (watch observe)))))
             (error "missing Scheme library source" name))
           (str path)))))

    ;; Ocotillo 0.16 emits these runtime imports, identity guards and
    ;; literal constants into the globals used by previously compiled code.
    ;; Do not carry over compiler environments, macros or import tables.
    (define runtime-prefixes
      (tuple (vector "_Z_guard_" "_Z_pairs_" "_Z_arithmetic_" "_Z_builtins_"
                     "_Z_symbol_" "_Z_symbolx_" "_Z_character_" "_Z_characterx_"
                     "_Z_number_" "_Z_numberx_" "_Z_vector_kind_" "_Z_vector_procedure_")))

    ;;> Recompile a dependency-ordered list in place. Keep the original
    ;;> globals dictionaries for retained procedures. Delay publishing
    ;;> exports to other importers until every library has compiled.
    (define (repl-reload-libraries! r names)
      (check-open! r)
      (let ((undo '()) (commit '()))
        (define (compile! name)
          (let* ((library (resolve-library r name)) (target (car library))
                 (env (vars target)) (old (.copy env))
                 (fields '()) (imports (.get old IMPORTED_VALUES (dict))))
            (set! undo (cons (lambda () (.clear env) (.update env old)) undo))
            ;; A fresh set of compiler bindings also drops removed macros
            ;; and stale imports. Preserve module identity and the registry.
            (.clear env)
            ;; An initializer may call a saved snapshot before redefining
            ;; its fields. Keep old values temporarily, but rebuild imports
            ;; and syntax from scratch. Cached cooperative code compares
            ;; guard targets by identity and falls back on a changed target.
            (for-each
              (lambda (key)
                (cond
                  ((or (.startswith key runtime-prefixes) (equal? key "_Z_request"))
                   (setitem env key (getitem old key)))
                  ((and (or (not (.startswith key PRIVATE)) (.startswith key KEYWORD_PREFIX))
                        (not (.startswith key "__")) (not (equal? key "_macro_"))
                        (not (contains imports key)))
                   (set! fields (cons key fields))
                   (setitem env key (getitem old key)))))
              (tuple->list (tuple (.keys old))))
            (for-each (lambda (key)
                        (when (contains old key) (setitem env key (getitem old key))))
                      (cons REGISTRY '("__name__" "__package__" "__spec__" "__loader__"
                                       "__builtins__" "__cached__" "__doc__")))
            ;; Library initializers run behind Ocotillo's foreign frame.
            ;; Raise in the caller's restored handler context on unwind.
            (let ((finished? #f))
              (dynamic-wind
                (lambda () #f)
                (lambda ()
                  (compile-library target (cdr library) (import-spec name))
                  (set! finished? #t))
                (lambda ()
                  (unless finished? (error "reload failed" name (str (exception)))))))
            (let ((defined (attribute-ref (getitem env ENVIRONMENT) 'defined))
                  (imported (.get env IMPORTED_VALUES (dict))))
              (for-each (lambda (key)
                          (unless (or (contains defined key) (contains imported key))
                            (.pop env key #f)))
                        fields))
            (setitem env "__file__" (getitem old "__file__"))
            ;; publish compares prior export values to current bindings.
            ;; Seed only names still exported by the new revision.
            (set! commit
              (cons (lambda ()
                      (let ((previous (getitem old "__scheme_exports__"))
                            (current (getitem env "__scheme_exports__")))
                        (for-each
                          (lambda (key)
                            (when (contains previous key)
                              (setitem current key (getitem previous key))))
                          (tuple->list (tuple (.keys current))))
                        (publish env)))
                    commit))))
        (guard (e (else (for-each (lambda (restore) (restore)) undo) (raise e)))
          (for-each compile! names))
        (for-each (lambda (install) (install)) (reverse commit))
        names))

    ;;> Recompile a loaded Scheme library in place and return its name.
    ;;> Top-level forms run again. Keep persistent state in another library.
    (define (repl-reload! r name)
      (repl-reload-libraries! r (list name))
      name)

    ;;> Return up to 100 submitted source strings, newest first.
    (define (repl-history r)
      (check-open! r)
      (map string-copy (history r)))
    (define (message reason)
      (let ((name (getattr reason "name" #f)))
        (if (and (isinstance reason NameError) (string? name))
            (string-append "Unbound name: " (demunge name))
            (str reason))))

    ;; Keep only source text. A command can return an entire scene.
    ;;> Record a command and return a reply containing captured Scheme
    ;;> output, the printed final value and a separate error stream.
    (define (repl-submit! r source)
      (check-open! r)
      (let ((recent (history r)) (out (open-output-string)) (err (open-output-string)))
        (set-history! r (cons (string-copy source)
                              (if (< (length recent) 100) recent (take recent 99))))
        (parameterize ((current-output-port out) (current-error-port err))
          (guard (reason (else (display (message reason) err) (newline err)))
            (let ((value (repl-eval! r source)))
              (unless (none? value) (write value) (newline)))))
        (reply (get-output-string out) (get-output-string err))))

    ;; One custom poller per session. Old cancellation handles cannot detach
    ;; a replacement, even when a command installs it during dispatch.
    ;;> Poll once per frame, even while paused. Return a source string,
    ;;> false when idle, or EOF to detach. The receiver gets each reply.
    ;;> Replace the previous custom poller and return a cancellation procedure.
    (define (attach-repl-input! r poll receive)
      (check-open! r)
      (unless (and (procedure? poll) (procedure? receive))
        (error "expected REPL input and reply procedures"))
      (let ((cancel #f))
        (define (stop!)
          (check-owner! r)
          (when cancel
            (cancel)
            (set! cancel #f)
            (set-detach! r #f)))
        (define (frame dt)
          (guard (reason (else (stop!) (display (message reason) (current-error-port))
                               (newline (current-error-port))))
            (let ((source (poll)))
              (cond ((eof-object? source) (stop!))
                    (source (receive (repl-submit! r source)))))))
        (when (detach r) ((detach r)))
        (set! cancel (on-frame-sync! (app r) frame))
        (set-detach! r stop!)
        stop!)))
  (include "repl-workers.scm")
  (include "repl-terminal.scm")
  (include "repl-socket.scm"))
