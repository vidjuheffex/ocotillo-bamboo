;; Pack three items for each crossing. The locker document is shared by
;; tiles, a field list, a wheel and the contents of the player's pack.

;; Run with make ridgepack. Press V to switch layouts and F1 to see the
;; rectangles used for drawing and hit testing.
;;
;; Reading guide
;;   Start at screen for the whole window, then follow shelf into tile-view.
;;   Look for packed-items to see one XPath used for both matching and selection.
;;   To trace a click, follow input! -> activate! -> the next screen build.
;;   The dynamic-wind at the end opens the app and selects interactive or scripted play.
(import (scheme base) (scheme cxr) (scheme process-context) (scheme write)
        (only (srfi 1) iota filter fold every find) (reactive) (ocotillo python)
        (sxml sxpath) (sxml sxml-tools)
        (only panda3d.core Texture SamplerState PNMImage Filename loadPrcFileData)
        (bamboo application) (bamboo scene) (bamboo input) (bamboo actions) (bamboo action-input)
        (bamboo layout) (prefix (bamboo icons) glyph:) (bamboo stylesheet) (bamboo ui))
(include "ridge-art.scm")

;; Window setup
;; --check runs the scripted game offscreen. --smoke runs it in a real window.
(define checking? (member "--check" (command-line)))
(define smoke? (member "--smoke" (command-line)))
(when checking? (loadPrcFileData "" "load-display p3tinydisplay\naudio-library-name null"))
(define app (make-application (size 1120 740) (title "Ridgepack   /   Bamboo Layout")
              (output-mode (if checking? 'offscreen 'onscreen))))

;; Game data
;; This quoted document is the source for every view. Each item has an
;; attribute list marked with @, followed by its display name. The id stays
;; the same across layouts. The index selects both a hotkey and a sprite.
;; Stats and route targets always use the order warmth, water, food.
(define gear
  '((item (@ (id "flask") (index "1") (warmth "1") (water "3") (food "0")) "Thermos")
    (item (@ (id "bag")   (index "2") (warmth "4") (water "0") (food "0")) "Bedroll")
    (item (@ (id "nuts")  (index "3") (warmth "0") (water "0") (food "3")) "Trail mix")
    (item (@ (id "pot")   (index "4") (warmth "2") (water "1") (food "1")) "Kettle")
    (item (@ (id "tin")   (index "5") (warmth "1") (water "1") (food "2")) "Bean stew")
    (item (@ (id "fruit") (index "6") (warmth "0") (water "2") (food "1")) "Bilberries")))
