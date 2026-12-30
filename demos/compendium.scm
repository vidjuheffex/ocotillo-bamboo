;; Run make compendium. Try End to jump over almost ten thousand entries,
;; then S to sort by power. The same relic stays selected in its new row.
;;
;; Start at book to see the two panes. Follow card to see how an ID
;; becomes a picture, or move! to see how to navigate an unmounted item.
;; The two art files are shared with Ridgepack and Embertrail.
(import (scheme base) (scheme cxr) (scheme write) (scheme process-context)
        (only (srfi 1) iota count) (reactive) (ocotillo python)
        (only (srfi 132) list-sort) (only time perf-counter)
        (only builtins len) (only operator getitem)
        (only panda3d.core loadPrcFileData PNMImage Texture SamplerState Filename
              GamepadButton InputDeviceManager InputDevice)
        (bamboo application) (bamboo scene) (bamboo layout) (bamboo ui)
        (bamboo actions) (bamboo action-input) (bamboo control-input))
(include "ridge-art.scm")
(include "ember-art.scm")

(define updates-only? (member "--benchmark-updates" (command-line)))
(define checking? (or updates-only? (member "--check" (command-line))))
(define smoke? (member "--smoke" (command-line)))
(when checking? (loadPrcFileData "" "load-display p3tinydisplay\naudio-library-name null"))
(define app (make-application (title "Frostline   /   Adventurer's Compendium") (size 1180 784)
                              (output-mode (if checking? 'offscreen 'onscreen))))
