;; Run make embertrail. Help Pip cross the pass by meeting all three targets.
;;
;; Three ways to read this demo
;;   Draw a card   Follow screen -> pack -> inventory -> card.
;;   Equip a bow   Follow buttons -> choose! -> change! -> equip.
;;   Trace a drag  Follow read-pointer -> held -> on-control-drop!.
;;
;; Try hovering over the Willow bow with the starting gear. The preview
;; shows what Pip gains and loses by replacing Dawnsteel. Click the bow
;; and watch those changes become the new totals on the left.
;;
;; The entry point is the dynamic-wind at the bottom. ember-gear.scm has
;; the catalog and rules. ember-art.scm draws Pip, the camp and the gear
;; using the pixel and texture helpers from ridge-art.scm.
(import (scheme base) (scheme cxr) (scheme process-context)
        (only (srfi 1) iota find filter fold) (reactive) (ocotillo python)
        (sxml sxpath) (sxml sxml-tools)
        (only panda3d.core loadPrcFileData Texture SamplerState PNMImage Filename)
        (bamboo application) (bamboo scene) (bamboo layout) (bamboo ui) (bamboo stylesheet)
        (bamboo actions) (bamboo action-input) (bamboo controls) (bamboo control-input))
(include "ridge-art.scm")
(include "ember-art.scm")
(include "ember-gear.scm")

;; Both flags play the same scripted game. --check selects an offscreen
;; renderer before the window opens. --smoke uses a real desktop window.
(define checking? (member "--check" (command-line)))
(define smoke? (member "--smoke" (command-line)))
(when checking? (loadPrcFileData "" "load-display p3tinydisplay\naudio-library-name null"))
(define app (make-application (title "Embertrail   /   Wayfarer's kit") (size 1160 800)
                              (output-mode (if checking? 'offscreen 'onscreen))))