(define routes '(("Frostline Pass" 5 3 3) ("Moss Lake" 2 6 3) ("Ember Ridge" 4 1 5)))
(define (item-id n) (string->symbol (sxml:attr n 'id)))
(define (stats n)
  (map (lambda (name) (sxml:num-attr n name)) '(warmth water food)))
(define sprites #f)
(define sky #f)
(define modes '(tiles ledger wheel))

;; Game state
;; packed holds item IDs in the order the player chose them. Keeping the
;; IDs here lets us switch presentations without changing the pack.
(define-reactive route 0)
(define-reactive packed '())
(define-reactive view-mode 'tiles)
(define-reactive focus #f)
(define-reactive note #f)
(define-reactive won? #f)
(define (objective) (list-ref routes route))
(define (selected? n) (memq (item-id n) packed))

;; Only a pack change rebuilds the document. WAK adds @packed to copies
;; of selected items and keeps the original catalog available for resets.
;; Both the locker and the slots read the same prepared SXML tree.
(define-computed locker
  (prepare-document
    (cons 'gear
      (map (lambda (n) (if (selected? n) (sxml:add-attr n '(packed "yes")) n)) gear))))
(define items (sxpath '(item)))
(define packed-items (sxpath "item[@packed='yes']"))

;; Add the three columns separately. For example, the thermos and bedroll
;; give (5 3 0). A crossing needs exactly three items and every target met.
(define (total)
  (fold (lambda (n acc) (map + acc (stats n))) '(0 0 0) (filter selected? gear)))
(define (ready?) (and (= (length packed) 3) (every >= (total) (cdr (objective)))))
(define (restart!)
  (set! packed '()) (set! note #f))

;; All controls arrive here as symbols. For example, pressing 1 and clicking
;; the thermos both send 'flask. Batch the changes so watchers see the final
;; state even when a single action changes the route and empties the pack.
(define (activate! id)
  (batch
    (set! note #f)
    (cond
      ((memq id modes) (set! view-mode id))
      ((eq? id 'reset) (restart!))
      ((eq? id 'go)
       (cond (won? (set! won? #f) (set! route 0) (restart!))
             ((not (ready?)) (set! note "Match all three targets to depart."))
             ((= route 2) (set! won? #t))
             (else (set! route (+ route 1)) (restart!))))
      ((and (not won?) (memq id (map item-id gear)))
       (cond ((memq id packed) (set! packed (filter (lambda (v) (not (eq? v id))) packed)))
             ((= (length packed) 3) (set! note "Pack full. Remove an item first."))
             (else (set! packed (append packed (list id)))))))))

;; Shared appearance
;; The three shades connect each gear badge to the matching pack meter.
(define ink "#101c2b")
(define surface "#1b2c40")
(define raised "#273d53")
(define cream "#fff2d7")
(define quiet "#adc0d1")
(define mint "#89e3bd")
(define peach "#ffb675")
(define shades (list peach "#85c9f3" "#d2b1fc"))
(define (number x) (number->string x))
(define (label s size tint) (text s (@ (style (font-size size) (color tint)))))
(define-style middle (align 'center) (justify 'center))
(define (icon n size animated?)
  (box (@ (key (and animated? (item-id n))) (style (width size)
      (height size) (texture (list-ref sprites (- (sxml:num-attr n 'index) 1))) (and animated? (transition-layout .28))))))

;; Animate only the square artwork. The card and its icon share an action,
;; with the card appearing first and the icon second in all three modes.
;; This lets the text take its final shape immediately without stretching.
(define (locker-icon n size)
  (icon n size #t))

(define (badges n)
  (row (@ (style (gap 12) middle))
    (map (lambda (v tint)
           (row (@ (style (gap 5) (align 'center)))
             (box (@ (style (width 7) (height 7) (background tint))))
             (label (number v) 14 (if (> v 0) cream quiet)))) (stats n) shades)))

;; The outer stack owns the hit target. Two units of padding leave its
;; background visible as a border around whatever the current mode supplies.
(define (item-shell n . body)
  (let ((selected (sxml:attr n 'packed)) (hover (eq? focus (item-id n))))
    (stack (@ (key (item-id n)) (style (padding 2)
      (background (cond (hover peach) (selected mint) (else raised)))))
      (stack (@ (style (background (cond (selected "#214449") (hover raised) (else surface))))) body))))

;; The two columns overlap in the shell. The first centers the gear, while
;; the second puts the number and selection marker in opposite corners.
(define (tile n marker)
  (item-shell n
    (column (@ (style middle (gap 6)))
      (locker-icon n 80) (label (sxml:text n) 18 cream) (badges n))
    (column (@ (style (padding 10)))
      (row (label (string-append "0" (sxml:attr n 'index)) 12 quiet)
           (space) marker))))

;; Presenting the locker
;; present starts at gear. apply-templates visits the selected nodes with
;; the current stylesheet. STX takes the first match, so the XPath rule for
;; packed gear must precede the catch-all item rule.
(define tile-view
  (stylesheet
    (template 'gear (n)
      (grid (@ (style (tracks 'fill 'fill 'fill) (gap 12))) (apply-templates (items n))))
    (template packed-items (n) (tile n (label "IN" 14 mint)))
    (template 'item (n) (tile n (glyph:icon (@ (name 'plus) (size 14) (style (color quiet))))))))

;; The same items can take equal shares of the list's available height.
(define ledger-view
  (stylesheet
    (template 'gear (n) (column (@ (style (gap 6))) (apply-templates (items n))))
    (template 'item (n)
      (stack (@ (style (height 'fill)))
        (item-shell n
          (row (@ (style (padding 0 18) (align 'center) (gap 18)))
            (label (sxml:attr n 'index) 15 quiet)
            (locker-icon n 44) (label (sxml:text n) 17 cream)
            (space) (badges n)
            (if (sxml:attr n 'packed) (label "IN" 16 mint)
                (glyph:icon (@ (name 'plus) (size 16) (style (color mint)))))))))))

;; Layer the ring of items over a centered counter.
(define wheel-view
  (stylesheet
    (template 'gear (n)
      (stack
        (column (@ (style middle (gap 4)))
          (label (string-append (number (length packed)) " / 3") 26 mint)
          (label "PACKED" 12 quiet))
        (radial (apply-templates (items n)))))
    (template 'item (n)
      (stack (@ (style (width 128) (height 112)))
        (item-shell n (column (@ (style middle (gap 3)))
          (locker-icon n 48) (label (sxml:text n) 13 cream) (badges n)))))))

;; Reusing the locker key makes clicks in either place toggle the same item.
(define slot-view
  (stylesheet
    (template 'item (n)
      (row (@ (key (item-id n)) (style middle (width 'fill) (height 64)
        (background (if (eq? focus (item-id n)) raised ink)))) (icon n 48 #f)))))

;; Building the screen
;; These helpers return descriptions of boxes and text. Bamboo measures and
;; draws the assembled tree after screen returns.
(define (button id title active?)
  (row (@ (key id) (style (padding 0 13) (height 34) middle
    (background (cond ((eq? focus id) peach) (active? cream) (else raised)))))
    (label title 14 (if (or (eq? focus id) active?) ink quiet))))

;; The heading takes its preferred height. The remaining space belongs
;; to the chosen presentation of the entire locker document.
(define (shelf)
  (column (@ (style (width 'fill) (gap 16)))
    (row (@ (style (align 'center) (gap 5)))
      (label "Gear locker" 23 cream) (space)
      (map (lambda (v s) (button v s (eq? view-mode v))) modes '("Grid" "List" "Wheel")))
    (stack (@ (style (height 'fill)))
      (present locker (case view-mode
                        ((tiles) tile-view)
                        ((ledger) ledger-view)
                        ((wheel) wheel-view))))))

;; Show the actual total in the label, but stop the fill at the track edge.
(define (meter title value target tint)
  (column (@ (style (gap 6)))
    (row (@ (style (align 'center)))
      (box (@ (style (width 9) (height 9) (background tint)))) (box (@ (style (width 8))))
      (label title 15 cream) (space)
      (label (string-append (number value) " / " (number target)) 15
             (if (>= value target) mint quiet)))
    (stack (@ (style (height 6) (background ink)))
      (box (@ (style (background tint) (width (percent (min 100 (* 100 (/ value target)))))))))))

;; XPath returns document order. Restore the player's selection order before
;; handing the nodes to slot-view, then fill the remaining spaces with plus icons.
(define pack-view
  (stylesheet
    (template 'gear (n)
      (define selected (packed-items n))
      (define (lookup id) (find (lambda (item) (eq? (item-id item) id)) selected))
      (row (@ (style (gap 8) (height 64)))
        (apply-templates (map lookup packed) slot-view)
        (map (lambda (i) (row (@ (style (width 'fill) middle (background ink))) (glyph:icon (@ (name 'plus) (size 23) (style (color quiet))))))
             (iota (- 3 (length packed))))))))
(define (pack-panel narrow?)
  (column (@ (style (width (if narrow? 'fill 330)) (background surface) (padding 24) (gap 15)))
    (row (@ (style (align 'center)))
      (label "Trail pack" 22 cream) (space) (button 'reset "Clear" #f))
    (present locker pack-view)
    (map meter '("Warmth" "Water" "Food") (total) (cdr (objective)) shades)
    (space)
    (label (cond (won? "All three crossings complete!")
                 (note note)
                 ((ready?) "All targets met. Ready to go!")
                 (else "Pack 3 items to meet every target.")) 14
           (cond (note peach) ((ready?) mint) (else quiet)))
    (row (@ (key 'go) (style (height 48) middle
      (background (cond ((eq? focus 'go) cream) ((ready?) mint) (else raised)))))
      (label (cond (won? "Play again") ((= route 2) "Finish trek") (else "Next crossing"))
             17 (if (or (ready?) (eq? focus 'go)) ink quiet)))))

;; The root layout receives logical dimensions from the mounted view. Only stack
;; the two panels vertically when there is room for both. In the wide layout
;; the pack takes 330 units and the locker gets the remaining width.
(define (screen w h)
  (let ((narrow? (and (< w 940) (>= h 1160))))
    (column (@ (style (background ink) (padding 24 32) (gap 20)))
      (stack (@ (style (height 152)))
        (box (@ (style (texture sky))))
        (column (@ (style (padding 0 28) (justify 'center) (gap 7)))
          (label "R I D G E P A C K" 14 peach)
          (label (if won? "Trail complete" (car (objective))) (if narrow? 30 39) cream)
          (label (string-append "CROSSING   0" (number (+ route 1)) "   /   03") 13 quiet)))
      (if narrow?
          (column (@ (style (height 'fill) (gap 16)))
            (stack (@ (style (height 'fill))) (shelf))
            (stack (@ (style (height 398))) (pack-panel #t)))
          (row (@ (style (height 'fill) (gap 24))) (shelf) (pack-panel #f)))
      (row (@ (style (align 'center)))
        (label "1-6   Gear     Arrows   Focus     Space   Select     V   View     R   Clear     Enter   Depart" 14 quiet)
        (space)
        (label "F1   Layout     Esc   Exit" 14 quiet)))))

;; Connecting the tree to Panda
;; Build the artwork once after the window opens. The mounted view calls
;; screen on the first frame, on resize, and after invalidation. The final
;; two arguments set the minimum logical canvas size.
(define view #f)
(define (setup!)
  (set! sprites (gear-art))
  (set! sky (skyline))
  ;; mount-ui! tracks reactive reads inside screen and its WAK templates.
  ;; A focus change only changes colors. Press F1 to watch the counters.
  (set! view (mount-ui! app screen 900 720)))

;; Input and focus
;; The pointer reports window pixels. ui-hit converts them to logical units
;; and returns the frontmost key under the pointer, or #f outside a target.
(define (input!)
  (define keys (make-keyboard app))
  (define arrows
    (make-action-map '((up (key arrow_up)) (down (key arrow_down))
                       (left (key arrow_left)) (right (key arrow_right)))
                     '((locker up down left right))))
  (define out (application-output app))
  (define last-point #f)
  (define outlines? #f)
  (define (point)
    (and (not checking?)
         (let ((p (call-method out 'get-pointer 0)))
           (and (call-method p 'get-in-window)
                (list (call-method p 'get-x) (call-method p 'get-y))))))
  (define (over p) (and p (apply ui-hit view p)))
  (define (press name proc)
    (bind-key! keys name (lambda (down?) (when down? (proc)))))
  (for-each (lambda (n)
              (press (sxml:attr n 'index) (lambda () (activate! (item-id n))))) gear)
  (press "v" (lambda () (activate! (cadr (memq view-mode (append modes '(tiles)))))))
  (press "enter" (lambda () (activate! 'go)))
  (press "r" (lambda () (activate! 'reset)))
  (press "f1" (lambda () (set! outlines? (not outlines?)) (ui-outlines! view outlines?)))
  ;; Tab follows document order. Arrows follow the rectangles in the current
  ;; layout, so switching to the wheel changes which neighbor lies to the right.
  (press "tab" (lambda () (when (ui-layout view) (set! focus (next-key (ui-layout view) focus 1)))))
  (press "space" (lambda () (when focus (activate! focus))))
  ;; The other shortcuts fire once. An action map gives the arrows their
  ;; own repeat clock, so a hold behaves consistently across keyboards.
  (set-active-contexts! arrows '(locker))
  (attach-action-input! app arrows)
  (action-repeat! arrows '(left right up down))
  (for-each (lambda (d)
              (on-action! arrows d
                (lambda (phase value)
                  (when (and (memq phase '(press repeat)) (ui-layout view))
                    (set! focus (direction-key (ui-layout view) focus d))))))
            '(left right up down))
  (press "escape" (lambda () (request-stop! app)))
  (press "mouse1" (lambda () (let ((k (over (point)))) (when k (activate! k)))))
  ;; Only move focus when the pointer moves or crosses the window boundary.
  ;; Otherwise a stationary mouse would undo keyboard navigation every frame.
  (on-frame! app (lambda (dt)
                   (let ((p (point)))
                     (unless (equal? p last-point)
                       (set! last-point p)
                       (set! focus (over p))))) "Locker hover"))

;; Scripted playthrough
;; key! sends Panda press and release events. click! checks the center of a
;; computed box and dispatches its key directly. Scale that center to native
;; pixels for the Retina smoke test. Step after each action to refresh the tree.
(define (check!)
  (define flask-path #f)
  ;; Advance the transition clock directly so captures are independent of
  ;; machine speed. The intermediate frame should keep the original parent.
  (define (settle!)
    (advance! app .3)
    (unless (zero? (cdr (assq 'moving (ui-stats view)))) (error "unfinished transition")))
  (define (key! name)
    (let ((bus (attribute-ref (application-host app) 'messenger)))
      (call-method bus 'send (str name))
      (call-method bus 'send (str (string-append name "-up")))
      (step! app)))
  (define (click! id)
    (let* ((r (placement-rect (find-placement (ui-layout view) id)))
           (scale (application-display-scale app))
           (target (ui-hit view (* scale (+ (car r) (/ (caddr r) 2)))
                                (* scale (+ (cadr r) (/ (cadddr r) 2))))))
      (unless (eq? target id) (error "unreachable item" id target))
      (activate! target)
      (step! app)))
  (define (show name)
    (step! app) (step! app)
    (let ((picture (call-method (application-output app) 'get-screenshot)))
      (unless (call-method picture 'write (Filename (str (string-append "dist/" name ".png"))))
        (error "screenshot failed"))))
  (show "ridgepack")
  (set! flask-path (ui-node view 'flask 1))
  (when checking?
    (set! focus 'bag)
    (advance! app 0.)
    (let ((counts (ui-stats view)))
      (unless (and (zero? (cdr (assq 'measured counts)))
                   (zero? (cdr (assq 'arranged counts)))
                   (zero? (cdr (assq 'created counts)))
                   (positive? (cdr (assq 'updated counts))))
        (error "focus should only repaint" counts)))
    (set! focus #f))
  (key! "1")
  (unless (equal? packed '(flask)) (error "keyboard input failed"))
  ;; The document lists the bedroll before trail mix. Pick them in reverse
  ;; order and verify the actual slot targets, including after a removal.
  (key! "3")
  (key! "2")
  (unless (equal? (memq 'reset (layout-keys (ui-layout view))) '(reset flask nuts bag go))
    (error "slots lost selection order"))
  (key! "3")
  (unless (equal? (memq 'reset (layout-keys (ui-layout view))) '(reset flask bag go))
    (error "removed gear still occupies a slot"))
  (key! "r")
  (key! "v")
  (unless (and (null? packed) (eq? view-mode 'ledger)) (error "view or reset key failed"))
  (unless (= 6 (cdr (assq 'moving (ui-stats view)))) (error "expected six moving items"))
  (advance! app .14)
  (call-method (attribute-ref (application-host app) 'graphicsEngine) 'render-frame)
  (unless (call-method (call-method (application-output app) 'get-screenshot)
                       'write (Filename "dist/ridge-transition.png"))
    (error "transition capture failed"))
  (unless (eq? flask-path (ui-node view 'flask 1)) (error "lost flask identity"))
  (settle!)
  (click! 'tiles)
  (settle!)
  (for-each click! '(flask bag nuts ledger))
  (settle!)
  (show "ridge-list")
  (key! "f1")
  (show "ridge-layout")
  (key! "f1")
  (for-each click! '(go wheel))
  (settle!)
  (for-each click! '(flask tin fruit))
  (show "ridge-wheel")
  (for-each click! '(go tiles))
  (settle!)
  (for-each click! '(bag tin nuts go))
  (step! app)
  (unless won? (error "trek did not complete"))
  (activate! 'go)
  (unless (and (null? packed) (= route 0)) (error "restart failed")))

;; Entry point. Closing the application also disposes its scene, which
;; releases the view, reactive binding and input listeners.
(dynamic-wind
  (lambda () (open-application! app))
  (lambda () (setup!) (input!) (if (or checking? smoke?) (check!) (run! app)))
  (lambda () (close-application! app)))
