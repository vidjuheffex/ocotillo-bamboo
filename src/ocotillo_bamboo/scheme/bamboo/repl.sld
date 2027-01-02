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
          (only (bamboo private revisions) current-revision-owner stage-batch!
                current-procedure-libraries revise-body!)
          (only importlib import-module) (only operator getitem) (ocotillo reload)
          (only sys stdin platform modules exception) (only os isatty)
          (rename (only os read) (read read-bytes))
          (only builtins bytearray len getattr bytes)
          (only ocotillo.names demunge)
          (only ocotillo.libraries find REGISTRY)
          (only ocotillo.lang.expand import-spec)
          (only ocotillo.lang.module Compiler)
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

    ;;> Reload a dependency-ordered batch in one Ocotillo transaction.
    ;;> Return the names after all commit hooks have run.
    (define (repl-reload-libraries! r names)
      (check-open! r)
      (let ((registry (.get (environment r) REGISTRY #f)) (current #f) (finished? #f))
        ;; A host REPL can target a different embedded session.
        (define (invoke proc arg)
          (if registry (call/kw proc arg (registry registry)) (proc arg)))
        (define (compile!)
          (for-each (lambda (name)
                      (set! current name)
                      (let ((owner (current-revision-owner)))
                        (cond ((member name (current-procedure-libraries))
                               (invoke revise-body! name))
                              (owner (owner name (lambda () (invoke reload-library! name))))
                              (else (invoke reload-library! name)))))
                    names)
          (set! current #f)
          names)
        ;; Initializers run behind a foreign frame. Report failures in
        ;; the caller's handler context once Ocotillo has unwound.
        (dynamic-wind
          (lambda () #f)
          (lambda ()
            (invoke call-with-reload-transaction (lambda () (stage-batch! names compile!)))
            (set! finished? #t)
            names)
          (lambda ()
            (unless (or finished? (member current (current-procedure-libraries)))
              (error "reload failed" (or current names) (str (exception))))))))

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