(define view #f)
(define portrait #f)
(define landscape #f)
(define icons #f)

;; Prepare the catalog once. WAK adds parent links for template matching.
;; The six items stay in the document even when Pip changes equipment.
;; Only gear, a list of equipped IDs, needs to change on a swap.
(define document (prepare-document catalog))
(define ids (map id (relics catalog)))
;; The parallel lists supply slot-view with a hit target and a caption.
;; For example, the icon may change while the first slot keeps 'weapon.
(define slots '(weapon mantle charm))
(define labels '("Weapon" "Mantle" "Charm"))
(define attributes '("Attack" "Defense" "Agility"))
(define (num n) (number->string n))
(define (signed n) (if (> n 0) (string-append "+" (num n)) (num n)))
(define (art k) (list-ref icons (sxml:num-attr (relic k) 'art)))

;; The whole screen watches these bindings automatically. Pointer capture
;; and focus belong to the control group and use its change callback.
(define-reactive gear starter)
(define-reactive daylight? #f)
(define-reactive won? #f)
(define-reactive message #f)
(define (refresh!) (when view (invalidate-ui! view)))

;; Publish one complete change. Watchers see the new gear together with
;; the cleared victory and hint state. Bamboo redraws on the next frame.
(define (change! k where)
  (batch
    (set! won? #f)
    (set! message #f)
    (set! gear (equip gear k where))))
;; Clicking a card toggles that item. Clicking a slot looks up the item
;; currently in it. Both routes call the same equipment rules, so clicking
;; either the sword or the occupied weapon slot can remove Dawnsteel.
(define (choose! k)
  (cond ((memq k ids) (change! k (slot k)))
        ((memq k slots) (let ((old (worn gear k))) (when old (change! old k))))
        ((eq? k 'theme) (set! daylight? (not daylight?)))
        ((eq? k 'reset) (batch (set! gear starter) (set! won? #f) (set! message #f)))
        ((eq? k 'go)
         (cond (won? (choose! 'reset))
               ((ready? gear) (set! won? #t))
               (else (set! message "Raise the highlighted stats to reach the pass."))))))
;; A button here supplies behavior and focus, while the layouts below
;; supply its appearance. The shared symbol connects the two. For example,
;; (key 'bow) on the outer card makes its icon and caption clickable too.
;; The order of this list is the order Tab visits the controls.
(define buttons
  (map (lambda (k) (button k (symbol->string k) (lambda () (choose! k))))
       (append ids slots '(go theme reset))))
(define group (make-controls buttons refresh!))

;; During a drag, the pressed control stays on the source item while
;; hover follows the pointer. Only inventory cards can start a gear drag.
(define (held)
  (let ((b (find (lambda (c) (control-state? group c 'pressed)) buttons)))
    (and b (memq (control-id b) ids) (control-id b))))
(define (active) (or (control-hover group) (control-focus group)))
;; Keep the preview on the held item as it crosses other cards. Otherwise
;; preview the hovered or focused item, resolving a slot to its contents.
(define (candidate)
  (let ((k (active)))
    (or (held) (and (memq k ids) k) (and (memq k slots) (worn gear k)))))

;; Releasing on a different control sends both keys here. Dropping an
;; already equipped item onto its own slot should leave it equipped, so
;; skip the toggle in that case. A release back on the card is a click.
(on-control-drop! group
  (lambda (source destination)
    (when (memq source ids)
      (cond ((not (eq? destination (slot source)))
             (set! message "Drop the item on its matching slot."))
            ((not (memq source gear)) (change! source destination))))))

;; Theme roles carry through nested panels, paragraphs and WAK templates.
;; Fixed swatches keep the illustrated icons legible in both themes.
(define (tone night day) (if daylight? day night))
(define (paper) (tone "#172535" "#fff9eb"))
(define (well) (tone "#101c2a" "#eae4d7"))
(define (line) (tone "#344456" "#c9bb9f"))
(define (ink) (tone "#fff1d9" "#292938"))
(define (muted) (tone "#a9b9c8" "#615b60"))
(define (gold) (tone "#ffc27b" "#954916"))
(define (mint) (tone "#85e3c1" "#006450"))
(define (loss) (tone "#ff9b86" "#a02f35"))
(define (waves) (list (gold) (tone "#94bdff" "#39568c") (mint)))
(define (label s size tint) (text s (font-size size) (color tint)))
;; Centering is constant, so it can be a shared style. Build panel and
;; edge on demand so their colors follow the current theme and focus.
(define-style center (align 'center) (justify 'center))
(define (panel) (style (background (paper)) (border 1 (line)) (radius 18)))
(define (edge k) (border 2 (if (eq? k (active)) (gold) (line))))
(define (icon k size) (box (width size) (aspect-ratio 1) (texture (art k))))
(define (chip k title)
  (row (key k) (edge k) (radius 10) (background (paper)) (height 38) (padding 0 17)
       center (text title (font-size 15))))
(define (header)
  (row (height 52) (align 'center) (gap 12)
    (icon 'sun 40)
    (text "Embertrail" (font-size 32))
    (space)
    (chip 'reset "Reset")
    (chip 'theme (if daylight? "Night theme" "Day theme"))))

;; Read a meter from left to right. The colored bar shows the current
;; value on a 12-point scale. A transparent spacer positions the thin
;; target mark on that same scale. The signed delta previews a click
;; without moving the bar until the player actually changes gear.
(define (meter title n target delta tint)
  (row (height 29) (gap 10) (align 'center)
    (text title (width 74) (font-size 15))
    (stack (width 'fill) (height 8) (radius 4) (background (well))
      (box (width (percent (* 100 (/ n 12)))) (radius 4) (background tint))
      (row (box (width (percent (* 100 (/ target 12))))) (box (width 2) (background (ink)))))
    (row (width 58) (gap 3) (align 'center)
      (label (num n) 17 (if (< n target) (loss) (ink)))
      (label (string-append "/ " (num target)) 14 (muted)))
    (text (if (zero? delta) "" (signed delta)) (font-size 15) (width 30)
          (color (if (< delta 0) (loss) (mint))))))

;; While dragging, highlight the one slot that accepts the source item.
;; The empty placeholder takes the same height as an equipped icon.
(define (slot-view k title)
  (let* ((old (worn gear k)) (drag (held))
         (match? (and drag (eq? k (slot drag)))))
    (column (key k) (width 'fill) (background (well)) (radius 12)
      (if match? (border 2 (mint)) (edge k)) center (gap 4)
      (if old (icon old 44) (row (height 44) center (label "+" 24 (muted))))
      (label title 13 (muted)))))

;; Left panel. A stack paints the portrait and name over the landscape.
;; The two flexible spaces split any spare height around the stat block,
;; keeping the crossing button against the bottom edge.
(define (profile)
  (column (panel) (padding 18) (gap 12)
    (stack (height 164) (clip #t)
      (box (texture landscape))
      (row (padding 0 12) (align 'end)
        (box (texture portrait) (width 144) (height 144))
        (column (justify 'center) (height 164) (gap 4) (color "#fff6d9")
          (label "L V   1 2" 13 "#ffce86")
          (text "Pip" (font-size 38))
          (text "Fox scout" (font-size 16)))))
    (row (align 'center) (text "Equipped" (font-size 20)) (space)
      (label (string-append (num (length gear)) " / 3") 14 (muted)))
    (row (height 90) (gap 8) (map slot-view slots labels))
    (space)
    (row (align 'center) (text "Frostline Pass" (font-size 20)) (space)
      (label (if (ready? gear) "READY" "TARGETS") 12 (if (ready? gear) (mint) (muted))))
    (column (gap 5)
      ;; map passes one entry from each list to meter. All five lists
      ;; follow the attack, defense, agility order in ember-gear.scm.
      (map meter attributes (totals gear) targets
           (if (candidate) (comparison gear (candidate)) '(0 0 0)) (waves)))
    (space)
    (row (key 'go) (height 48) (radius 12) center (edge 'go)
         (background (if (ready? gear) "#87e3be" (well)))
         (label (cond (won? "Play again") ((ready? gear) "Cross the pass") (else "Meet all three targets"))
                16 (if (ready? gear) "#152832" (muted))))))

;; Right panel. Each card gets half of the inventory grid after its gap.
;; Resize the window until a card is narrower than 250 logical units.
;; Only the inner contents change size. The keyed stack still covers
;; the entire cell, so the player's hit target stays the same shape.
(define (card n)
  (define k (id n))
  (define equipped? (memq k gear))
  (define (contents size)
    (row (padding 0 12) (gap 12) (align 'center)
      (stack (width size) (height size) (radius 12) (background "#22364b")
        (row center (icon k (- size 10))))
      (column (width 'fill) (gap 5)
        (label (sxml:attr n 'slot) 14 (muted))
        (text (sxml:text n) (font-size (if (> size 50) 19 15)))
        (label (if equipped? "Equipped" "In pack") 13 (if equipped? (mint) (muted))))))
  (stack (key k) (radius 13)
    (border 2 (cond ((eq? k (active)) (gold)) (equipped? (mint)) (else (line))))
    (background (if (eq? k (active)) (tone "#334153" "#ffe9c8") (well)))
    (transition-color .12)
    (responsive (w) ((< w 250) (contents 42)) (else (contents 68)))))

;; present in pack starts with the 'relics element. The first template
;; uses the relics SXPath selector to get its item children in source order.
;; apply-templates runs the second rule once per item and returns the
;; resulting cards to the grid. Try a third 'fill track to get two rows.
(define inventory
  (stylesheet
    (template 'relics (n)
      (grid (tracks 'fill 'fill) (gap 12) (apply-templates (relics n))))
    (template 'item (n) (card n))))

;; A docked tooltip stays readable with mouse, drag and keyboard input.
;; Mixed text and icons wrap together using Bamboo's paragraph layout.
(define (tooltip)
  (let ((k (candidate)))
    (column (height 114) (padding 15 18) (radius 12) (background (well)) (gap 8)
      (cond (won? (paragraph (font-size 20) (strong (color (mint)) "Pass crossed! ")
                            "Pip made it to the summit."))
            ((not k) (paragraph "Select gear to preview its effect on " (strong "Pip's stats.")))
            (else
              (list
                (paragraph (font-size 17)
                  (if (memq k gear) "Remove " "Equip ") (inline-image (art k) 20) " "
                  (strong (color (gold)) (sxml:text (relic k))) "   /   "
                  (span (color (muted)) (sxml:attr (relic k) 'slot)))
                (row (gap 18)
                  (map (lambda (s d)
                         (paragraph (font-size 15) s " "
                           (strong (color (cond ((negative? d) (loss)) ((positive? d) (mint))
                                                (else (muted)))) (signed d))))
                       attributes (comparison gear k))))))
      (label (cond (won? "Play again to start from camp.")
                   (message message)
                   ((held) "Release on the highlighted slot to equip.")
                   (else "Click to toggle, or drag to an equipment slot.")) 14 (muted)))))

;; Reserve room for the heading and the tooltip. The grid gets whatever
;; height remains, so hovering never pushes a card out from under the mouse.
(define (pack)
  (column (panel) (padding 20) (gap 16)
    (row (align 'center) (text "Inventory" (font-size 24)) (space)
         (label "06   /   ALL GEAR" 13 (muted)))
    (stack (height 'fill) (present document inventory))
    (tooltip)))

;; During a drag, draw a non-interactive copy at the pointer. Hit testing
;; still finds the equipment underneath. No redraws for idle pointer frames.
(define pointer #f)
(define (read-pointer)
  (let* ((p (call-method (application-output app) 'get-pointer 0))
         (xy (and (call-method p 'get-in-window)
                  (list (call-method p 'get-x) (call-method p 'get-y)))))
    (when (and (held) (not (equal? pointer xy))) (refresh!))
    (set! pointer xy)
    xy))

;; The mounted builder receives the logical canvas dimensions. Here the
;; grid handles sizing for us. The profile gets 322 to 396 units and the
;; inventory takes the rest. Text inherits the root color and font size
;; until a nearer style overrides them.
(define (screen w h)
  (let ((drag (held)))
    (stack (font-size 16) (color (ink)) (background (tone "#0b1421" "#ddd4c0"))
      (column (padding 24) (gap 18)
        (header)
        (grid (height 'fill) (gap 18) (tracks (minmax 322 396) (fill 17/10))
          (profile) (pack))
        (row (align 'center) (font-size 14) (color (muted))
          (text "Tab / arrows    Browse       Enter    Select       Esc    Exit")
          (space) (text "F1    Layout")))
      (and drag pointer
           ;; Panda reports window pixels. ui-point reverses the scale
           ;; applied by mount-ui!. Subtract half the icon width to center
           ;; it on the cursor. With no key it cannot intercept a drop.
           (let ((pt (apply ui-point view pointer)))
             (box (width 52) (height 52) (opacity .85) (texture (art drag))
                  (offset (- (car pt) 26) (- (cadr pt) 26))))))))

(define directions '(up down left right))
;; Leave the standard direction actions in the control context with empty
;; bindings. This frees the arrow keys for the four navigation actions
;; below. Tab still visits buttons in the order we registered them.
(define inputs
  (make-action-map
    (append (map (lambda (binding) (if (memq (car binding) directions)
                                      (list (car binding)) binding)) control-bindings)
            pointer-bindings
            '((inspect (key f1)) (north (key arrow_up)) (south (key arrow_down))
              (west (key arrow_left)) (east (key arrow_right))))
    (list control-context pointer-context '(navigation inspect north south west east))))
(define outlines? #f)

;; setup! runs once after opening Panda. Create textures here so every
;; rebuild can reuse them. The last two mount arguments set the smallest
;; logical canvas. Smaller windows scale the entire presentation down.
(define (setup!)
  (set! portrait (fox))
  (set! landscape (camp))
  (set! icons (relic-art))
  (set! view (mount-ui! app screen 860 756))
  (set-active-contexts! inputs '(ui pointer navigation))
  (attach-action-input! app inputs)
  ;; Ignore the physical mouse during an offscreen run. check! supplies
  ;; its own pointer events at the centers of the current hit targets.
  (attach-controls! app view group inputs (lambda () (request-stop! app))
                    (if checking? (lambda () #f) read-pointer))
  ;; Resolve each arrow against the latest layout, so navigation follows
  ;; the cards even if the grid changes. Each on-action! returns a cleanup
  ;; procedure which the scene calls when the application closes.
  (for-each
    (lambda (action direction)
      (on-dispose! (application-scene app)
        (on-action! inputs action (lambda (phase value)
          (when (and (eq? phase 'press) (ui-layout view))
            (focus-control! group
              (direction-key (ui-layout view) (control-focus group) direction)))))))
    '(north south west east) directions)
  ;; The standard Tab handler has already moved focus. Reapplying it
  ;; clears stale hover so the tooltip follows the keyboard immediately.
  (on-dispose! (application-scene app)
    (on-action! inputs 'next (lambda (phase value)
      (when (eq? phase 'press) (focus-control! group (control-focus group))))))
  (on-dispose! (application-scene app)
    (on-action! inputs 'inspect
      (lambda (phase value)
        (when (eq? phase 'press)
          (set! outlines? (not outlines?))
          (ui-outlines! view outlines?))))))

;; Use the live hit map, including the same pointer capture and drop handlers
;; as interactive play. Check a failed drop before solving the challenge.
(define (check!)
  (define (event kind k)
    ;; Read the rectangle again after each action. Its first two values
    ;; are the top-left corner. Add half the width and height to aim at
    ;; the center, then advance far enough to finish a color transition.
    (let ((r (placement-rect (find-placement (ui-layout view) k))))
      (control-pointer! group (ui-layout view) kind
        (+ (car r) (/ (caddr r) 2)) (+ (cadr r) (/ (cadddr r) 2)))
      (advance! app .15)))
  (define (click k) (event 'down k) (event 'up k))
  (define (show file)
    (step! app) (step! app)
    (unless (call-method (call-method (application-output app) 'get-screenshot)
                         'write (Filename (str file))) (error "capture failed")))
  (show "dist/embertrail.png")
  (send-input! inputs '(key arrow_right) #t)
  (send-input! inputs '(key arrow_right) #f)
  (unless (eq? (control-focus group) 'bow) (error "spatial navigation failed"))
  (event 'down 'bow) (event 'move 'charm) (event 'up 'charm)
  (unless (equal? gear starter) (error "wrong slot accepted"))
  (event 'down 'bow) (event 'move 'weapon) (event 'up 'weapon)
  (unless (eq? (worn gear 'weapon) 'bow) (error "drop failed"))
  (click 'frost) (click 'sun)
  (unless (ready? gear) (error "loadout should work"))
  (click 'theme) (click 'go)
  (unless (and won? daylight?) (error "theme or goal failed"))
  (show "dist/embertrail-summit.png")
  (click 'go)
  (unless (and (not won?) (equal? gear starter)) (error "reset failed")))

;; Interactive runs stay in run! until Escape or window close. The final
;; thunk also closes the scene if setup or a scripted check raises an error.
(dynamic-wind
  (lambda () (open-application! app))
  (lambda () (setup!) (if (or checking? smoke?) (check!) (run! app)))
  (lambda () (close-application! app)))
