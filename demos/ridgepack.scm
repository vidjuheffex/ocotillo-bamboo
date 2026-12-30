;; Pack three items for each crossing. The locker document is shared by
;; tiles, a field list, a wheel and the contents of the player's pack.

;; Run with make ridgepack. Press V to switch layouts and F1 to see the
;; rectangles used for drawing and hit testing.
;;
;; Reading guide
;;   Start at screen for the whole window, then follow shelf into field-guide.
;;   To trace a click, follow input! -> activate! -> the binding in setup!
;;   The dynamic-wind at the end opens the app and selects interactive or scripted play.
(import (scheme base) (scheme cxr) (scheme process-context) (scheme write)
        (only (srfi 1) iota filter fold every) (reactive) (ocotillo python)
        (only panda3d.core Texture SamplerState PNMImage Filename loadPrcFileData)
        (bamboo application) (bamboo scene) (bamboo input) (bamboo bindings)
        (bamboo layout) (bamboo stylesheet) (bamboo ui))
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
(define locker
  '(gear
     (item (@ (id flask) (index 1) (stats 1 3 0)) "Thermos")
     (item (@ (id bag) (index 2) (stats 4 0 0)) "Bedroll")
     (item (@ (id nuts) (index 3) (stats 0 0 3)) "Trail mix")
     (item (@ (id pot) (index 4) (stats 2 1 1)) "Kettle")
     (item (@ (id tin) (index 5) (stats 1 1 2)) "Bean stew")
     (item (@ (id fruit) (index 6) (stats 0 2 1)) "Bilberries")))
