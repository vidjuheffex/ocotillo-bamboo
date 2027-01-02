;;> Compose keyed widgets directly inside ordinary layout containers.
(define-library (bamboo widgets)
  (export copy-text! @ widget-minimum-size with-theme with-widget-style
          (rename component-custom-widget custom-widget) widget-navigation widget-wrap-focus widget-state? widget-label widget-id widget-value widget-focus focus-widget! widget-hover
          month-days
          (rename component-date-picker date-picker)
          (rename component-time-picker time-picker) dock-target move-items
          (rename component-dock-tabs dock-tabs)
          (rename component-editable-cell editable-cell)
          autofocus data-item-version
          (rename component-data-table data-table)
          (rename component-tooltip-label tooltip-label) (rename live-command command) (rename live-standard standard-command) command-shortcut-label command-id command-title command-bindings connect-commands! invoke-command!
          (rename component-command-menu command-menu)
          (rename component-command-palette command-palette)
          (rename component-icon-button icon-button)
          (rename component-button-group button-group)
          (rename component-split-button split-button)
          (rename component-tri-state tri-state)
          (rename component-search-field search-field)
          (rename component-combo-box combo-box)
          (rename component-multi-select multi-select)
          (rename component-range-slider range-slider)
          (rename component-color-picker color-picker) rgb-hex hex-rgb
          widget-enabled? widget-density widget-command-filter widget-pointer-filter
          (rename component-action-button action-button) divider
          select-items move-item
          (rename component-data-view data-view)
          (rename component-tree-view tree-view)
          (rename component-splitter splitter)
          (rename component-notice notice)
          (rename component-dialog-panel dialog-panel)
          number-field
          widget-theme
          (rename component-toolbar toolbar)
          (rename component-tab tab)
          (rename component-tab-bar tab-bar)
          (rename component-segmented segmented)
          (rename component-property-inspector property-inspector)
          (rename component-property-row property-row)
          (rename component-section section)
          (rename component-xyz-field xyz-field)
          button toggle checkbox slider radio-group dropdown scroll-list progress-bar
          text-field text-area bind-value value-binding
          widget-bindings widget-contexts widget-view (rename live-widgets! mount-widgets!))
  (import (only sys platform) (bamboo icons) (bamboo private icons) (scheme base) (scheme char) (scheme cxr)
          (srfi 211 syntax-case) (bamboo private callbacks)
          (only (bamboo actions) on-action!)
          (only (srfi 152) string-contains) (bamboo layout) (bamboo ui)
          (prefix (bamboo interaction) c:)
          (only (bamboo application) after-paint!)
          (only (scheme hash-table) make-hash-table hash-table-set! hash-table-ref/default)
          (only (reactive) watch)
          (only (bamboo private behavior) indexed-list hover-change stage-activations! staged-activations commit-activation!)
          (only (srfi 1) append-map list-index filter delete-duplicates every iota take drop)
          (only (bamboo interaction) copy-text! minimum maximum step scrub precision integer-mode suffix select-all-on-focus parse-number format-number rounding on-delta
                placeholder max-length validate-text bind-value value-binding)
          (only (bamboo interaction) control-command-filter control-pointer-filter pointer-bindings pointer-context attach-controls! detach-controls!) (bamboo theme))
  (begin
    (define-record-type <widget>
      (widget item render enabled focus) widget?
      (focus autofocus?)
      (enabled enabled-of)
      (item item-of) (render renderer))
    (define widget-enabled? (make-parameter #t))
    (define widget-command-filter control-command-filter)
    (define widget-pointer-filter control-pointer-filter)
    (define widget-minimum-size (make-parameter '()))
    (define-syntax with-theme
      (syntax-rules ()
        ((_ palette body ...) (parameterize ((widget-theme palette)) body ...))))
    (define-syntax with-widget-style
      (syntax-rules ()
        ((_ kind (decl ...) body ...)
         (with-theme (theme (widget-theme) (widget-scope kind decl ...)) body ...))))
    ;; Local styles belong to the constructor currently building its parts.
    ;; Deferred painters capture the rules before this scope closes.
    (define component-context (make-parameter #f))
    (define (component-rules kind)
      (let ((ctx (component-context)))
        (if (and ctx (eq? kind (car ctx))) (cdr ctx) '())))
    (define (component-style kind name . states)
      (let ((palette (widget-theme)) (rules (component-rules kind)))
        (and (or (pair? rules) (assq 'rhythm palette) (assq 'type-roles palette) (assq 'rules palette) (assq 'corner-radius palette))
             (apply widget-resolved-style palette kind name states rules))))
    (define (child-rules kind name)
      (apply widget-child-rules (widget-theme) kind name (component-rules kind)))
    (define (child-widget kind name make . args)
      (apply make (append args (child-rules kind name))))
    (define widget-navigation (make-parameter 'linear))
    (define widget-wrap-focus (make-parameter 'none))
    (define widget-state? c:control-state?)
    (define widget-label c:control-label)
    (define widget-id c:control-id)
    (define widget-value c:control-value)
    (define widget-focus c:control-focus)
    (define widget-hover c:control-hover)
    (define focus-widget! c:focus-control!)
    (define (density-rules rules)
      (if (not (widget-density)) rules
          (cons (widget-size (widget-density)) rules)))
    (define (styled-widget constructor args)
      (let ((palette (widget-theme))
            (rules (density-rules (filter style-rule? args)))
            (item (apply constructor (filter (lambda (x) (not (style-rule? x))) args))))
        (flow-slot
          (widget item (lambda (group c) (apply control-view group c palette rules))
                  (widget-enabled?) #f))))
    ;; The keyed hit region belongs to the widget even if its content changes.
    (define (custom-widget id receive render . rules)
      (let ((palette (widget-theme)))
        (flow-slot
          (widget (c:interaction id receive)
            (lambda (group c)
              (stack (@ (key id) (style (apply widget-resolved-style palette 'custom 'root
                  (filter (lambda (state) (widget-state? group c state))
                          '(focused focus-visible pressed hover disabled dragging)) rules)))
                (render group c)))
            (widget-enabled?) #f))))
    (define (slot-widget node)
      (let ((value (and (flow-object? node) (eq? (flow-kind node) 'slot)
                        (property node 'value))))
        (unless (widget? value) (error "expected a widget"))
        value))
    ;;> Supply a custom presentation receiving the focus group and item.
    ;;> Key the interactive region with the item's ID.
    (define (widget-view node render)
      (unless (procedure? render) (error "expected widget renderer"))
      (flow-slot (widget (item-of (slot-widget node)) render (enabled-of (slot-widget node)) (autofocus? (slot-widget node)))))
    ;; Only request focus on entry, so typing or dismissal survives a rebuild.
    (define (autofocus node)
      (let ((w (slot-widget node)))
        (flow-slot (widget (item-of w) (renderer w) (enabled-of w) #t))))
    (define-syntax widgets
      (syntax-rules ()
        ((_ (name constructor) ...)
         (begin (define (name . args) (styled-widget constructor args)) ...))))
    (widgets (raw-indexed-list indexed-list) (raw-number-field c:number-field-behavior) (raw-button c:button-behavior) (raw-toggle c:toggle-behavior) (raw-checkbox c:checkbox-behavior)
             (raw-slider c:slider-behavior) (raw-radio-group c:radio-group-behavior) (raw-dropdown c:dropdown-behavior)
             (raw-scroll-list c:scroll-list-behavior) (raw-progress-bar c:progress-bar-behavior)
             (raw-text-field c:text-field-behavior) (raw-text-area c:text-area-behavior))

    (include "widget-properties.scm")
    (include "components.scm")
    (include "workbench.scm")
    (include "component-properties.scm")
    (define grid-keys
      '((grid-home (key home)) (grid-end (key end))
        (grid-page-up (key page_up)) (grid-page-down (key page_down))))
    (define widget-bindings (append c:control-bindings grid-keys pointer-bindings))
    (define widget-contexts (list (append c:control-context (map car grid-keys)) pointer-context))

    (define (mount-widgets! app inputs build back . reader)
      (define view #f)
      (define reconciling? #f)
      (define prior-focus-request #f)
      (define template #f)
      (define tree #f)
      (define panels '())
      (define faces (make-hash-table eq?))
      (define watches '())
      (define (retire! keep?)
        (set! watches
          (filter (lambda (p)
                    (if (keep? (car p)) #t (begin ((cdr p)) #f)))
                  watches)))
      ;; A tab body and its strip read the same binding. Neither read
      ;; should subscribe the enclosing workspace to selection changes.
      (define (tracked entry read dirty!)
        (let ((result #f))
          (define stop
            (watch (and read (let ((run read))
                               (set! read #f) (set! result (run)) #t))
                   (lambda (initial?) (unless initial? (dirty!)))))
          (set! watches (cons (cons entry stop) watches))
          result))
      (define changed '())
      (define painted-actions '())
      (define switches '())
      (define previous '())
      (define (targets)
        (map (lambda (k) (if (pair? k) (car k) k))
             (list (widget-focus group) (widget-hover group) (c:control-pressed group)
                   (c:control-popup group) (c:control-editing group))))
      (define (mark!)
        (unless reconciling?
          (set! changed (append (or (hover-change) (append previous (targets))) changed))
          (refresh-ui-flow! view update!)))
      (define group
        (apply c:make-controls '()
          mark!
          (c:navigation (widget-navigation))
          (if (eq? (widget-wrap-focus) 'none) '() (list (c:wrap-focus (widget-wrap-focus))))))
      ;; Expand only the selected tab body. Retain other groups, including
      ;; their controls and captures, across a selection in this group.
      (define (expand node prior replace)
        (map-flow-slots node
          (lambda (entry)
            (if (panel? entry)
                (let* ((old (assq entry prior))
                       (id (panel-id entry))
                       (body
                         (if (and old (not (memq id replace)))
                             (cdr old)
                             (tracked entry (panel-read entry)
                               (lambda ()
                                 (set! switches (cons id switches))
                                 (refresh-ui-flow! view update!))))))
                  (set! panels (cons (cons entry body) panels))
                  (expand body prior replace))
                (flow-slot entry)))))
      (define (update!)
        (let ((ids switches))
          (set! switches '())
          (if (pair? ids) (install! ids) (repaint!))))
      (define (present w h)
        (set! switches '())
        (set! template (build w h))
        (retire! (lambda (_) #f))
        (set! panels '())
        (install! '()))
      (define (install! replace)
        (let ((prior panels))
          (set! panels '())
          (retire! (lambda (e) (not (and (panel? e) (memq (panel-id e) replace)))))
          (set! tree (expand template prior replace)))
        (let ((items '()))
          ;; Walk the finished tree, since constructor evaluation order
          ;; need not match visual focus order.
          (define (collect node)
            (if (eq? (flow-kind node) 'slot)
                (set! items (cons (slot-widget node) items))
                (for-each collect (flow-children node))))
          (collect tree)
          (dynamic-wind
            (lambda () (set! reconciling? #t))
            (lambda ()
              (c:reconcile-controls! group (map item-of (reverse items)))
              (for-each (lambda (entry)
                          (c:set-control-enabled! group (c:control-id (item-of entry)) (enabled-of entry)))
                        items)
              (let* ((requests (filter (lambda (w) (and (enabled-of w) (autofocus? w))) items))
                     (item (and (pair? requests) (item-of (car requests))))
                     (id (and item (c:control-id item))))
                (when (and id (not (eq? id prior-focus-request)))
                  (c:focus-control! group id)
                  (when (memq (c:control-kind item) '(text-field text-area number-field))
                    (c:begin-text! group id)))
                (set! prior-focus-request id)))
            (lambda () (set! reconciling? #f)))
          (retire! (lambda (e) (if (panel? e) (assq e panels) (memq e items))))
          (let ((prior faces))
            (set! faces (make-hash-table eq?))
            (when (pair? replace)
              (for-each
                (lambda (e)
                  (let ((face (hash-table-ref/default prior e #f)))
                    (when face (hash-table-set! faces e face))))
                items)))
          (repaint!)))
      (define (repaint!)
        (let ((dirty changed))
          (set! changed '())
          (set! previous (targets))
          (set! painted-actions (staged-activations group))
          (map-flow-slots tree
            (lambda (entry)
              (let* ((item (item-of entry)) (id (c:control-id item))
                     (cached (hash-table-ref/default faces entry #f)))
                ;; Give custom content and fixed-color themes the same
                ;; pressed cue without adding a node or changing hit regions.
                (define (render)
                  (let ((face ((renderer entry) group item)))
                    (if (and (c:control-state? group item 'pressed)
                             (not (memq (c:control-kind item) '(radio list)))
                             (not (property face 'opacity)))
                        (style-flow face (opacity .85))
                        face)))
                (if (and cached (not (memq id dirty)))
                    cached
                    (let ((face
                            (if (eq? (c:control-kind item) 'radio)
                                (begin
                                  (retire! (lambda (e) (not (eq? e entry))))
                                  (tracked entry render
                                    (lambda ()
                                      (set! changed (cons id changed))
                                      (refresh-ui-flow! view update!))))
                                (render))))
                      (hash-table-set! faces entry face)
                      face)))))))
      (define (painted!)
        (let ((batch (reverse painted-actions)))
          (set! painted-actions '())
          (when (pair? batch)
            (after-paint! app
              (lambda ()
                (for-each
                  (lambda (entry)
                    (when (ui-visible? view)
                      (set! changed (cons (car entry) changed))
                      (commit-activation! group entry)
                      (when (and (eq? (cadr entry) 'radio)
                                 (list-index (lambda (p) (eq? (panel-id (car p)) (car entry))) panels))
                        (set! switches (cons (car entry) switches)))))
                  batch))))))
      (unless (and (procedure? build) (procedure? back)
                   (or (null? reader) (and (null? (cdr reader)) (procedure? (car reader)))))
        (error "expected widget builder, back action and optional pointer reader"))
      (stage-activations! group)
      (set! view (apply mount-ui! app present (widget-minimum-size)))
      (guard (e (else (close-ui! view) (raise e)))
        (let ((channel (apply attach-controls! app view group inputs back reader)))
          (on-ui-paint! view painted!)
          (on-ui-layout! view
            (lambda (event) (when (eq? event 'close)
                              (retire! (lambda (_) #f))
                              (detach-controls! channel)))))
        view))

    ;;> (mount-widgets! app inputs build back [reader]) calls build with
    ;;> logical width and height. Supply a back action and optionally an
    ;;> output-pixel pointer reader. Close with close-ui!.
    (define-syntax live-widgets!
      (lambda (form)
        (syntax-case form ()
          ((_ app inputs build back reader ...)
           #'(mount-widgets! app inputs (live-callback build (w h))
                             (live-callback back ()) (live-callback reader ()) ...))
          ((_ args ...) #'(mount-widgets! args ...))
          (_ #'mount-widgets!))))
    ;;> (command id title key run) binds a shortcut to a zero-argument action.
    (define-syntax live-command
      (lambda (form)
        (syntax-case form ()
          ((_ id title key run) #'(command id title key (live-callback run ())))
          ((_ args ...) #'(command args ...))
          (_ #'command))))
    ;;> (standard-command id run) supplies the standard title and shortcut.
    (define-syntax live-standard
      (lambda (form)
        (syntax-case form ()
          ((_ id run) #'(standard-command id (live-callback run ())))
          ((_ args ...) #'(standard-command args ...))
          (_ #'standard-command))))))
