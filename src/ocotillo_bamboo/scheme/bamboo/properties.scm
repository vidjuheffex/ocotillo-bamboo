;; Names belong to the component. Expressions in a style clause are ordinary
;; Scheme and can safely use the same names as component properties.
(define-record-type <property-block>
  (block entries styles) property-block?
  (entries property-entries) (styles property-styles))
(define (property-ref props name . fallback)
  (let ((entry (assq name (property-entries props))))
    (cond (entry (cdr entry))
          ((pair? fallback) (car fallback))
          (else (error "missing required property" name)))))
(define (merge-blocks . groups)
  (unless (every property-block? groups) (error "expected a property group"))
  (block (append-map property-entries (reverse groups))
         (append-map property-styles groups)))
(define-syntax attribute
  (syntax-rules (style)
    ((_ (style decl ...)) (block '() (list decl ...)))
    ((_ (name expression)) (block (list (cons 'name expression)) '()))
    ((_ group) group)))
(define-syntax @
  (syntax-rules ()
    ((_ entry ...) (merge-blocks (attribute entry) ...))))

;; Only identity and behavior belong here. Geometry and paint use the
;; ordinary declaration procedures inside a style clause.
(define (layout-property entry)
  (let ((v (cdr entry)))
    (case (car entry)
      ((key) (prop 'key v))
      ((scroll-position) (scroll-position v))
      ((scroll-direction) (scroll-direction v))
      ((scrollbar) (scrollbar v))
      ((overscan) (overscan v))
      ((item-version renderer-id)
       (unless (or (not v) (procedure? v)) (error "expected a procedure" (car entry)))
       (prop (car entry) v))
      (else (error "unknown layout property, put layout and paint declarations inside style" (car entry))))))
