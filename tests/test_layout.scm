(import (scheme base) (scheme process-context) (srfi 64)
        (sxml sxml-tools) (bamboo layout) (bamboo stylesheet))

(test-begin "layout")
(define results (test-runner-current))
(test-equal "explicit leading preserves empty lines" 60
  (cadr (preferred-size (text "A\n\nB" (@ (style (line-height 20)))) 300)))
(test-equal "tracked lines share the same leading" 40
  (cadr (preferred-size (text "A\nB" (@ (style (line-height 20) (letter-spacing 1)))) 300)))
(test-equal "line boxes inherit a vertical grid" 48
  (cadr (preferred-size (column (@ (style (baseline-grid 4) (line-height 21))) (text "A\nB")) 300)))
(test-equal "paragraph uses explicit leading" 40
  (cadr (preferred-size (paragraph (@ (style (line-height 20))) "First\nSecond") 300)))
(test-equal "custom leading wraps shaped words at spaces" 60
  (cadr (preferred-size (text "one two three" (@ (style (font-size 10) (line-height 20)))) 32)))
(define (rects root w h) (map placement-rect (placement-children (layout root w h))))
(test-equal "shares redistribute after a maximum"
  '((0 0 240 100) (256 0 500 100) (772 0 300 100))
  (rects (row (@ (style (gap 16))) (box (@ (style (width 240))))
              (box (@ (style (width (fill 3)) (max-width 500)))) (box (@ (style (width 'fill))))) 1072 100))
(test-equal "minimums reserve space"
  '((0 0 80 10) (80 0 20 10))
  (rects (row (box (@ (style (width 'fill) (min-width 80)))) (space)) 100 10))
(test-equal "fit wraps nested content and padding"
  '((4 4 92 24) (4 30 92 16))
  (rects (column (@ (style (padding 4) (gap 2))) (row (@ (style (padding 2))) (box (@ (style (height 20))))) (space)) 100 50))
(test-equal "start end and center"
  '((0 5 20 10) (80 5 20 10))
  (rects (row (@ (style (justify 'between) (align 'center)))
              (box (@ (style (width 20) (height 10)))) (box (@ (style (width 20) (height 10))))) 100 20))
(test-equal "percent resolves inside padding"
  '((8 4 50 20)) (rects (stack (@ (style (padding 4 8))) (box (@ (style (width (percent 50)))))) 116 28))
(test-equal "grid tracks"
  '((0 0 20 20) (24 0 76 20) (0 24 20 20))
  (rects (grid (@ (style (tracks 20 'fill) (gap 4))) (box) (box) (box)) 100 44))
(test-equal "wrap runs"
  '((0 0 35 10) (0 12 35 10))
  (rects (wrap (@ (style (gap 2))) (box (@ (style (width 35) (height 10)))) (box (@ (style (width 35) (height 10))))) 60 50))
(test-equal "last style wins" 20
  (property (box (@ (style (height 8) (width 4) (height 20)))) 'height))
(test-error "invalid weight" #t (fill 0))
(test-error "unknown dimension" #t (width 'typo))
(define doc '(pack (item (@ (id a)) "A") (item (@ (id b)) "B")))
(define sheet
  (stylesheet
    (template 'pack (n) (row (apply-templates (sxml:content n))))
    (template 'item (n) (box (@ (key (sxml:attr n 'id)) (style (width 15)))))))
(define list-view
  (stylesheet
    (template 'pack (n) (column (apply-templates (sxml:content n))))
    (template 'item (n) (text (sxml:text n) (@ (key (sxml:attr n 'id)) (style (height 10)))))))
(define tree (layout (present doc sheet) 30 40))
(test-equal "half open hit" 'b (hit-test tree 15 0))
(test-equal "outside" #f (hit-test tree 30 0))
(test-equal "list and attributes" 'b (hit-test (layout (present doc list-view) 30 40) 2 10))
(test-equal "source order" '(a b) (layout-keys tree))
(test-equal "topmost wins" 'top (hit-test (layout (stack (box (@ (key 'bottom))) (box (@ (key 'top)))) 20 20) 5 5))
(test-equal "cycle unique targets" 'a (next-key tree 'b 1))
(test-equal "reverse cycle" 'b (next-key tree #f -1))
(test-equal "direction from center" 'b (direction-key tree 'a 'right))
(test-equal "retain at edge" 'b (direction-key tree 'b 'right))
(test-equal "default traversal through an unmatched wrapper" 'a
  (hit-test (layout (present (list 'wrapper doc) sheet) 30 20) 0 0))
(test-equal "scroll clips visible hits"
  #f (hit-test (layout (column (@ (style (scroll-offset 0 20))) (box (@ (key 'k) (style (height 60))))) 40 20) 0 25))
(test-equal "custom layout protocol"
  '((5 2 10 10)) (rects (custom-layout (lambda (kids w h measure) '((5 2 10 10))) (box)) 15 15))
(test-error "bad custom output" #t
  (layout (custom-layout (lambda args '()) (box)) 5 5))
(test-equal "resolving caps can release a minimum"
  '((0 0 10 5) (10 0 45 5) (55 0 45 5))
  (rects (row (box (@ (style (width 'fill) (max-width 10)))) (box (@ (style (width 'fill) (min-width 40)))) (space)) 100 5))
(test-equal "percent and gap share the same content width"
  '((0 0 50 5) (60 0 40 5))
  (rects (row (@ (style (gap 10))) (box (@ (style (width (percent 50))))) (space)) 100 5))
(test-equal "adaptive tracks"
  '((0 0 50 10) (60 0 50 10) (0 20 50 10))
  (rects (grid (@ (style (auto-tracks 40) (gap 10))) (box) (box) (box)) 110 30))
(test-equal "height from constrained text width"
  '((0 0 25 40))
  (map placement-rect (placement-children
    (layout (column (text "abcdefgh" (@ (style (max-width 25))))) 100 200
      (lambda (s fs w) (list 25 (if (<= w 25) 40 10)))))))
(test-equal "inline fragments share a line and break at the next word"
  '((0 0 18 12) (18 0 6 12) (0 12 24 12))
  (rects (flow (text "one four" (@ (style (font-size 10))))) 38 100))
;; Changing a sibling count should leave the already placed prefix intact.
(define (two-plus extra)
  (row (box (@ (style (width 12)))) (box (@ (style (width 12)))) extra))
(define prefix (layout (two-plus #f) 80 20))
(define (unexpected-metrics . args) (error "unexpected text measurement"))
(define (update-layout obj previous)
  (relayout obj 80 20 unexpected-metrics previous (lambda (obj) #f)))
(define extended (update-layout (two-plus (box (@ (style (width 10))))) prefix))
(test-assert "adding a child retains unaffected sibling placement"
  (eq? (car (placement-children prefix)) (car (placement-children extended))))
(test-equal "incremental placement agrees with fresh layout" '((0 0 12 20) (12 0 12 20) (24 0 10 20))
  (map placement-rect (placement-children extended)))
(define displacement 1)
(define mutable-custom
  (custom-layout (lambda (kids w h measure) (list (list displacement 0 5 5))) (box)))
(define first-custom (layout mutable-custom 80 20))
(set! displacement 6)
(test-equal "custom arranger can read external state" '(6 0 5 5)
  (placement-rect (car (placement-children (update-layout mutable-custom first-custom)))))
(test-error "negative duration" #t (transition-layout -1))
(define visits '())
(define resolves 0)
(define (panel size tail)
  (column (box (@ (style (height 8))))
          (virtual-grid '#(a b c d e) values (lambda (id) (box))
            (@ (key 'items) (style (height size) (item-height 24))))
          (box (@ (style (height tail))))))
(define (refill old size tail)
  (set! visits '())
  (set! resolves 0)
  (relayout (panel size tail) 100 100 (lambda args '(0 0)) old
    (lambda (o) (set! visits (cons (flow-kind o) visits)))
    (lambda (o) (set! resolves (+ 1 resolves)) 48)))
(define fresh-panel (refill (layout (panel 48 10) 100 100) 48 10))
(test-assert "refill skips unchanged parent" (not (memq 'column visits)))
(test-equal "newly visible row" 8 (cadr (placement-rect (find-placement fresh-panel 'c))))
(refill fresh-panel 48 12)
(test-equal "later sibling miss resolves viewport once" 1 resolves)
(test-equal "changed viewport height reflows siblings" 44
  (cadr (placement-rect (car (cddr (placement-children (refill fresh-panel 36 10)))))))
(define sidebar (scroll-view (@ (key 'side)) (column (text "Filters") (box (@ (style (height 200)))))))
(define measured 0)
(define (metrics . args) (set! measured (+ 1 measured)) '(50 12))
(define old-side (layout sidebar 120 100 metrics))
(set! measured 0)
(relayout sidebar 120 100 metrics old-side (lambda (obj) #f))
(test-equal "unchanged scroll content keeps measured extent" 0 measured)
(define shared-label (text "Shared"))
(define (measure-twice children w h measure)
  (measure (car children) w)
  (measure (car children) w)
  (measure (car children) (/ w 2))
  (list (list 0 0 w h)))
(set! measured 0)
(define measured-flow (custom-layout measure-twice shared-label))
(layout measured-flow 80 30 metrics)
(test-equal "measure each width once" 2 measured)
(layout measured-flow 80 30 metrics)
(test-equal "measurement cache is local to one pass" 4 measured)
(define (moving-field x)
  (column (custom-layout (lambda (kids w h measure) (list (list x 0 8 8)))
                         (@ (style (height 20))) (box (@ (key 'caret))))))
(define initial-field (layout (moving-field 1) 80 40))
(define arranged-kinds '())
(define updated-field
  (relayout (moving-field 7) 80 40 metrics initial-field
            (lambda (obj) (set! arranged-kinds (cons (flow-kind obj) arranged-kinds)))))
(test-equal "custom callback moves caret" 7
  (car (placement-rect (find-placement updated-field 'caret))))
(test-equal "custom refresh leaves parent intact" '(box custom) arranged-kinds)
(test-end "layout")
(exit (zero? (test-runner-fail-count results)))
