;; Include after ember-gear.scm. Each save is an immutable checkpoint
;; and loadout. Only confirming a choice replaces an entry in the vector.
(define-record-type <journey>
  (journey stage kit) journey?
  (stage stage) (kit kit))
(define (new-journey) (journey 0 starter))
(define (starting-saves)
  (vector (new-journey) (journey 1 '(bow ember jade)) #f))
(define places '#("Pinewatch" "Silver Ford" "Cinder Peak" "Beacon lit"))
(define (place-name save) (vector-ref places (stage save)))
(define (kit-items tab)
  (filter (lambda (k) (or (eq? tab 'all) (eq? tab (slot k))))
          (map id (relics catalog))))
(define (wear save k)
  (if (memq k (kit save)) save
      (journey (stage save) (equip (kit save) k (slot k)))))

;; Each crossing checks a different stat from the comparison panel.
;; The final checkpoint is safe to revisit through Continue.
(define stats '("Attack" "Defense" "Agility"))
(define requirements '#((1 8) (2 9) (0 8)))
(define (finished? save) (= (stage save) (vector-length requirements)))
(define (requirement save) (vector-ref requirements (stage save)))
(define (can-travel? save)
  (and (not (finished? save))
       (let ((req (requirement save)))
         (>= (list-ref (totals (kit save)) (car req)) (cadr req)))))
(define (travel save)
  (if (can-travel? save) (journey (+ (stage save) 1) (kit save)) save))

;; Bell Island is a separate short journey. Its checkpoints are a sealed
;; chest, a recovered bow and a ringing bell. Leave the trail saves alone.
(define (island-items save tab)
  (filter (lambda (k) (or (memq k starter) (and (positive? (stage save)) (eq? k 'bow))))
          (kit-items tab)))
(define (nearby? x y center)
  (< (+ (square (- x center)) (square y)) 3.24))
(define (interact save x y)
  (cond ((and (zero? (stage save)) (nearby? x y -4.)) (journey 1 (kit save)))
        ((and (= 1 (stage save)) (memq 'bow (kit save)) (nearby? x y 4.))
         (journey 3 (kit save)))
        (else save)))
(define (walk x y dx dy dt)
  ;; Limit the catch-up distance after a long frame. Slide along shores
  ;; and the sides of the chest and bell instead of tunneling through.
  (define step (/ (* 5. (min .1 dt)) (max 1. (sqrt (+ (square dx) (square dy))))))
  (define (blocked? u v) (and (< (abs (- (abs u) 4.)) .89) (< (abs v) .72)))
  (let* ((u (max -6. (min 6. (+ x (* dx step)))))
         (v (max -2.6 (min 2.6 (+ y (* dy step)))))
         (a (if (blocked? u y) x u)))
    (list a (if (blocked? a v) y v))))
