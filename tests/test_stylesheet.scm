(import (scheme base) (scheme process-context) (srfi 64)
        (ssax multi-parser) (sxml stx-engine) (sxml sxpath) (sxml sxml-tools)
        (bamboo layout) (bamboo stylesheet))

(test-begin "WAK presentations")
(define results (test-runner-current))
(define kit '(gear (item (@ (id "a") (packed "yes")) "Flask")
                   (item (@ (id "b")) "Bag")))
(define packed (sxpath "item[@packed='yes']"))
(define items (sxpath '(item)))
(define slots
  (stylesheet
    (template 'item (n) (text (sxml:text n) (@ (key (list 'slot (sxml:attr n 'id))))))))
(define guide
  (stylesheet
    (template 'gear (n)
      (row (apply-templates (packed n) slots)
           (apply-templates (items n))))
    (template packed (n) (box (@ (key 'highlight))))
    (template 'item (n) (box (@ (key (sxml:attr n 'id)))))))
(define (keys obj) (layout-keys (layout obj 320 80)))
(test-equal "one XPath selects slots and matches cards, then falls through"
  '((slot "a") highlight "b") (keys (present kit guide)))
(define doc (prepare-document (list '*TOP* kit)))
(test-assert "preparation is reusable" (eq? doc (prepare-document doc)))
(define parsed
  ((ssax:multi-parser 'parent)
   (open-input-string "<gear><item id='a' packed='yes'>Flask</item><item id='b'>Bag</item></gear>")))
(test-assert "preserve parent links from the WAK parser" (eq? parsed (prepare-document parsed)))
(test-equal "SSAX input and quoted SXML agree"
  (keys (present doc guide)) (keys (present parsed guide)))
(test-equal "document whitespace stays outside the presentation"
  (keys (present doc guide)) (keys (present (list '*TOP* "\n" kit "\n") guide)))
(test-error "multiple document elements" #t (prepare-document '(*TOP* (a) (b))))
(test-equal "raw WAK can run the same rules"
  '((slot "a") highlight "b")
  (keys (stx:apply-templates (car ((sxpath '(gear)) doc)) guide doc #f)))
(test-equal "long handler receives original root, sheet and environment"
  '("a" "b")
  (keys (present doc
    (stylesheet
      (template 'gear (n rules root env)
        (column (stx:apply-templates ((sxpath '(gear item)) root) rules root env)))
      (template 'item (n rules root env) (box (@ (key (sxml:attr n env))))))
    'id)))
(test-equal "WAK traverses unmatched elements, text becomes a flow"
  '("before" "inside" "after")
  (map (lambda (f) (property f 'string))
    (flow-children
      (present '(p "before" (em "inside") "after")
        (stylesheet (template 'p (n) (row (apply-templates (sxml:content n)))))))))
(test-error "strict mode catches missing item" #t
  (present kit (strict-stylesheet (template 'gear (n) (row (apply-templates (items n)))))))
(test-equal "native rule and template share STX first-match order"
  '(native)
  (keys (present kit
    (stylesheet (list 'gear (lambda (n rules root env) (box (@ (key 'native)))))
                (template 'gear (n) (box (@ (key 'other))))))))
(test-error "no dangling template context" #t (apply-templates (items kit)))
(test-error "top-level siblings need a container" #t (present kit (stylesheet)))
(test-end "WAK presentations")
(exit (zero? (test-runner-fail-count results)))
