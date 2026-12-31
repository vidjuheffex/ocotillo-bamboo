(import (scheme base) (scheme process-context) (srfi 64)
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
  (box (apply widget-resolved-style palette 'button name states
              (variant 'danger) extra)))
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
(define tree (layout (row (box (width 10)) (box (key 'dial) (width 50))) 100 60))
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
(test-equal "buttons default to Medium" 500 (property (first-child styled) 'font-weight))
(test-equal "blue" (property (first-child styled) 'background))
(test-equal "red" (property (first-child (first-child (first-child styled))) 'color))
(test-equal 0 (property styled 'radius))
(test-equal 'icon
  (property (first-child (first-child
    (control-view buttons ok palette
      (part-view 'content (lambda (group item) (box (key 'icon))))))) 'key))
(i:control-pointer! g tree 'down 20 10)
(i:reconcile-controls! g '())
(test-equal '(cancel #f #f) (car events))
(test-equal "scope overrides variant" "coral"
  (property (box (widget-resolved-style
      (theme palette (widget-scope 'button (color "coral")))
      'button 'label '() (variant 'danger))) 'color))
(test-equal 30 (property (box (widget-resolved-style
  (theme palette (widget-size-defaults 'button 'compact (height 30)))
  'button 'root '() (widget-size 'compact))) 'height))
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
(test-equal "switch track" 0 (property (box (widget-resolved-style palette 'toggle 'track '())) 'radius))
(test-equal "thumb stays circular" 8
  (property (box (radius 8) (widget-resolved-style palette 'toggle 'thumb '())) 'radius))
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
(define hit-button (layout (box (key 'ok)) 100 40))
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
