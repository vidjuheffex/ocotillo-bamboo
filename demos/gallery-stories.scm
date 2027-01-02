;; One expression drives the canvas and the copyable example.
(define fixtures '())
(define-syntax fixture
  (syntax-rules ()
    ((_ id form)
     (begin form (set! fixtures (cons (cons 'id 'form) fixtures))))))
(fixture clicks (define-reactive clicks 0))
(fixture flag (define-reactive flag #t))
(fixture state (define-reactive state 'mixed))
(fixture index (define-reactive index 1))
(fixture tags (define-reactive tags '("Ink")))
(fixture amount (define-reactive amount 60))
(fixture interval (define-reactive interval '(20 75)))
(fixture rgb (define-reactive rgb '(80 180 160)))
(fixture axes (define-reactive axes '(12 24 36)))
(fixture date (define-reactive date '(2028 1 31)))
(fixture clock (define-reactive clock '(9 30)))
(fixture name (define-reactive name "Juniper"))
(fixture query (define-reactive query ""))
(fixture notes (define-reactive notes "Select any part of this line.\nType to replace it."))
(fixture page (define-reactive page 'Design))
(fixture groups (define-reactive groups '(root)))
(fixture picked (define-reactive picked '(leaf)))
(fixture selection (define-reactive selection '("Ink")))
(fixture choices (define choices '("Ink" "Clay" "Fern" "Sand" "Mist")))
(fixture preview! (define (preview!) (set! clicks (+ clicks 1))))
(fixture clear-count! (define (clear-count!) (set! clicks 0)))
(fixture commands (define commands (list (command 'run "Run" 'r preview!) (command 'clear "Clear" 'k clear-count!))))
(fixture choose! (define (choose! item) (set! selection (list item))))
(set! fixtures (cons '(tone define (tone role) (theme-color night-theme role)) fixtures))
(fixture card (define (card item selected? over?)
  (row (@ (style (padding 6) (align 'center)
    (background (tone (cond (selected? 'accent) (over? 'hover) (else 'well))))))
    (text item (@ (style (color (tone (if selected? 'on-accent 'ink)))))))))
(define (reset-samples!)
  (batch (set! clicks 0) (set! flag #t) (set! state 'mixed) (set! index 1)
    (set! tags '("Ink")) (set! amount 60) (set! interval '(20 75))
    (set! axes '(12 24 36)) (set! rgb '(80 180 160)) (set! date '(2028 1 31))
    (set! clock '(9 30)) (set! name "Juniper") (set! query "")
    (set! notes "Select any part of this line.\nType to replace it.")
    (set! page 'Design) (set! groups '(root)) (set! picked '(leaf)) (set! selection '("Ink"))))
(define (source expr)
  (let ((out (open-output-string))) (write expr out) (get-output-string out)))
;; Preserve the reader spelling of @ and quote in the displayed source.
(define (snippet expr)
  (define out (open-output-string))
  (define (show x depth)
    (cond ((eq? x '@) (display "@" out))
          ((and (pair? x) (eq? (car x) 'quote)) (display "'" out) (show (cadr x) depth))
          ((pair? x)
           (display "(" out)
           (show (car x) depth)
           (let loop ((xs (cdr x)) (i 0))
             (unless (null? xs)
               (if (or (and (eq? (car x) '@) (> i 0))
                       (and (pair? (car xs)) (eq? (caar xs) '@))
                       (and (pair? (car xs)) (memq (caar xs) '(tab button action-button))))
                   (begin (newline out) (display (make-string (+ depth 2) #\space) out))
                   (display " " out))
               (show (car xs) (+ depth 2))
               (loop (cdr xs) (+ i 1))))
           (display ")" out))
          (else (write x out))))
  (show expr 0)
  (get-output-string out))
;; Include the sample's transitive bindings when copying, without running
;; the example a second time or including unrelated gallery state.
(define (copy-source expr)
  (define out (open-output-string))
  (define seen '())
  (define (visit x)
    (cond ((pair? x) (unless (eq? (car x) 'quote) (for-each visit x)))
          ((and (symbol? x) (not (memq x seen)) (assq x fixtures))
           (let ((form (cdr (assq x fixtures))))
             (set! seen (cons x seen)) (visit form)
             (display (snippet form) out) (newline out)))))
  (display "(import (scheme base) (reactive) (bamboo layout) (bamboo icons) (bamboo theme) (bamboo widgets))\n" out)
  (visit expr)
  (display "(define (build w h)\n  " out) (display (snippet expr) out) (display ")\n" out)
  (get-output-string out))
(define-syntax story
  (syntax-rules ()
    ((_ title hint value (kind arg ...))
     (list 'kind title hint (lambda () value) (lambda () (kind arg ...))
           (snippet '(kind arg ...)) '(kind arg ...)))))
(define catalogue
  (list
    (list "Actions"
      (story "Button" "Trigger an action with a click, Enter or Space." clicks
        (button (@ (key 'run) (label "Run preview") (on-click preview!))))
      (story "Action button" "A compact action with a persistent selection." clicks
        (action-button (@ (key 'run) (label "Pin") (selected (odd? clicks)) (on-click preview!))))
      (story "Icons" "Choose an icon, then adjust Size and the accent color." 'search
        (icon (@ (name 'search) (size 24))))
      (story "Icon button" "A single icon for a compact toolbar." clicks
        (icon-button (@ (key 'add) (icon 'plus) (on-click preview!))))
      (story "Button group" "Place related actions side by side." clicks
        (button-group (@ (key 'actions))
          (action-button (@ (key 'run) (label "Run") (on-click preview!)))
          (action-button (@ (key 'clear) (label "Clear") (on-click clear-count!)))))
      (story "Split button" "Run the main action or reset the count with the arrow." clicks
        (split-button (@ (key 'split) (label "Run") (on-click preview!) (on-menu clear-count!))))
      (story "Toolbar" "Use Left and Right to move between actions." clicks
        (toolbar (@ (key 'tools))
          (button (@ (key 'run) (label "Run") (on-click preview!)))
          (button (@ (key 'clear) (label "Clear") (on-click clear-count!)))))
      (story "Command menu" "Select a command by name." clicks
        (command-menu (@ (key 'commands) (commands commands))))
      (story "Command palette" "Filter commands and activate a result." clicks
        (command-palette (@ (key 'commands) (value (bind-value query)) (commands commands)))))
    (list "Selection"
      (story "Checkbox" "Toggle a single option." flag
        (checkbox (@ (key 'pin) (label "Keep pinned") (value (bind-value flag)))))
      (story "Toggle" "Switch a setting on or off." flag
        (toggle (@ (key 'live) (label "Live preview") (value (bind-value flag)))))
      (story "Tri-state" "Resolve a mixed selection." state
        (tri-state (@ (key 'shared) (label "Shared") (value (bind-value state)))))
      (story "Radio group" "Choose a single finish." index
        (radio-group (@ (key 'finish) (value (bind-value index)) (choices choices))))
      (story "Segmented" "Use the arrow keys to change selection." index
        (segmented (@ (key 'finish) (value (bind-value index)) (choices choices))))
      (story "Dropdown" "Open the menu and select a finish." index
        (dropdown (@ (key 'finish) (label "Finish") (value (bind-value index)) (choices choices))))
      (story "Multi-select" "Toggle several finishes independently." tags
        (multi-select (@ (key 'tags) (value (bind-value tags)) (choices choices)))))
    (list "Text input"
      (story "Text field" "Select, replace or undo a single line." name
        (text-field (@ (key 'name) (label "Title") (value (bind-value name)))))
      (story "Text area" "Edit several lines and drag across a selection." notes
        (text-area (@ (key 'notes) (label "Notes") (rows 4) (value (bind-value notes)))))
      (story "Editable cell" "This field starts in edit mode." name
        (editable-cell (@ (key 'cell) (value (bind-value name)))))
      (story "Search field" "Type a query and use the clear button." query
        (search-field (@ (key 'query) (value (bind-value query)))))
      (story "Combo box" "Type to filter the list of finishes." query
        (combo-box (@ (key 'filter) (value (bind-value query)) (choices choices)))))
    (list "Values"
      (story "Number field" "Scrub the label or type a value from 0 to 100." amount
        (number-field (@ (key 'level) (label "Level") (value (bind-value amount))
                         (minimum 0) (maximum 100) (scrub 2))))
      (story "Slider" "Drag the thumb or use Left and Right." amount
        (slider (@ (key 'level) (label "Level") (value (bind-value amount)) (minimum 0) (maximum 100))))
      (story "Range slider" "Adjust either end of an interval." interval
        (range-slider (@ (key 'span) (value (bind-value interval)) (minimum 0) (maximum 100) (step 1))))
      (story "XYZ field" "Edit three coordinates as a vector." axes
        (xyz-field (@ (key 'position) (value (bind-value axes)) (scrub 4))))
      (story "Color picker" "Mix red, green and blue channels." rgb
        (color-picker (@ (key 'color) (value (bind-value rgb)))))
      (story "Date picker" "Change the month to see how short months work." date
        (date-picker (@ (key 'meeting) (value (bind-value date)))))
      (story "Time picker" "Choose an hour and minute." clock
        (time-picker (@ (key 'clock) (value (bind-value clock))))))
    (list "Data"
      (story "Scroll list" "Move through a window of three options." index
        (scroll-list (@ (key 'list) (label "Finishes") (value (bind-value index)) (choices choices) (rows 3))))
      (story "Data view" "Choose a virtual row with the mouse or keyboard." selection
        (data-view (@ (key 'list) (items choices) (selection selection) (on-select choose!)
                      (render card) (style (height 156) (item-height 36)))))
      (story "Data table" "Scroll records beneath a fixed header." selection
        (data-table (@ (key 'table) (header (text "Finish")) (items choices)
                       (selection selection) (on-select choose!) (render card) (style (part 'body (height 156) (item-height 36))))))
      (story "Tree view" "Expand the branch or select a leaf." picked
        (tree-view (@ (key 'tree) (nodes '((root "Library" (leaf "Finishes") (set "Textures"))))
                      (expanded (bind-value groups)) (selection picked)
                      (on-select (lambda (id) (set! picked (list id))))))))
    (list "Layout"
      (story "Tab bar" "Switch the mounted content with the tab strip." page
        (tab-bar (@ (key 'pages) (value (bind-value page)))
          (tab (@ (key 'Design) (label "Design") (render (lambda () (text "Design tools")))))
          (tab (@ (key 'Inspect) (label "Inspect") (render (lambda () (text "Properties")))))))
      (story "Dock tabs" "Select the active panel." page
        (dock-tabs (@ (key 'dock) (panels '(Design Inspect)) (value (bind-value page)))))
      (story "Inspector" "Group labeled editors in a panel." name
        (property-inspector (@ (key 'props))
          (property-row (@ (key 'title) (label "Title"))
            (text-field (@ (key 'name) (label "Title") (value (bind-value name)))))))
      (story "Property row" "Align a label with its editor." amount
        (property-row (@ (key 'volume) (label "Volume"))
          (number-field (@ (key 'level) (value (bind-value amount)) (minimum 0) (maximum 100)))))
      (story "Section" "Collapse or reveal a group of controls." flag
        (section (@ (key 'block) (label "Options") (value (bind-value flag)))
          (text-field (@ (key 'title) (label "Title") (value (bind-value name))))))
      (story "Divider" "Separate two groups of content." 'static
        (column (@ (style (gap 12))) (text "Basics") (divider) (text "Details")))
      (story "Splitter" "A hit target for an application-owned resize gesture." 'static
        (row (@ (style (height 70))) (column (@ (style (width 'fill))) (text "Left")) (splitter (@ (key 'split))) (text "Right"))))
    (list "Feedback"
      (story "Progress bar" "Display the value from the slider story." amount
        (progress-bar (@ (key 'progress) (label "Progress") (value (lambda () (/ amount 100.))))))
      (story "Notice" "Show an inline status message." 'static
        (notice (@ (label "All changes saved"))))
      (story "Tooltip" "Position a short label relative to its container." 'static
        (tooltip-label (@ (label "Open preview") (x 0) (y 0))))
      (story "Dialog panel" "The close action increments the event count." clicks
        (dialog-panel (@ (key 'dialog) (label "Export") (on-close preview!)) (text "Choose a format.")))
      (story "Custom widget" "Draw a focusable surface using the widget API." clicks
        (custom-widget (@ (key 'pad)
          (on-event (lambda (phase x y) (when (memq phase '(down accept)) (preview!)) #t))
          (render (lambda (g c) (box (@ (style (height 72) (background (tone (if (widget-state? g c 'focused) 'accent 'well))))))))))))))
