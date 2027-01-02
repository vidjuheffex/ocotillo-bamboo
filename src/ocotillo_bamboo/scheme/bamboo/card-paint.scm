;; A versioned card owns one keyed parent. Only anonymous draws underneath
;; that parent can be recycled. Keep them in paint order, so replacing a
;; card needs no path-address hashing for its individual surfaces and text.
(define-record-type <card-buffer>
  (card-buffer object parent base rect clip alpha order items) card-buffer?
  (object card-object) (parent card-parent) (base card-base) (clip card-clip)
  (rect card-rect) (alpha card-alpha) (order card-order) (items draws))

(define (card-address slot) (list 'key (property (card-object slot) 'key) 0))

;; The layout shares an immutable flow object for each retained card. Match
;; by identity before lending any of the other buffers to incoming cards.
(define (card-buffers previous tree nodes)
  (let ((live (make-hash-table eq?)) (pool '()) (visible '()))
    (unless (null? previous)
      (let visit ((p tree))
        (let ((obj (placement-object p)))
          (let ((s (property obj 'retained-scope)))
            (when s (set! visible (cons s visible))))
          (if (property obj 'card-version)
              (hash-table-set! live obj #f)
              (for-each visit (placement-children p)))))
      (for-each (lambda (slot)
                  (let* ((obj (card-object slot))
                         (item (lookup nodes (card-address slot)))
                         (s (and item (entry-scope item))))
                    ;; A hidden grid keeps its own row buffers. Lending them
                    ;; to another grid would move the draws out of the page.
                    (cond ((and s (scope-live? s) (not (memq s visible)))
                           (set-entry-batch! item slot))
                          ((hash-table-contains? live obj) (hash-table-set! live obj slot))
                          (else (set! pool (cons slot pool))))))
                previous))
    (cons live (list->vector pool))))

;; Slots are in ascending paint order. A moved or specially styled card
;; can leave a hole. Save skipped slots for later gaps. If the gap comes
;; first, borrow from the far end to keep the following cells aligned.
(define (make-slot-picker pool)
  (let ((first 0) (end (vector-length pool)) (skipped '()))
    (lambda (order)
      (let advance ()
        (when (and (< first end) (< (card-order (vector-ref pool first)) order))
          (set! skipped (cons (vector-ref pool first) skipped))
          (set! first (+ first 1))
          (advance)))
      (cond ((and (< first end) (= (card-order (vector-ref pool first)) order))
             (set! first (+ first 1)) (vector-ref pool (- first 1)))
            ((pair? skipped)
             (let ((slot (car skipped))) (set! skipped (cdr skipped)) slot))
            ((< first end) (set! end (- end 1)) (vector-ref pool end))
            (else #f)))))

;; Stack labels can change width and move as their text changes. Icons
;; have no intrinsic size, so their rectangle follows their shared style.
(define (replacement-leaf old parent kind child label-rect)
  (let ((obj (placement-object child)) (r (placement-rect child))
        (path (path-of old)) (paint (paint-of old)))
    (and (eq? kind (flow-kind obj)) (> (caddr r) 0) (> (cadddr r) 0)
         (if (eq? kind 'text)
             (let ((size (caddr (model-of old))))
               (entry path parent (list 'text (property obj 'string) size (caddr r) (font-key obj))
                      (cons (label-rect r size #f) (cdr paint)) #f))
             (entry path parent (list 'surface (property obj 'texture) #f #f) paint #f)))))

;; When another card occupies an equally sized cell, keep its decorative
;; draws in their original coordinates. Snap new labels in screen space,
;; then subtract the translation that the parent will supply.
(define (local-labels base rect label-rect)
  (let ((dx (- (car base) (car rect))) (dy (- (cadr base) (cadr rect))))
    (if (and (zero? dx) (zero? dy)) label-rect
        (lambda (bounds size bold?)
          (let ((r (label-rect bounds size bold?)))
            (cons (+ (car r) dx) (cons (+ (cadr r) dy) (cddr r))))))))

;; Check every shared style and build the entire draw list before
;; staging any edits. Missing or hidden leaves and
;; changes of kind fall back to ordinary painting.
(define (replacement-draws slot p id parent label-rect)
  (define before (property (card-object slot) 'card-leaves))
  (define after (property (placement-object p) 'card-leaves))
  (and before after (= (length before) (length after)) (every eq? before after)
       (let loop ((xs (draws slot)) (kids (placement-children p)) (out '()))
         (if (null? xs) (and (null? kids) (reverse out))
             (let* ((address (caar xs)) (kind (car address)) (old (cdar xs))
                    ;; Decorations sit directly under the key. Each leaf
                    ;; has a child index between the draw kind and key.
                    (root? (eq? (cadr address) 'key))
                    (next (if root?
                              (entry (path-of old) parent (model-of old) (paint-of old) #f)
                              (and (pair? kids)
                                   (replacement-leaf old parent kind (car kids) label-rect))))
                    (target (if root? id (cons (cadr address) id))))
               (and next (loop (cdr xs) (if root? kids (cdr kids))
                               (cons (cons (cons kind target) next) out))))))))

;; All paths change owner together. Save only the native state that may
;; change. The ordinary undo log still covers failure in a later card.
(define (replace-draws! previous next layer save-path! replace-label!)
  (for-each
    (lambda (a b)
      (let* ((old (cdr a)) (new (cdr b)) (path (path-of old))
             (model (model-of new)) (prior (model-of old))
             (label? (eq? (car model) 'text))
             (texture? (and (not label?) (not (eq? (cadr model) (cadr prior)))))
             (from (car (paint-of old))) (to (car (paint-of new)))
             (move? (and label? (not (and (= (car from) (car to)) (= (cadr from) (cadr to)))))))
        (save-path! path (parent-of old) texture? move?)
        (call-method path 'reparent-to (parent-of new))
        (when texture? (call-method path 'set-texture (cadr model)))
        (when (and label? (not (equal? model prior))) (replace-label! path prior model))
        (when move?
          (call-method path 'set-pos
            (screen-position layer (inexact (car to)) (inexact (- (cadr to))))))))
    previous next))

(define (reorder-card! items start save!)
  (let loop ((items items) (order start))
    (when (pair? items)
      (let* ((path (path-of (cdar items))) (state (call-method path 'get-state)))
        (save! (lambda () (call-method path 'set-state state)))
        (call-method path 'set-bin "fixed" order))
      (loop (cdr items) (+ order 1)))))
