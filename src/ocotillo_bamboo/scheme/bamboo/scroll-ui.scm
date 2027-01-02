;; One state per mounted viewport. The pending destination includes wheel
;; pulses received before the next frame, so nested views can pass on the
;; exact remainder even while the visible content is still catching up.
(define-record-type <scroll-state>
  (scroll-state position goal smooth index scope) scroll-state?
  (scope scroll-scope)
  (position position) (goal goal set-goal!) (smooth smooth? set-smooth!)
  (index reveal-index set-reveal-index!))

(define (bounded obj n) (max 0 (min (property obj 'scroll-limit) n)))
(define (bring-into-view current start size page)
  (cond ((or (< start current) (> size page)) start)
        ((> (+ start size) (+ current page)) (- (+ start size) page))
        (else current)))

;; Stage the new table alongside paint. A failed build must not discard a
;; pending scroll or a previous viewport whose replacement didn't mount.
(define (scroll-resolver ui next dt moving!)
  (lambda (obj)
    (let* ((id (property obj 'key)) (scope (property obj 'scroll-scope))
           (last (lookup (scrolls ui) id))
           (prior (and last (eq? scope (scroll-scope last)) last))
           (count (property obj 'scroll-count))
           (index (and prior count (reveal-index prior) (< (reveal-index prior) count)
                       (reveal-index prior)))
           (old (bounded obj (or (and prior (position prior)) (and scope (saved-offset scope id))
                                 (property obj 'scroll-position 0))))
           (dest (bounded obj
                   (cond (index
                           (bring-into-view old
                             (* (quotient index (property obj 'scroll-columns))
                                (property obj 'scroll-stride))
                             (property obj 'item-height) (property obj 'scroll-page)))
                         (prior (goal prior))
                         (else old))))
           (diff (if (and prior (ui-motion? ui) (smooth? prior)) (* (- old dest) (exp (* -19. dt))) 0))
           (active? (> (abs diff) .25))
           (pos (if active? (+ dest diff) dest)))
      (when (lookup next id) (error "duplicate viewport key" id))
      (when active? (moving!))
      (hash-table-set! next id (scroll-state pos dest active? index scope))
      pos)))

(define (request-scroll! ui state dest smooth index)
  (set-goal! state dest)
  (set-smooth! state smooth)
  (set-reveal-index! state index)
  (set-gliding! ui #t)
  #t)

;;> Jump to a logical offset on the next layout. Return #f for an absent view.
(define (ui-scroll! ui id offset)
  (unless (and (real? offset) (finite? offset)) (error "invalid scroll position"))
  (let ((state (lookup (scrolls ui) id)))
    (and state (request-scroll! ui state offset #f #f))))

(define (across? obj) (eq? 'horizontal (property obj 'scroll-direction)))
(define (axis-position obj rect) (if (across? obj) (car rect) (cadr rect)))
(define (axis-extent obj rect) (if (across? obj) (caddr rect) (cadddr rect)))

;; Reveal inside out. Each adjustment translates the target rectangle
;; before its parent decides whether any more scrolling is necessary.
(define (reveal-control! ui id)
  (let visit ((p (target ui)))
    (and p
      (let* ((obj (placement-object p)) (state (lookup (scrolls ui) (property obj 'key))))
        (if (equal? id (property obj 'key)) (placement-rect p)
            (let loop ((kids (placement-children p)))
              (and (pair? kids)
                (let ((r (visit (car kids))))
                  (cond ((not r) (loop (cdr kids)))
                        ((not state) r)
                        (else
                          (let* ((before (position state))
                                 (start (- (+ before (axis-position obj r))
                                           (axis-position obj (placement-rect (car kids)))))
                                 (after (bounded obj (bring-into-view before start (axis-extent obj r)
                                                       (property obj 'scroll-page))))
                                 (shift (- before after)))
                            (unless (= after (goal state)) (ui-scroll! ui (property obj 'key) after))
                            (list (+ (car r) (if (across? obj) shift 0))
                                  (+ (cadr r) (if (across? obj) 0 shift))
                                  (caddr r) (cadddr r)))))))))))))

;;> Reveal a mounted control by key, or keep a zero-based virtual item
;;> visible across resizing until the next explicit scroll.
(define (ui-reveal! ui id . item)
  (if (null? item)
      (and id (positive? (hash-table-size (scrolls ui))) (reveal-control! ui id) #t)
      (let ((state (lookup (scrolls ui) id)) (i (car item)))
        (unless (and (null? (cdr item)) (exact-integer? i) (>= i 0))
          (error "invalid virtual item index"))
        (and state (request-scroll! ui state (position state) #f i)))))

(define (views-at ui xy)
  (if (and xy (positive? (hash-table-size (scrolls ui))))
      (filter (lambda (obj) (property obj 'scroll-limit))
              (map placement-object (or (apply hit-path (ui-layout ui) xy) '())))
      '()))

;;> Route a signed logical distance at an output-pixel point. Positive
;;> distances move toward the end. A fractional delta is never quantized.
(define (ui-scroll-by! ui x y delta)
  (unless (and (real? delta) (finite? delta)) (error "invalid scroll distance"))
  (let loop ((views (views-at ui (ui-point ui x y))) (left delta))
    (if (or (null? views) (zero? left)) (not (= left delta))
        (let* ((obj (car views)) (state (lookup (scrolls ui) (property obj 'key)))
               (start (bounded obj (goal state))) (end (bounded obj (+ start left))))
          (unless (= start end) (request-scroll! ui state end #t #f))
          (loop (cdr views) (- left (- end start)))))))

(define (inside? r xy)
  (and r (<= (car r) (car xy)) (< (car xy) (+ (car r) (caddr r)))
       (<= (cadr r) (cadr xy)) (< (cadr xy) (+ (cadr r) (cadddr r)))))

(define (bar-down! ui xy)
  (let ((obj (find (lambda (o) (inside? (property o 'scroll-track) xy)) (views-at ui xy))))
    (and obj
      (let* ((id (property obj 'key)) (thumb (property obj 'scroll-thumb))
             (pos (property obj 'scroll-position)) (offset (- (axis-position obj xy) (axis-position obj thumb))))
        (if (inside? thumb xy)
            (begin (set-grab! ui (cons id offset)) (ui-scroll! ui id pos))
            (ui-scroll! ui id (+ pos (* (if (< offset 0) -1 1) (property obj 'scroll-page)))))))))

(define (bar-drag! ui xy)
  (let* ((id (car (grab ui))) (obj (placement-object (find-placement (ui-layout ui) id)))
         (track (property obj 'scroll-track)) (thumb (property obj 'scroll-thumb))
         (travel (and track (- (axis-extent obj track) (axis-extent obj thumb)))))
    (when (and travel (> travel 0))
      (ui-scroll! ui id (* (property obj 'scroll-limit)
                          (/ (- (axis-position obj xy) (axis-position obj track) (cdr (grab ui))) travel))))
    #t))

;;> Consume a wheel pulse or scrollbar gesture. Pass unconsumed events on
;;> to regular controls. A captured drag continues beyond the track.
(define (ui-scroll-pointer! ui event x y)
  (case event
    ((wheel-up wheel-down) (ui-scroll-by! ui x y (if (eq? event 'wheel-up) -64 64)))
    ((down) (bar-down! ui (ui-point ui x y)))
    ((move) (and (grab ui) (bar-drag! ui (ui-point ui x y))))
    ((up cancel)
     (and (grab ui)
          (begin (when (eq? event 'up) (bar-drag! ui (ui-point ui x y)))
                 (set-grab! ui #f) #t)))
    (else #f)))

;; Stage all translations before moving anything. If one view ran out of
;; buffered rows, the frame falls back to the normal tracked layout.
(define (slide-scroll! ui dt metrics watch-window! apply-window! cache face)
  (define baseline-next #f)
  (define changes '())
  (define fallback? face)
  ;; Only lend a buffer whose unique keyed parent is still mounted.
  (define (prepare obj replenish)
    (let ((result (watch-window! (property obj 'key) replenish)))
      (when result
        (when face (set! fallback? #f))
        (for-each
          (lambda (old new)
            (let* ((slot (find (lambda (c) (eq? (card-object c) (placement-object old))) (cards ui)))
                   (entry (and slot (lookup (nodes ui) (card-address slot)))))
              (if (and entry (eq? (path-of entry) (card-parent slot))
                       (or face (not (ui-node ui (property (placement-object new) 'key)))))
                  (set! changes (cons (cons slot new) changes))
                  (set! fallback? #t))))
          (cadr result) (caddr result)))
      (unless result (set! fallback? #t))
      (and result (car result))))
  (define next (table))
  (define moving? #f)
  (define edits '())
  (define (move obj shift delta)
    (define (queue kind amount)
      (let ((entry (lookup (nodes ui) (list kind (property obj 'key)))))
        (when entry
          (set! edits
            (cons (lambda ()
                    (call-method (path-of entry) 'set-pos
                      (if (across? obj) (screen-position (layer-of ui) (inexact amount) 0.)
                          (screen-position (layer-of ui) 0. (inexact (- amount))))))
                  edits)))))
    (queue 'content shift)
    (queue 'thumb delta))
  (let ((tree (scroll-within-layout (baseline ui)
                (scroll-resolver ui next dt (lambda () (set! moving? #t))) move
                metrics prepare cache (lambda (base) (set! baseline-next base)) call-native face)))
    (if (or fallback? (not tree))
        (begin (hash-table-clear! next) #f)
        (begin
          (when (pair? changes) (apply-window! changes))
          (when (or face (pair? changes)) (set-cdr! cache baseline-next))
          (for-each (lambda (edit!) (edit!)) edits)
          (set-tree! ui tree)
          (hash-table-clear! (scrolls ui))
          (set-scrolls! ui next)
          (set-gliding! ui moving?)
          #t))))
