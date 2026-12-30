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

(define (reorder-card! items start save!)
  (let loop ((items items) (order start))
    (when (pair? items)
      (let* ((path (path-of (cdar items))) (state (call-method path 'get-state)))
        (save! (lambda () (call-method path 'set-state state)))
        (call-method path 'set-bin "fixed" order))
      (loop (cdr items) (+ order 1)))))
