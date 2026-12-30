;;> Present SXML documents with WAK STX templates and Bamboo layout objects.
(define-library (bamboo stylesheet)
  (export stylesheet strict-stylesheet template apply-templates prepare-document present)
  (import (scheme base) (scheme case-lambda) (sxml stx-engine) (sxml sxml-tools) (sxml sxpath)
          (only (bamboo layout) text flow-object?))
  (begin
    ;; STX reserves the first two entries for unmatched elements and text.
    ;; Keep WAK's traversal rule and turn each text leaf into a layout object.
    (define default-rule (car (sxml:stylesheet)))
    (define text-rule (list '*TEXT* text))
    (define (stylesheet . rules)
      (cons default-rule (cons text-rule rules)))
    ;;> Raise on unmatched elements, including inside a nested selection.
    (define (strict-stylesheet . rules)
      (define (missing node rules root env)
        (error "no presentation template" (sxml:name node)))
      (cons (list '*DEFAULT* missing) (cons text-rule rules)))

    ;; Bind the context at the handler boundary so a native STX caller can
    ;; also use Bamboo templates. Nested calls restore the enclosing sheet.
    (define current-context (make-parameter #f))
    (define (rule pattern handler)
      (unless (or (symbol? pattern) (procedure? pattern))
        (error "expected tag or compiled SXPath" pattern))
      (list pattern
        (lambda (node rules root env)
          (parameterize ((current-context (list rules root env)))
            (handler node rules root env)))))
    ;;> Match a tag or selector. Bind just the node or all four STX arguments.
    (define-syntax template
      (syntax-rules ()
        ((_ pattern (node) body ...)
         (rule pattern (lambda (node rules root env) body ...)))
        ((_ pattern (node rules root env) body ...)
         (rule pattern (lambda (node rules root env) body ...)))))
    ;;> Transform one node or a node set, optionally switching stylesheets.
    (define apply-templates
      (case-lambda
        ((nodes) (apply-templates nodes #f))
        ((nodes sheet)
         (let ((context (current-context)))
           (unless context (error "apply-templates outside a template"))
           (apply stx:apply-templates nodes (or sheet (car context)) (cdr context))))))

    (define elements (sxpath '(*)))
    ;;> Build a reusable SXML document. STX path matchers walk parent links
    ;;> all the way to *TOP* when a candidate fails to match.
    (define (prepare-document source)
      (unless (and (pair? source) (symbol? (car source)))
        (error "expected an SXML element or document"))
      (let* ((doc (if (eq? (car source) '*TOP*) source (list '*TOP* source)))
             (roots (elements doc)))
        (unless (and (pair? roots) (null? (cdr roots)))
          (error "expected one document element"))
        (if (sxml:aux-node (car roots) '*PARENT*) doc (sxml:add-parents doc))))
    ;;> Start at the document element. The optional environment is passed
    ;;> through to each handler. A screen needs exactly one layout root.
    (define present
      (case-lambda
        ((source sheet) (present source sheet #f))
        ((source sheet env)
         (let* ((doc (prepare-document source))
                (node (car (elements doc))))
           (let unwrap ((result (stx:apply-templates node sheet doc env)))
             (cond ((flow-object? result) result)
                   ((and (pair? result) (null? (cdr result))) (unwrap (car result)))
                   (else (error "presentation needs one layout root"))))))))))
