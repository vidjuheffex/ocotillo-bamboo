;; Viewports own one axis. A regular view measures a child, while a virtual
;; grid derives its full extent without asking the renderer about any item.
(declarations distance scroll-position)
(declarations positive item-height)
;;> Opt into retaining a card while its key and version are unchanged.
;;> Read all state affecting its appearance in the version procedure.
;;> A wrapper may supply its underlying renderer as the stable identity.
(define (item-version version . renderer)
  (unless (procedure? version) (error "expected an item version procedure"))
  (cond ((null? renderer) (prop 'item-version version))
        ((and (null? (cdr renderer)) (procedure? (car renderer)))
         (style (prop 'item-version version) (prop 'renderer-id (car renderer))))
        (else (error "expected one item renderer"))))
(define (overscan rows)
  (unless (and (exact-integer? rows) (>= rows 0)) (error "expected extra row count"))
  (prop 'overscan rows))
(define (scrollbar mode)
  (unless (memq mode '(auto hidden)) (error "invalid scrollbar mode" mode))
  (prop 'scrollbar mode))
(define (scroll-direction axis)
  (unless (memq axis '(vertical horizontal)) (error "invalid scroll axis" axis))
  (prop 'scroll-direction axis))
(define (viewport kind args . metadata)
  (let ((obj (build kind (append args (list (clip #t))) (width 'fill) (height 'fill) metadata)))
    (unless (property obj 'key) (error "a scroll viewport needs a key"))
    obj))
;;> Clip a single child and scroll its natural extent along one axis.
(define (scroll-view . args)
  (let ((obj (viewport 'scroll-view args)))
    (unless (= (length (flow-children obj)) 1) (error "scroll-view needs one child"))
    obj))
;;> Render just the visible rows and overscan of a vector or index range. Both procedures
;;> receive one item. The returned key identifies the root of its card.
(define (virtual-grid data identify render . args)
  (unless (and (or (vector? data) (and (exact-integer? data) (>= data 0))) (procedure? identify) (procedure? render))
    (error "expected a vector or count, item key procedure and renderer"))
  (let ((obj (viewport 'virtual-grid args
               (prop 'data data) (prop 'identify identify) (prop 'render render))))
    (unless (and (null? (flow-children obj)) (property obj 'item-height)
                 (number? (property obj 'tracks 1))
                 (not (eq? 'horizontal (property obj 'scroll-direction))))
      (error "virtual-grid needs item-height and supports vertical auto-tracks"))
    obj))

(define (with-properties obj pairs)
  (make-flow (flow-kind obj) (append pairs (properties obj)) (flow-children obj)))

;; Keep one more window of simple placements for immediate returns.
;; Only the placements belong to the snapshot. A hash table's wrapped
;; keys can keep the entire table alive until the next cyclic collection.
(define card-history (list 'card-history))
(define (previous-cards obj old)
  (let ((prior (and old (placement-object old))))
    (and prior (property obj 'item-version) (eq? 'virtual-grid (flow-kind prior))
         (equal? (property obj 'key) (property prior 'key))
         (eq? (or (property obj 'renderer-id) (property obj 'render))
              (or (property prior 'renderer-id) (property prior 'render)))
         (equal? (type-style obj) (type-style prior))
         (cons (filter (lambda (p) (property (placement-object p) 'card-version))
                       (placement-children (car (placement-children old))))
               (property prior card-history '())))))

;; Translation never changes a descendant's transform function. Skip
;; the general per-node selector and avoid allocating iterators at leaves.
(define (translate-tree p move reject-clip!)
  (let visit ((node p))
    (let ((obj (placement-object node)) (kids (placement-children node)))
      (when (and reject-clip! (property obj 'clip)) (reject-clip!))
      (placed obj (move (placement-rect node))
              (if (null? kids) kids (map visit kids))))))
(define (move-card p x y)
  (let* ((r (placement-rect p)) (dx (- x (car r))) (dy (- y (cadr r))))
    (define (shift b) (cons (+ dx (car b)) (cons (+ dy (cadr b)) (cddr b))))
    (if (and (zero? dx) (zero? dy)) p
        (translate-tree p shift #f))))

;; Nested keys and clips participate in scene-wide ordering and input.
;; Let the normal traversal handle them and any custom arrangers.
;; A recycled card's parent owns its scroll translation. Leave keyed
;; presence effects on the ordinary path, where the parent can animate.
(define (recyclable-card? obj)
  (not (or (property obj 'transition-enter) (property obj 'transition-exit)
           (property obj 'shared-element))))
(define (simple-card? root)
  (let visit ((obj root))
    (and (or (eq? obj root) (not (property obj 'key)))
         (not (property obj 'clip))
         (zero? (motion-duration (property obj 'transition-color 0)))
         (not (memq (flow-kind obj) '(custom responsive)))
         (every visit (flow-children obj)))))

;; Consecutive tiles often differ only in their label strings and icons.
;; Resolve the shared declarations once, then bind each new value to its
;; own child. Keep just the last plan for this grid layout. No closure or
;; measurement survives into the next frame.
(define (stack-placer w h measure-text on-arrange)
  (define previous #f)
  (define (compile-child child)
    (let* ((props (properties child)) (kind (flow-kind child))
           (label? (eq? kind 'text)))
      (and (null? (flow-children child)) (pair? props)
           (or (and label? (eq? (caar props) 'string))
               ;; Deferred icon sources need the regular painter to
               ;; resolve their size, tint and cached Panda texture.
               (and (eq? kind 'box) (eq? (caar props) 'texture)
                    (cdar props) (not (pair? (cdar props)))))
           (every (lambda (p) (memq (car p) '(align-self width height offset font-size color)))
                  (cdr props))
           (let ((style (cdr props)) (align (property child 'align-self))
                 (ws (property child 'width)) (hs (property child 'height))
                 (offset (property child 'offset '(0 0))) (em (property child 'font-size 16))
                 (last #f) (size #f) (last-width #f))
             (define (matches? next)
               (and (eq? kind (flow-kind next)) (null? (flow-children next))
                    (let ((ps (properties next)))
                      (and (pair? ps) (eq? style (cdr ps)) (eq? (caar props) (caar ps)) (cdar ps)))))
             (define (place next left top width height parent-align)
               (let* ((how (or align parent-align))
                      (stretch? (eq? how 'stretch))
                      (sx (or ws (if stretch? width 'fit)))
                      (sy (or hs (if stretch? height 'fit)))
                      (text (and label? (cdar (properties next))))
                      (pref
                        (if (and text (or (eq? sx 'fit) (eq? sy 'fit)))
                            (let ((available (resolve sx width width)))
                              (unless (and (equal? last text) (= last-width available))
                                (set! size (measure-text text em available))
                                (set! last text)
                                (set! last-width available))
                              size)
                            '(0 0)))
                      (cw (distance (max 0 (resolve sx width (car pref)))))
                      (ch (distance (max 0 (resolve sy height (cadr pref))))))
                 (on-arrange next)
                 (placed next (list (+ left (signed (+ (car offset) (axis-start how (- width cw)))))
                                    (+ top (signed (+ (cadr offset) (axis-start how (- height ch)))))
                                    cw ch) '())))
             (cons matches? place)))))
  (define (reuse-child part child)
    (if ((car part) child) part (compile-child child)))
  (lambda (flow x y stamp)
    (and (eq? 'stack (flow-kind flow)) (not (property flow 'clip))
         (zero? (motion-duration (property flow 'transition-color 0)))
         (let* ((kids (flow-children flow))
                (plan (if (and previous (= (length kids) (length previous)))
                          (map reuse-child previous kids)
                          (map compile-child kids))))
           (and (pair? plan) (every identity plan)
                (let* ((pad (inset flow)) (scroll (property flow 'scroll '(0 0)))
                       (left (- (+ x (cadddr pad)) (car scroll)))
                       (top (- (+ y (car pad)) (cadr scroll)))
                       (width (max 0 (- w (hpad pad)))) (height (max 0 (- h (vpad pad))))
                       (how (property flow 'align 'stretch)))
                  (set! previous plan)
                  (on-arrange flow)
                  ;; The grid prepended the key. Each leaf starts with
                  ;; its content. Only the immutable style tails are
                  ;; shared between cards with different IDs and values.
                  (placed (with-properties flow
                            (list (cons 'card-version stamp)
                                  (cons 'card-leaves
                                    (cons (cdr (properties flow))
                                          (map (lambda (k) (cdr (properties k))) kids)))))
                          (list x y w h)
                          (map (lambda (part k) ((cdr part) k left top width height how)) plan kids))))))))

(define (place-cards obj place x y w columns first end prior measure-text on-arrange)
  (let* ((g (property obj 'gap 0)) (ch (property obj 'item-height))
         (cw (/ (- w (* (- columns 1) g)) columns))
         (data (property obj 'data)) (identify (property obj 'identify))
         (render (property obj 'render)) (defaults (type-style obj))
         (version (property obj 'item-version))
         (stack-place (and version (stack-placer cw ch measure-text on-arrange)))
         (index (and prior (make-hash-table equal?))))
    (define (remember p)
      (hash-table-set! index (property (placement-object p) 'key) p))
    (define (place-item i)
      (let* ((item (if (vector? data) (vector-ref data i) i)) (id (identify item))
             (left (+ x (* (modulo i columns) (+ cw g))))
             (top (+ y (* (quotient i columns) (+ ch g))))
             ;; Wrap the version so #f is a valid value.
             (stamp (and version (list (version item))))
             (last (and index (hash-table-ref/default index id #f))))
        (if (and last (equal? stamp (property (placement-object last) 'card-version))
                 (= cw (caddr (placement-rect last))) (= ch (cadddr (placement-rect last))))
            (move-card last left top)
            (let ((card (render item)))
              (unless (and id (flow-object? card)) (error "invalid virtual item" i))
              (let* ((flow (cascade (with-properties card (list (cons 'key id))) defaults))
                     (retain? (and stamp (recyclable-card? flow))))
                (or (and retain? (not last) (stack-place flow left top stamp))
                    ;; A new version may only change paint. Let the
                    ;; ordinary geometry comparison reuse its children.
                    (let ((p (place flow left top cw ch last)))
                      (if (and retain? (simple-card? flow))
                          (placed (with-properties (placement-object p) (list (cons 'card-version stamp)))
                                  (placement-rect p) (placement-children p))
                          p))))))))
    ;; Newer versions take precedence when both windows contain a key.
    (when prior
      (when (cdr prior) (for-each remember (cdr prior)))
      (for-each remember (car prior)))
    (let ((result (map place-item (iota (- end first) first))))
      (when index (hash-table-clear! index))
      result)))

(define (place-scroll obj x y width height measure place resolver old measure-text on-arrange)
  (let* ((virtual? (eq? 'virtual-grid (flow-kind obj)))
         (across? (eq? 'horizontal (property obj 'scroll-direction)))
         (pad (inset obj)) (left (+ x (cadddr pad))) (top (+ y (car pad)))
         ;; Keep the gutter stable as filtering adds or removes the thumb.
         (bar? (not (eq? 'hidden (property obj 'scrollbar))))
         (w (max 0 (- width (hpad pad) (if (and bar? (not across?)) 14 0))))
         (h (max 0 (- height (vpad pad) (if (and bar? across?) 14 0))))
         (page (if across? w h))
         (child (and (not virtual?) (car (flow-children obj))))
         ;; Repainting a neighboring grid should not remeasure a static
         ;; sidebar. Reuse only at the same viewport size and direction.
         (prior-pane (and child old (eq? (flow-kind (placement-object old)) 'scroll-view)
                          (eq? across? (eq? 'horizontal (property (placement-object old) 'scroll-direction)))
                          (car (placement-children old))))
         (previous (and prior-pane (equal? (placement-rect prior-pane) (list left top w h))
                        (car (placement-children prior-pane))))
         (candidate (and previous (reuse child previous)))
         (retained (and candidate (not (procedure? candidate)) candidate))
         (g (property obj 'gap 0)) (minimum (property obj 'tracks))
         (count (and virtual? (let ((data (property obj (quote data)))) (if (vector? data) (vector-length data) data))))
         (columns (if (and virtual? minimum)
                      (max 1 (min count (exact (floor (/ (+ w g) (+ minimum g)))))) 1))
         (stride (and virtual? (+ (property obj 'item-height) g)))
         (total (if virtual?
                    (max 0 (- (* (exact (ceiling (/ count columns))) stride) g))
                    (if retained (+ page (property (placement-object old) 'scroll-limit))
                        ((if across? car cadr) (measure child w)))))
         (limit (max 0 (- total page)))
         (info (with-properties obj
                 (list (cons 'scroll-page page) (cons 'scroll-limit limit)
                       (cons 'scroll-columns columns) (cons 'scroll-count count)
                       (cons 'scroll-stride stride))))
         (pos (min limit (max 0 (if resolver (resolver info) (property obj 'scroll-position 0)))))
         (buffer (property obj 'overscan 1))
         (first (and virtual? (min count (* columns (max 0 (- (exact (floor (/ pos stride))) buffer))))))
         (end (and virtual? (if (or (zero? w) (zero? h)) first
                                (min count (* columns (+ (exact (ceiling (/ (+ pos h) stride))) buffer))))))
         (prior (and virtual? (previous-cards obj old)))
         (kids (if virtual?
                   (place-cards obj place left (- top pos) w columns first end prior measure-text on-arrange)
                   (list (cond
                           ((and retained (= pos (property (placement-object old) 'scroll-position))) retained)
                           (across? (place child (- left pos) top (+ page limit) h previous))
                           (else (place child left (- top pos) w (+ page limit) previous))))))
         (show? (and bar? (> limit 0) (> page 0)))
         (track (and show? (if across? (list left (+ top h 5) page 8)
                               (list (+ left w 5) top 8 page))))
         (size (and show? (min page (max 26 (/ (* page page) total)))))
         (start (and show? (* (/ pos limit) (- page size))))
         (thumb (and show? (if across? (list (+ left start) (cadr track) size 8)
                               (list (car track) (+ top start) 8 size)))))
    (placed (with-properties info
              (list (cons 'scroll-position pos) (cons 'scroll-track track)
                    (cons 'scroll-thumb thumb) (cons 'scroll-start first) (cons 'scroll-end end)
                    (cons card-history (and prior (car prior)))))
            (list x y width height)
            (cons (placed (box (clip #t)) (list left top w h) kids)
                  (if show?
                      (list (placed (box (background "#233847") (radius 4)) track '())
                            (placed (box (background "#90adbb") (radius 4)) thumb '()))
                      '())))))

;;> Navigate the whole vector, including rows with no current placements.
(define (grid-next-index grid index direction)
  (let* ((obj (placement-object grid)) (n (property obj 'scroll-count))
         (cols (property obj 'scroll-columns))
         (rows (max 1 (exact (floor (/ (+ (property obj 'scroll-page) (property obj 'gap 0))
                                        (property obj 'scroll-stride)))))))
    (and (> n 0)
         (max 0 (min (- n 1)
           (case direction
             ((home) 0) ((end) (- n 1))
             ((left) (- index 1)) ((right) (+ index 1))
             ((up) (- index cols)) ((down) (+ index cols))
             ((page-up) (- index (* cols rows))) ((page-down) (+ index (* cols rows)))
             (else (error "unknown grid direction" direction))))))))

;;> Reposition buffered content using the last arranged tree. Return #f
;;> if new cards or moving scissor rectangles require a new layout.
(define (scroll-within-layout tree resolve moved)
  (define valid? #t)
  (define (slide p obj kids pos)
    (let* ((across? (eq? 'horizontal (property obj 'scroll-direction)))
           (shift (- (property obj 'scroll-position) pos))
           (pane (car kids)) (thumb (property obj 'scroll-thumb))
           (page (property obj 'scroll-page)) (cols (property obj 'scroll-columns))
           (step (property obj 'scroll-stride))
           ;; Replenish in the direction of travel while half a row is
           ;; still buffered. A reversal can use the opposite edge at once.
           (lead (if (and step (property obj 'item-version)
                          (positive? (property obj 'overscan 1)))
                     (/ step 2) 0))
           (travel (if thumb (- page ((if across? caddr cadddr) thumb)) 0))
           (delta (if thumb (* travel (/ (- shift) (property obj 'scroll-limit))) 0)))
      (define (translate r offset)
        (cons (+ (car r) (if across? offset 0))
              (cons (+ (cadr r) (if across? 0 offset)) (cddr r))))
      (define (move-child child)
        (define (move r) (translate r shift))
        ;; Panda's scissor is in screen space, independent of the parent.
        (translate-tree child move (lambda () (set! valid? #f))))
      (cond
        ((and step (or (and (> shift 0) (positive? (property obj 'scroll-start))
                            (< (- pos lead) (* (quotient (property obj 'scroll-start) cols) step)))
                       (and (< shift 0) (< (property obj 'scroll-end) (property obj 'scroll-count))
                            (> (+ pos page lead) (* (quotient (property obj 'scroll-end) cols) step)))))
         (set! valid? #f) p)
        (else
          (let* ((rect (and thumb (translate thumb delta)))
                 (content (placed (placement-object pane) (placement-rect pane)
                                  (map move-child (placement-children pane)))))
            (moved obj shift delta)
            (placed (with-properties obj (list (cons 'scroll-position pos) (cons 'scroll-thumb rect)))
                    (placement-rect p)
                    (if thumb
                        (list content (cadr kids) (placed (placement-object (caddr kids)) rect '()))
                        (list content))))))))
  ;; A named walk lets pending moves and their card snapshots go as
  ;; soon as the caller commits or abandons this translation.
  (let visit ((p tree))
    (let* ((obj (placement-object p)) (kids (placement-children p))
           (pos (and (property obj 'scroll-limit) (resolve obj))))
      (and valid?
           (cond ((null? kids) p)
                 ((and pos (not (= pos (property obj 'scroll-position))))
                  (let ((result (slide p obj kids pos))) (and valid? result)))
                 (else
                   (when pos (moved obj 0 0))
                   (let ((next (map visit kids)))
                     (and valid? (if (every eq? kids next) p (placed obj (placement-rect p) next))))))))))
