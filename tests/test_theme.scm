(import (scheme base) (scheme cxr) (scheme process-context) (srfi 64)
        (bamboo prompts) (bamboo layout) (bamboo theme) (bamboo widgets)
        (prefix (bamboo interaction) i:))
(test-begin "widget themes")
(define results (test-runner-current))
(define palette
  (theme night-theme (corner-radius 0)
    (widget-defaults 'button (background "blue")
      (when-state 'hover (background "green")))
    (widget-variant 'button 'danger (color "red"))))
(define (look states name . extra)
  (box (@ (style (apply widget-resolved-style palette 'button name states
              (variant 'danger) extra)))))
(test-equal "blue" (property (look '() 'face) 'background))
(test-equal "green" (property (look '(hover) 'face) 'background))
(test-equal "red" (property (look '() 'label) 'color))
(test-equal "pink" (property (look '(hover) 'face (background "pink")) 'background))
(test-equal 0 (property (look '() 'face) 'radius))
(define choice 0)
(define tabs (i:radio-group-behavior 'tabs "" (i:bind-value choice) '("A" "B")))
(define group (i:make-controls (list tabs) (lambda () #f)))
(define (frame-radius skin)
  (property (car (flow-children (control-view group tabs skin))) 'radius))
(test-equal "square options have a square focus frame" 0 (frame-radius palette))
(test-equal "unthemed frame retains rounding" 9 (frame-radius night-theme))
(test-equal 6 (property (look '() 'face (part 'face (radius 6))) 'radius))
(test-equal "white" (property (look '(hover pressed) 'label
  (part 'label (when-state '(hover pressed) (color "white")))) 'color))
(test-assert (flow-object? (button (@ (key 'ok) (label "OK") (on-click values)
                                    (style (background "blue") (color "red"))))))
(define events '())
(define (receive phase x y)
  (set! events (cons (list phase x y) events)) #t)
(define g (i:make-controls (list (i:interaction 'dial receive)) (lambda () #f)))
(define tree (layout (row (box (@ (style (width 10)))) (box (@ (key 'dial) (style (width 50))))) 100 60))
(i:control-pointer! g tree 'down 20 20)
(i:control-pointer! g tree 'move 90 25)
(i:control-pointer! g tree 'up 90 25)
(test-equal '((down 10 20) (drag 80 25) (up 80 25)) (reverse events))
(i:control-command! g 'left tree)
(test-equal '(left #f #f) (car events))
(define ok (i:button-behavior 'ok "OK" values))
(define buttons (i:make-controls (list ok) (lambda () #f)))
(define styled (control-view buttons ok palette (variant 'danger)))
(define (first-child n) (car (flow-children n)))
(define (button-metrics node)
  (let ((face (first-child node)))
    (list (property node 'height) (property face 'padding)
          (property (first-child (first-child face)) 'font-size))))
(define roomy (theme night-theme (spacing-unit 6) (base-font-size 18)))
(define studio
  (theme night-theme (spacing-x 6) (spacing-y 3) (spacing-name 'panel 3)
         (baseline-grid 4) (line-height 20)
         (typography 'heading (font-size 22) (font-weight 700) (line-height 28))
         (typography 'label (font-weight 600))))
(test-equal "axis multiples and named spaces" '(18 9 12)
  (with-theme studio (list (horizontal-spacing 'panel) (vertical-spacing 'panel) (spacing 'panel))))
(test-equal "inspector uses both axes" '(9 18 9 18)
  (with-theme studio (property (property-inspector (@ (key 'studio))) 'padding)))
(test-equal "semantic type overrides inherited leading" 28
  (with-theme studio (property (text "Heading" (@ (style (type-style 'heading)))) 'line-height)))
(test-equal "widget label typography" 600
  (property (first-child (first-child (first-child (control-view buttons ok studio)))) 'font-weight))
(test-equal "density can leave the base type alone" 14
  (caddr (widget-metrics (theme night-theme (density-scale .8) (type-scale 1)) '())))
(test-equal "custom spacing" 13 (spacing 3 (theme night-theme (spacing-function (lambda (n) (+ 1 (* 4 n)))))))
(test-equal "custom height" 40 (car (widget-metrics (theme night-theme (height-function (lambda (h) (+ h 4)))) '())))
(test-equal "computed heights round up to the grid" 40
  (car (widget-metrics (theme night-theme (baseline-grid 8)) '())))
(test-equal "explicit height stays literal" 37 (property (control-view buttons ok studio (height 37)) 'height))
(test-error (spacing 'unknown))
(test-error (spacing-x -1))
(test-error (spacing-function 4))
(test-error (height-function #f))
(test-error (spacing 1 (theme studio (spacing-function (lambda (n) -1)))))
(test-equal "default unit" 8 (spacing 2))
(test-equal "fractional unit" 3 (spacing 1/2 roomy))
(test-equal "nested theme keeps spacing" 12
  (with-theme (theme roomy (corner-radius 2)) (spacing 2)))
(test-equal "custom scale affects spacing" 6
  (with-theme (theme night-theme (density-scale 0.75)) (spacing 2)))
(test-equal "zero space" 0 (spacing 0))
(test-error (spacing -1))
(test-error (spacing-unit 0))
(test-error (base-font-size -2))
(test-error (density-scale +inf.0))
(test-error (density-scale +nan.0))
(test-equal "roomy toolbar gap" 9
  (with-theme roomy (property (toolbar (@ (key 'tools))) 'gap)))
(test-equal "literal gap overrides shared spacing" 7
  (with-theme roomy (property (toolbar (@ (key 'tools) (style (gap 7)))) 'gap)))
(test-equal "custom base type and inset" '(52 (0 21 0 21) 18)
  (button-metrics (control-view buttons ok roomy)))
(test-equal "touch target" 50
  (property (control-view buttons ok night-theme (widget-size 'touch)) 'height))
(test-equal "comfortable is the large preset"
  (button-metrics (control-view buttons ok roomy (widget-size 'large)))
  (button-metrics (control-view buttons ok roomy (widget-size 'comfortable))))
(test-equal "size selects the matching theme layer as well as the scale" 30
  (property (control-view buttons ok
    (theme night-theme (theme-token 'density 'compact)
           (widget-size-defaults 'button 'compact (height 30)))) 'height))
(test-equal "a normal scope resets inherited density" 8
  (with-theme (theme night-theme (density-scale 1.5))
    (parameterize ((widget-density 'normal)) (spacing 2))))
(test-equal "custom scale on a composite" 12
  (property (toolbar (@ (key 'tools) (size 2))) 'gap))
(test-equal "explicit size in a named theme keeps theme type" 18
  (caddr (widget-metrics roomy (list (widget-size 'studio)))))
(test-error (parameterize ((widget-density 'invalid)) (spacing 1)))
(test-error (theme-token 'density 0))
(test-error (widget-size -1))
(test-assert "a tight theme still has room for the checkbox"
  (>= (car (widget-metrics (theme night-theme (density-scale 0.25)) '())) 26))
(test-equal "default label has breathing room inside the face"
  '(36 (0 14 0 14) 14) (button-metrics (control-view buttons ok night-theme)))
(test-equal "compact theme" '(28 (0 10 0 10) 13)
  (button-metrics (control-view buttons ok (theme night-theme (theme-token 'density 'compact)))))
(test-equal "instance size beats theme density" '(44 (0 18 0 18) 16)
  (button-metrics (control-view buttons ok (theme night-theme (theme-token 'density 'compact))
                   (widget-size 'large))))
(test-equal "part and root styles win" '(40 (0 6 0 6) 17)
  (button-metrics (control-view buttons ok night-theme (height 40)
                   (part 'face (padding 0 6)) (part 'label (font-size 17)))))
(test-equal "buttons default to Medium" 500 (property (first-child styled) 'font-weight))
(test-equal "blue" (property (first-child styled) 'background))
(test-equal "red" (property (first-child (first-child (first-child styled))) 'color))
(test-equal 0 (property styled 'radius))
(test-equal 'icon
  (property (first-child (first-child
    (control-view buttons ok palette
      (part-view 'content (lambda (group item) (box (@ (key 'icon)))))))) 'key))
(i:control-pointer! g tree 'down 20 10)
(i:reconcile-controls! g '())
(test-equal '(cancel #f #f) (car events))
(test-equal "scope overrides variant" "coral"
  (property (box (@ (style (widget-resolved-style
      (theme palette (widget-scope 'button (color "coral")))
      'button 'label '() (variant 'danger))))) 'color))
(test-equal 30 (property (box (@ (style (widget-resolved-style
  (theme palette (widget-size-defaults 'button 'compact (height 30)))
  'button 'root '() (widget-size 'compact))))) 'height))
(test-equal "token inheritance" "cyan"
  (theme-color (theme palette (theme-token 'accent "cyan")) 'accent))
(test-equal 0 (parameterize ((widget-theme palette))
  (property (property-inspector (@ (key 'demo))) 'radius)))
(test-equal "scope only applies while constructing descendants" 12
  (with-widget-style 'property-inspector ((radius 12))
    (property (property-inspector (@ (key 'panel))) 'radius)))
(define initial (layout styled 140 44))
(i:control-pointer! buttons initial 'move 50 20)
(define arranged 0)
(define hovered
  (relayout (control-view buttons ok palette (variant 'danger)) 140 44 #f initial
    (lambda (obj) (set! arranged (+ 1 arranged)))))
(test-equal "hover reaches the face" "green"
  (property (placement-object (car (placement-children hovered))) 'background))
(test-equal "paint-only hover keeps geometry" 0 arranged)
(define items (i:scroll-list-behavior 'items "" (i:bind-value choice) '("A" "B") 2))
(define list-group (i:make-controls (list items) (lambda () #f)))
(define (list-frame . rules)
  (cadr (flow-children (apply control-view list-group items palette rules))))
(test-equal "scroll list frame" 0 (property (list-frame) 'radius))
(test-equal "frame override" 3 (property (list-frame (part 'frame (radius 3))) 'radius))
(define channels '(1 2 3))
(define (swatch picker) (first-child (first-child picker)))
(test-equal "color preview" 0 (property (swatch
  (with-theme palette (color-picker (@ (key 'rgb) (value (bind-value channels)))))) 'radius))
(test-equal "prompt cap" 0 (property (first-child (binding-prompt '(key space) "Jump" palette)) 'radius))
(test-equal "switch track" 0 (property (box (@ (style (widget-resolved-style palette 'toggle 'track '())))) 'radius))
(test-equal "thumb stays circular" 8
  (property (box (@ (style (radius 8) (widget-resolved-style palette 'toggle 'thumb '())))) 'radius))
(define (option-colors)
  (map (lambda (option) (property option 'background))
    (flow-children (first-child (control-view group tabs palette
      (part 'option (background "idle") (when-state 'selected (background "selected"))
        (when-state 'hover (background "over")) (when-state 'pressed (background "down"))
        (when-state 'disabled (background "off"))))))))
(define strip (layout (control-view group tabs palette) 240 48))
(i:control-pointer! group strip 'move 180 18)
(test-equal "hover only one option" '("selected" "over") (option-colors))
(i:control-pointer! group strip 'down 180 18)
(test-equal "press only one option" '("selected" "down") (option-colors))
(i:control-pointer! group strip 'up 180 18)
(i:set-control-enabled! group 'tabs #f)
(test-equal "disable all options" '("off" "off") (option-colors))
(test-equal "local compound part" 3
  (property (swatch (with-theme palette (color-picker
    (@ (key 'rgb) (value (bind-value channels)) (style (part 'swatch (radius 3))))))) 'radius))
(define colorful
  (theme palette
    (widget-defaults 'color-picker (part 'swatch (radius 2)))
    (widget-variant 'color-picker 'prominent (part 'swatch (radius 6)))))
(test-equal "compound variant overrides defaults" 6
  (property (swatch (with-theme colorful (color-picker
    (@ (key 'rgb) (value (bind-value channels)) (variant 'prominent))))) 'radius))
(test-equal "compound scope stays outside local overrides" 8
  (with-theme colorful
    (with-widget-style 'color-picker ((part 'swatch (radius 7)))
      (property (swatch (color-picker (@ (key 'rgb) (value (bind-value channels))
                                        (style (part 'swatch (radius 8)))))) 'radius))))
(define expanded #t)
(test-equal "open section receives state" 4
  (property (section (@ (key 'section) (label "Section") (value (bind-value expanded))
                        (style (when-state 'open (radius 4))))) 'radius))
(test-equal "focus reaches the list frame" 5
  (property (list-frame (part 'frame (when-state 'focused (radius 5)))) 'radius))
;; Include the visible inner surfaces, even when they have no placement key.
;; Set the otherwise circular thumbs to zero for this traversal.
(define flag #t)
(define draft "test")
(define amount 2)
(define (square? node)
  (and (zero? (property node 'radius 0))
       (let loop ((children (flow-children node)))
         (or (null? children)
             (and (square? (car children)) (loop (cdr children)))))))
(for-each
  (lambda (item)
    (let ((scope (i:make-controls (list item) (lambda () #f))))
      (test-assert (symbol->string (i:control-id item))
        (square? (control-view scope item palette (part 'thumb (radius 0)))))))
  (list tabs items ok
    (i:toggle-behavior 'toggle "Flag" (i:bind-value flag))
    (i:checkbox-behavior 'checkbox "Flag" (i:bind-value flag))
    (i:slider-behavior 'slider "Amount" (i:bind-value amount) 0 5 1)
    (i:progress-bar-behavior 'progress "Amount" (lambda () .5))
    (i:dropdown-behavior 'dropdown "Choice" (i:bind-value choice) '("A" "B"))
    (i:text-field-behavior 'text-field "Text" (i:bind-value draft))
    (i:text-area-behavior 'text-area "Text" (i:bind-value draft) 2)
    (i:number-field-behavior 'number "Amount" (i:bind-value amount))))
(define hit-button (layout (box (@ (key 'ok))) 100 40))
(i:control-pointer! buttons hit-button 'down 5 5)
(test-assert "pointer keeps logical focus" (i:control-state? buttons ok 'focused))
(test-assert "pointer hides ring" (not (i:control-state? buttons ok 'focus-visible)))
(test-assert "press is not selection"
  (not (equal? (theme-color night-theme 'accent)
               (property (first-child (control-view buttons ok night-theme)) 'background))))
(i:control-pointer! buttons hit-button 'up 5 5)
(i:control-command! buttons 'next)
(test-assert "keyboard restores ring" (i:control-state? buttons ok 'focus-visible))
(test-end "widget themes")
(exit (zero? (test-runner-fail-count results)))