(define routes '(("Frostline Pass" 5 3 3) ("Moss Lake" 2 6 3) ("Ember Ridge" 4 1 5)))
(define gear (children locker))
(define (item-id n) (attr n 'id))

;; attr reads one value. For stats we need all three, so find the entry
;; inside the @ list and drop its leading symbol.
(define (stats n) (cdr (assq 'stats (cdadr n))))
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
(define (label s size tint) (text s (font-size size) (color tint)))
(define-style middle (align 'center) (justify 'center))
(define (icon n size)
  (box (width size) (height size) (texture (list-ref sprites (- (attr n 'index) 1)))))
(define (badges n)
  (row (gap 12) middle
    (map (lambda (v tint)
           (row (gap 5) (align 'center)
             (box (width 7) (height 7) (background tint))
             (label (number v) 14 (if (> v 0) cream quiet)))) (stats n) shades)))

;; The outer stack owns the hit target. Two units of padding leave its
;; background visible as a border around whatever the current mode supplies.
(define (item-shell n . body)
  (let ((selected (selected? n)) (hover (eq? focus (item-id n))))
    (stack (key (item-id n)) (padding 2)
      (background (cond (hover peach) (selected mint) (else raised)))
      (stack (background (cond (selected "#214449") (hover raised) (else surface))) body))))

;; The two columns overlap in the shell. The first centers the gear, while
;; the second puts the number and selection marker in opposite corners.
(define (tile n)
  (item-shell n
    (column middle (gap 6)
      (icon n 80) (label (content n) 18 cream) (badges n))
    (column (padding 10)
      (row (label (string-append "0" (number (attr n 'index))) 12 quiet)
           (space) (label (if (selected? n) "IN" "+") 14 (if (selected? n) mint quiet))))))

;; Presenting the locker
;; present starts at the gear element. process-children visits its items in
;; the same mode. 'tiles uses the default rules below. Try changing the
;; three fill tracks to two and inspect the result with F1.
(define-stylesheet field-guide
  (element (gear n) (grid (tracks 'fill 'fill 'fill) (gap 12) (process-children n)))
  (element (item n) (tile n))
  ;; Each item takes an equal share of the list's available height.
  (mode ledger
    (element (gear n) (column (gap 6) (process-children n)))
    (element (item n)
      (stack (height 'fill)
        (item-shell n
          (row (padding 0 18) (align 'center) (gap 18)
            (label (number (attr n 'index)) 15 quiet)
            (icon n 44) (label (content n) 17 cream)
            (space) (badges n)
            (label (if (selected? n) "IN" "+") 16 mint))))))
  ;; Layer the ring of items over a centered counter.
  (mode wheel
    (element (gear n)
      (stack
        (column middle (gap 4)
          (label (string-append (number (length packed)) " / 3") 26 mint)
          (label "PACKED" 12 quiet))
        (radial (process-children n))))
    (element (item n)
      (stack (width 128) (height 112)
        (item-shell n (column middle (gap 3)
          (icon n 48) (label (content n) 13 cream) (badges n))))))
  ;; The pack presents individual items, so it only needs an item rule.
  ;; Reusing the locker key makes a click in either place toggle the same item.
  (mode slot
    (element (item n)
      (row middle (key (item-id n)) (width 'fill) (height 64)
        (background (if (eq? focus (item-id n)) raised ink)) (icon n 48)))))

;; Building the screen
;; These helpers return descriptions of boxes and text. Bamboo measures and
;; draws the assembled tree after screen returns.
(define (button id title active?)
  (row (key id) (padding 0 13) (height 34) middle
    (background (cond ((eq? focus id) peach) (active? cream) (else raised)))
    (label title 14 (if (or (eq? focus id) active?) ink quiet))))

;; The heading takes its preferred height. The remaining space belongs
;; to the chosen presentation of the entire locker document.
(define (shelf)
  (column (width 'fill) (gap 16)
    (row (align 'center) (gap 5)
      (label "Gear locker" 23 cream) (space)
      (map (lambda (v s) (button v s (eq? view-mode v))) modes '("Grid" "List" "Wheel")))
    (stack (height 'fill) (present locker field-guide view-mode))))

;; Show the actual total in the label, but stop the fill at the track edge.
(define (meter title value target tint)
  (column (gap 6)
    (row (align 'center)
      (box (width 9) (height 9) (background tint)) (box (width 8))
      (label title 15 cream) (space)
      (label (string-append (number value) " / " (number target)) 15
             (if (>= value target) mint quiet)))
    (stack (height 6) (background ink)
      (box (background tint) (width (percent (min 100 (* 100 (/ value target)))))))))

;; Present packed items in selection order, then add enough empty slots
;; to keep the row at three equal widths.
(define (slots)
  (row (gap 8) (height 64)
    (map (lambda (id)
           (present (car (filter (lambda (n) (eq? id (item-id n))) gear)) field-guide 'slot))
         packed)
    (map (lambda (i) (row (width 'fill) middle (background ink) (label "+" 23 quiet)))
         (iota (- 3 (length packed))))))
(define (pack-panel narrow?)
  (column (width (if narrow? 'fill 330)) (background surface) (padding 24) (gap 15)
    (row (align 'center)
      (label "Trail pack" 22 cream) (space) (button 'reset "Clear" #f))
    (slots)
    (map meter '("Warmth" "Water" "Food") (total) (cdr (objective)) shades)
    (space)
    (label (cond (won? "All three crossings complete!")
                 (note note)
                 ((ready?) "All targets met. Ready to go!")
                 (else "Pack 3 items to meet every target.")) 14
           (cond (note peach) ((ready?) mint) (else quiet)))
    (row (key 'go) (height 48) middle
      (background (cond ((eq? focus 'go) cream) ((ready?) mint) (else raised)))
      (label (cond (won? "Play again") ((= route 2) "Finish trek") (else "Next crossing"))
             17 (if (or (ready?) (eq? focus 'go)) ink quiet)))))

;; The root layout receives logical dimensions from the mounted view. Only stack
;; the two panels vertically when there is room for both. In the wide layout
;; the pack takes 330 units and the locker gets the remaining width.
(define (screen w h)
  (let ((narrow? (and (< w 940) (>= h 1160))))
    (column (background ink) (padding 24 32) (gap 20)
      (stack (height 152)
        (box (texture sky))
        (column (padding 0 28) (justify 'center) (gap 7)
          (label "R I D G E P A C K" 14 peach)
          (label (if won? "Trail complete" (car (objective))) (if narrow? 30 39) cream)
          (label (string-append "CROSSING   0" (number (+ route 1)) "   /   03") 13 quiet)))
      (if narrow?
          (column (height 'fill) (gap 16)
            (stack (height 'fill) (shelf))
            (stack (height 398) (pack-panel #t)))
          (row (height 'fill) (gap 24) (shelf) (pack-panel #f)))
      (row (align 'center)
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
  (set! view (mount-ui! app screen 900 720))
  ;; Reading these six values in one binding makes them the redraw triggers.
  ;; Multiple invalidations before the next frame produce one rebuild.
  (bind! (application-scene app) (list route packed focus view-mode note won?)
         (lambda (value) (invalidate-ui! view))))

;; Input and focus
;; The pointer reports window pixels. ui-hit converts them to logical units
;; and returns the frontmost key under the pointer, or #f outside a target.
(define (input!)
  (define keys (make-keyboard app))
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
              (press (number (attr n 'index)) (lambda () (activate! (item-id n))))) gear)
  (press "v" (lambda () (activate! (cadr (memq view-mode (append modes '(tiles)))))))
  (press "enter" (lambda () (activate! 'go)))
  (press "r" (lambda () (activate! 'reset)))
  (press "f1" (lambda () (set! outlines? (not outlines?)) (ui-outlines! view outlines?)))
  ;; Tab follows document order. Arrows follow the rectangles in the current
  ;; layout, so switching to the wheel changes which neighbor lies to the right.
  (press "tab" (lambda () (when (ui-layout view) (set! focus (next-key (ui-layout view) focus 1)))))
  (press "space" (lambda () (when focus (activate! focus))))
  (for-each (lambda (d)
              (press (string-append "arrow_" (symbol->string d))
                (lambda () (when (ui-layout view)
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
;; computed box and dispatches its key directly. At the test window size one
;; logical unit equals one pixel. Step after each action to refresh the tree.
(define (check!)
  (define (key! name)
    (let ((bus (attribute-ref (application-host app) 'messenger)))
      (call-method bus 'send (str name))
      (call-method bus 'send (str (string-append name "-up")))
      (step! app)))
  (define (click! id)
    (let* ((r (placement-rect (find-placement (ui-layout view) id)))
           (target (ui-hit view (+ (car r) (/ (caddr r) 2)) (+ (cadr r) (/ (cadddr r) 2)))))
      (unless (eq? target id) (error "unreachable item" id target))
      (activate! target)
      (step! app)))
  (define (show name)
    (step! app) (step! app)
    (let ((picture (call-method (application-output app) 'get-screenshot)))
      (unless (call-method picture 'write (Filename (str (string-append "dist/" name ".png"))))
        (error "screenshot failed"))))
  (show "ridgepack")
  (key! "1")
  (unless (equal? packed '(flask)) (error "keyboard input failed"))
  (key! "r")
  (key! "v")
  (unless (and (null? packed) (eq? view-mode 'ledger)) (error "view or reset key failed"))
  (click! 'tiles)
  (for-each click! '(flask bag nuts ledger))
  (show "ridge-list")
  (key! "f1")
  (show "ridge-layout")
  (key! "f1")
  (for-each click! '(go wheel flask tin fruit))
  (show "ridge-wheel")
  (for-each click! '(go tiles bag tin nuts go))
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