(define view #f)
(define frame #f)
(define notes-view #f)
(define counters #f)
(define icons #f)
(define banner #f)
(define night #f)
(define num number->string)
(define join string-append)

;; An ID is the permanent identity of a find. The art, name, origin and
;; ratings are deterministic, so we can generate them lazily from that ID.
(define total 10000)
(define tabs '(all arms cloaks charms camp))
(define labels '("All" "Arms" "Cloaks" "Charms" "Camp"))
(define types '#(arms arms cloaks cloaks charms charms camp camp camp camp camp camp))
(define names '#("Blade" "Bow" "Cape" "Cowl" "Jade" "Star"
                 "Flask" "Roll" "Rations" "Kettle" "Stew" "Berries"))
(define origins '#("Ash" "Pine" "Frost" "Dusk" "Vale" "Dawn" "Mist" "Reed" "Oak" "Snow" "Sun"))
(define notes
  '#("Tempered by the smiths of Northwatch. The edge rings softly before a storm."
     "Strung with river flax. Hunters keep the string under a cloak on wet days."
     "Dyed with rowan bark. Guides wear it to stay visible in a whiteout."
     "A fleece lining keeps the wind out on long watches above the tree line."
     "Polished by the river. Travelers trade these stones for a safe crossing."
     "A shard of amber set in brass. Hold it up to the last light of day."
     "A double wall keeps pine tea warm through a long winter night."
     "Woven on a valley loom. A waxed outer layer sheds the morning dew."
     "Roasted seeds and sour cherries for the steepest part of the trail."
     "The folding handle fits over a forked branch above the fire."
     "A hearty stew of beans and mountain herbs. Best shared after the climb."
     "Found in the shade of old pines. The juice stains a map for good."))
(define (kind id) (modulo id 12))
(define (icon id) (vector-ref icons (kind id)))
(define (item-name id)
  (join (vector-ref origins (modulo (+ (* id 7) (quotient id 12)) 11))
        " " (vector-ref names (kind id))))
(define (serial id)
  (let ((n (num (+ id 1)))) (join "#" (make-string (- 5 (string-length n)) #\0) n)))
(define (power id) (+ 1 (modulo (+ 87 (* 37 id) (quotient id 9)) 100)))
(define (rating id salt) (+ 1 (modulo (+ (* 13 salt) (* id salt)) 100)))

;; Index the catalog once by power. Walk the buckets from high to low,
;; preserving serial order within each bucket.
(define by-number (make-vector total))
(define by-power (make-vector total))
(let ((buckets (make-vector 101 '())) (slot 0))
  (do ((i (- total 1) (- i 1))) ((< i 0))
    (vector-set! by-number i i)
    (vector-set! buckets (power i) (cons i (vector-ref buckets (power i)))))
  (do ((level 100 (- level 1))) ((zero? level))
    (for-each (lambda (id) (vector-set! by-power slot id) (set! slot (+ 1 slot)))
              (vector-ref buckets level))))

;; This collection never changes. Split each order into tabs at startup,
;; so switching tabs or sorting only swaps two vector references. Each
;; tab stores the visible IDs and a reverse lookup from ID to position.
(define (tab-index source)
  (let ((groups (map (lambda (tab) (cons tab '())) (cdr tabs))))
    (do ((i (- total 1) (- i 1))) ((negative? i))
      (let* ((id (vector-ref source i))
             (group (assq (vector-ref types (kind id)) groups)))
        (set-cdr! group (cons id (cdr group)))))
    (map (lambda (group)
           (let* ((tab (car group))
                  (ids (if (eq? tab 'all) source (list->vector (cdr group))))
                  (positions (make-vector total #f)))
             (do ((i 0 (+ i 1))) ((= i (vector-length ids)))
               (vector-set! positions (vector-ref ids i) i))
             (list tab ids positions)))
         (cons '(all) groups))))
(define numbered (tab-index by-number))
(define ranked (tab-index by-power))
(define rows by-number)
(define locations (caddr (assq 'all numbered)))
(define category 'all)
(define ranked? #f)
(define-reactive selected 0)
(define (index) (vector-ref locations selected))
(define (reindex! tab sort?)
  (let ((order (assq tab (if sort? ranked numbered))))
    (set! category tab)
    (set! ranked? sort?)
    (set! rows (cadr order))
    (set! locations (caddr order))
    (unless (index) (set! selected (vector-ref rows 0)))
    ;; Sorting can change the entry number without changing selected.
    (invalidate-ui! frame)
    (invalidate-ui! notes-view)
    (invalidate-ui! view)
    (ui-reveal! view 'catalog (index))))

;; Keys on the cards come from virtual-grid. A card only describes its
;; contents. The grid gives it a width that fits the current column count.
(define paper "#fff2d4")
(define muted "#a3b8c8")
(define gold "#ffbf69")
(define mint "#78e1c2")
(define (label s size ink) (text s (font-size size) (color ink)))
;; Each ID has permanent art and stats. Selection is the one value that
;; can change its appearance. Bamboo checks this even for a retained card.
(define (selected-item? id) (= id selected))
(define card-height 130)
(define card-inset 12)
(define label-height 17)
;; Reuse the same styles across the entire grid. The title, serial, power
;; and icon vary per item, but their alignment and sizing stay the same.
(define-style tile (padding card-inset 13) (radius 10) (align 'center))
(define-style ordinary-tile tile (border 1 "#314458") (background "#1b2a3b"))
(define-style chosen-tile tile (border 2 gold) (background "#403538"))
;; The serial always starts at the left edge. Give it the whole line so
;; layout can skip measuring a unique string for every incoming item.
;; The power label still needs its natural width to align to the right.
(define-style serial-style (font-size 12) (color muted) (align-self 'start)
  (width 'fill) (height label-height))
(define-style chosen-serial serial-style (color gold))
(define-style power-style (font-size 12) (color mint) (align-self 'end) (height label-height)
  (offset 0 (- (+ label-height (* 2 card-inset)) card-height)))
(define-style icon-style (width 64) (height 64) (offset 0 -3))
(define-style title-style (font-size 17) (color paper) (offset 0 43))
(define (card id)
  ;; A fixed-height tile only needs one stack. Anchor the serial at the
  ;; upper left, then lift the right-aligned power label onto the same line.
  (let ((chosen? (selected-item? id)))
    (stack (if chosen? chosen-tile ordinary-tile)
      (text (serial id) (if chosen? chosen-serial serial-style))
      (text (join (num (power id)) " PWR") power-style)
      (box icon-style (texture (icon id)))
      (text (item-name id) title-style))))

(define (chip id caption active?)
  (column (key id) (radius 7) (padding 0 13) (justify 'center)
    (background (if active? mint "#213346"))
    (label caption 15 (if active? "#102931" paper))))
(define (catalog)
  (column (width 'fill) (gap 16)
    (row (height 37) (gap 6)
      (map (lambda (id title) (chip id title (eq? category id))) tabs labels)
      (space) (chip 'sort (if ranked? "Sort   Power" "Sort   ID") #f))
    (box (key 'window) (height 'fill))))

;; A stat is a keyed rectangle. When selection changes, Bamboo animates
;; its width from the current value, even if a previous move is in flight.
(define (meter id caption value tint)
  (column (height 36) (gap 6)
    (row (height 21) (align 'center) (justify 'between)
      (label caption 15 muted) (label (num value) 16 tint))
    (stack (height 7) (background "#0f1b29") (radius 3)
      (box (key id) (width (percent value)) (radius 3) (background tint)
           (transition-layout .23)))))
(define (detail id)
  (column (width 306) (radius 12) (background "#1b2a3b") (padding 16) (gap 12)
    (row (height 20) (align 'center) (justify 'between)
      (label "F I E L D   N O T E S" 13 gold) (label (serial id) 14 muted))
    (stack (height 164)
      (box (texture night))
      (box (align-self 'center) (width 128) (height 128) (texture (icon id))))
    (column (gap 8)
      (label (item-name id) 27 paper)
      (label (vector-ref notes (kind id)) 16 muted))
    (space)
    (meter 'power "Power" (power id) mint)
    (meter 'craft "Craft" (rating id 19) gold)
    (meter 'rarity "Rarity" (rating id 7) "#baa4ff")
    (row (height 22) (align 'center) (justify 'between)
      (label "Entry" 14 muted)
      (label (join (num (+ (index) 1)) "   /   " (num (vector-length rows))) 15 paper))))

;; The book lays out two empty rectangles. Separate mounts fill them so
;; scrolling never rebuilds the frame or interrupts the animated meters.
(define (book w h)
  (column (background "#101c2a")
    (stack (height 108)
      (box (texture banner))
      (column (justify 'center) (padding 0 30) (gap 3)
        (label "F R O S T L I N E     /     10,000  F I N D S" 13 gold)
        (label "Adventurer's Compendium" 34 paper)))
    (row (height 'fill) (padding 20 26 0 26) (gap 20) (catalog) (box (key 'notes) (width 306)))
    (row (height 50) (padding 0 26) (align 'center)
      (label "Arrows   Move      Tab   Filter      S   Sort      Home / End   Jump      Esc   Close" 13 muted))))

(define (pane id content)
  (let ((r (placement-rect (find-placement (ui-layout frame) id))))
    (stack (stack (offset (car r) (cadr r)) (width (caddr r)) (height (cadddr r)) content))))
(define (screen w h)
  (pane 'window
    (virtual-grid rows values card (key 'catalog) (item-version selected-item?)
      (auto-tracks 172) (gap 10) (item-height card-height) (overscan 1))))
(define (field-notes w h) (pane 'notes (detail selected)))
(define (grid-placement) (find-placement (ui-layout view) 'catalog))
(define (mounted)
  (let ((obj (placement-object (grid-placement))))
    (- (property obj 'scroll-end) (property obj 'scroll-start))))
(define (diagnostics w h)
  (define (nodes layer) (cdr (assq 'nodes (ui-stats layer))))
  (column (space)
    (row (height 50) (padding 0 26) (align 'center) (justify 'end)
      (label (join (num (mounted)) " cards mounted     /     "
                   (num (+ (nodes frame) (nodes view) (nodes notes-view))) " UI nodes") 14 mint))))

;; Navigation uses the number of columns in the last completed layout.
;; End can select an entry with no scene node. On the next frame reveal
;; computes its row using the new layout, including any resize or sort.
(define (move! direction)
  (let ((i (grid-next-index (grid-placement) (index) direction)))
    (set! selected (vector-ref rows i))
    (ui-reveal! view 'catalog i)))
(define (choose! id)
  (cond ((number? id) (set! selected id) (ui-reveal! view 'catalog (index)))
        ((eq? id 'sort) (reindex! category (not ranked?)))
        ((memq id tabs) (reindex! id ranked?))))
(define (command! id)
  (case id
    ((quit) (request-stop! app))
    ((sort) (choose! 'sort))
    ((filter) (let ((more (cdr (memq category tabs)))) (choose! (if (pair? more) (car more) 'all))))
    (else (when (ui-layout view) (move! id)))))

;; The raw pointer and ui-hit both use window pixels. Let the viewport
;; take the thumb first. A click requires a matching press and release.
(define held #f)
(define dragging? #f)
(define (pointer)
  (and (not checking?)
       (let ((p (call-method (application-output app) 'get-pointer 0)))
         (and (call-method p 'get-in-window)
              (list (call-method p 'get-x) (call-method p 'get-y))))))
(define (point! event xy)
  (define (hit) (or (apply ui-hit view xy) (apply ui-hit frame xy)))
  (cond ((or (not xy) (eq? event 'cancel))
         (ui-scroll-pointer! view 'cancel 0 0)
         (set! dragging? #f) (set! held #f))
        ((eq? event 'down)
         (set! dragging? (apply ui-scroll-pointer! view event xy))
         (set! held (and (not dragging?) (hit))))
        ((eq? event 'up)
         (unless (apply ui-scroll-pointer! view event xy)
           (when (and held (equal? held (hit))) (choose! held)))
         (set! dragging? #f) (set! held #f))
        (else (apply ui-scroll-pointer! view event xy))))

(define bindings
  '((up (key arrow_up) (gamepad-button up)) (down (key arrow_down) (gamepad-button down))
    (left (key arrow_left) (gamepad-button left)) (right (key arrow_right) (gamepad-button right))
    (home (key home)) (end (key end)) (page-up (key page_up)) (page-down (key page_down))
    (filter (key tab) (gamepad-button south)) (sort (key s) (gamepad-button north))
    (quit (key escape) (gamepad-button east))))
(define inputs (make-action-map (append bindings pointer-bindings)
                 (list (cons 'book (map car bindings)) pointer-context)))
;; Use the first gamepad connected at startup, if one is available.
(define (controller)
  (let ((pads (call-method (call-method InputDeviceManager 'get-global-ptr)
                'get-devices (attribute-ref (attribute-ref InputDevice 'DeviceClass) 'gamepad))))
    (and (positive? (len pads))
         (panda-gamepad-reader (getitem pads 0)
           (map (lambda (name handle) (list name (call-method GamepadButton handle)))
                '(south east north up down left right)
                '(face-a face-b face-y dpad-up dpad-down dpad-left dpad-right))
           '() .15))))

(define (setup!)
  (define (listen id proc)
    (on-dispose! (application-scene app) (on-action! inputs id proc)))
  (set! icons (list->vector (append (relic-art) (gear-art))))
  (set! banner (skyline))
  (set! night (camp))
  ;; All the art is ready and the builders never await a worker. The
  ;; synchronous mounts run directly in registration order.
  (set! frame (mount-ui-sync! app book 980 730))
  (set! notes-view (mount-ui-sync! app field-notes 980 730 51))
  (set! view (mount-ui-sync! app screen 980 730 52))
  (set! counters (mount-ui-sync! app diagnostics 980 730 53))
  ;; Row changes can repaint the grid without calling screen again.
  ;; A highlight alone doesn't change the counts in the footer.
  (let ((last-count #f))
    (on-ui-paint! view
      (lambda ()
        (let ((count (mounted)))
          (unless (equal? count last-count)
            (set! last-count count)
            (invalidate-ui! counters))))))
  (set-active-contexts! inputs '(book pointer))
  (attach-action-input! app inputs (and (not checking?) (controller)))
  (for-each (lambda (id)
              (listen id (lambda (phase value) (when (eq? phase 'press) (command! id)))))
            (map car bindings))
  (for-each (lambda (id)
              (listen id (lambda (phase value) (when (eq? phase 'press) (point! id (pointer))))))
            '(wheel-up wheel-down))
  (listen 'click (lambda (phase value)
                   (point! (case phase ((press) 'down) ((release) 'up) (else 'cancel)) (pointer))))
  (on-frame! app (lambda (dt) (when dragging? (point! 'move (pointer)))) "Scroll drag"))

;; --check uses TinyDisplay. --smoke exercises the same inputs in a window.
(define (check!)
  (define (tap source)
    (send-input! inputs source #t) (send-input! inputs source #f)
    (advance! app .3))
  (define (check-selection id)
    (unless (and (= selected id) (ui-node view id) (< 0 (mounted) 100))
      (error "selection missing or too many mounted entries" selected (mounted))))
  (step! app) (step! app)
  (check-selection 0)
  (let ((picture (PNMImage)))
    (unless (and (call-method (application-output app) 'get-screenshot picture)
                 (call-method picture 'write (Filename "dist/compendium.png")))
      (error "compendium capture failed")))
  (display "Opening grid has ") (write (mounted)) (display " cards. ") (write (ui-stats view)) (newline)
  ;; Use the actual output scale so the scripted click takes the same
  ;; path on a Retina window and on the fixed offscreen surface.
  (let* ((r (placement-rect (find-placement (ui-layout view) 1)))
         (scale (/ (call-method (application-output app) 'get-x-size)
                   (caddr (placement-rect (ui-layout view)))))
         (xy (list (* scale (+ 12 (car r))) (* scale (+ 12 (cadr r))))))
    (point! 'down xy) (point! 'up xy)
    (advance! app .016)
    (check-selection 1)
    (unless (positive? (cdr (assq 'moving (ui-stats notes-view)))) (error "meters did not move"))
    (point! 'wheel-down xy)
    (advance! app .05)
    (unless (> (property (placement-object (grid-placement)) 'scroll-position) 0)
      (error "wheel did not move grid")))
  (tap '(key end))
  (check-selection 9999)
  (tap '(key s))
  (check-selection 9999)
  (tap '(gamepad-button south))
  (unless (and (eq? 'arms category) (< (vector-length rows) 2000)) (error "filter failed"))
  (tap '(key home))
  (tap '(key page_down))
  (unless (> (index) 0) (error "paging failed"))
  (check-selection selected)
  (step! app))

(include "../benchmarks/compendium.scm")
(dynamic-wind
  (lambda () (open-application! app))
  (lambda ()
    (setup!)
    (cond ((or updates-only? (member "--benchmark" (command-line))) (benchmark-compendium!))
          ((or checking? smoke?) (check!))
          (else (run! app))))
  (lambda () (close-application! app)))
