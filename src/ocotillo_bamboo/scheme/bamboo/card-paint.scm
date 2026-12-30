;; A versioned card owns one keyed parent. Only anonymous draws underneath
;; that parent can be recycled. Keep them in paint order, so replacing a
;; card needs no path-address hashing for its individual surfaces and text.
(define-record-type <card-buffer>
  (card-buffer object parent base rect clip alpha order items) card-buffer?
  (object card-object) (parent card-parent) (base card-base) (clip card-clip)
  (rect card-rect) (alpha card-alpha) (order card-order) (items draws))

;; The layout shares an immutable flow object for each retained card. Match
;; by identity before lending any of the other buffers to incoming cards.
(define (card-buffers previous tree)
  (let ((live (make-hash-table eq?)) (pool '()))
    (unless (null? previous)
      (let visit ((p tree))
        (let ((obj (placement-object p)))
          (if (property obj 'card-version)
              (hash-table-set! live obj #f)
              (for-each visit (placement-children p)))))
      (for-each (lambda (slot)
                  (let ((obj (card-object slot)))
                    (if (hash-table-contains? live obj)
                        (hash-table-set! live obj slot)
                        (set! pool (cons slot pool)))))
                previous))
    (cons live pool)))

;; Stack labels can change width and move as their text changes. Icons
;; have no intrinsic size, so their rectangle follows their shared style.
(define (replacement-leaf old parent kind child label-rect)
  (let ((obj (placement-object child)) (r (placement-rect child))
        (path (path-of old)) (paint (paint-of old)))
    (and (eq? kind (flow-kind obj)) (> (caddr r) 0) (> (cadddr r) 0)
         (if (eq? kind 'text)
             (let ((size (caddr (model-of old))))
               (entry path parent (list 'text (property obj 'string) size (caddr r))
                      (cons (label-rect r size #f) (cdr paint)) #f))
             (entry path parent (list 'surface (property obj 'texture) #f #f) paint #f)))))

;; When another card occupies the same cell, keep its decorative draws
;; and material settings. Check every shared style and build the entire
;; draw list before staging any edits. Missing or hidden leaves and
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
