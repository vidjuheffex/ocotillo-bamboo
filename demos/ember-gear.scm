;; The catalog is SXML so the same nodes drive game rules and STX templates.
;; The @ list holds attributes. The final string is the name shown on the
;; card. The art attribute indexes the texture list in ember-art.scm from
;; zero, so two items can share artwork without sharing an equipment ID.
(define catalog
  '(relics
    (item (@ (id "sword") (slot "weapon") (art "0") (atk "3") (def "1") (agi "0")) "Dawnsteel")
    (item (@ (id "bow")   (slot "weapon") (art "1") (atk "2") (def "0") (agi "3")) "Willow bow")
    (item (@ (id "ember") (slot "mantle") (art "2") (atk "0") (def "2") (agi "2")) "Ember cape")
    (item (@ (id "frost") (slot "mantle") (art "3") (atk "0") (def "4") (agi "0")) "Frost cloak")
    (item (@ (id "jade")  (slot "charm")  (art "4") (atk "1") (def "2") (agi "0")) "Jade heart")
    (item (@ (id "sun")   (slot "charm")  (art "5") (atk "2") (def "0") (agi "2")) "Sun shard")))

;; Compile the path once. (relics catalog) returns all direct item children.
;; The inventory template uses this same selector on the prepared document.
;; Convert string IDs to symbols at the boundary so buttons and game rules
;; agree on keys such as 'bow and 'weapon.
(define relics (sxpath '(item)))
(define (id n) (string->symbol (sxml:attr n 'id)))
(define (relic key) (find (lambda (n) (eq? (id n) key)) (relics catalog)))
(define (slot key) (string->symbol (sxml:attr (relic key) 'slot)))

;; gear holds item IDs in any order. To draw a particular slot, worn
;; searches by slot name and returns #f when the slot is empty.
(define starter '(sword ember jade))
(define targets '(8 7 9))
(define (worn gear where) (find (lambda (k) (eq? (slot k) where)) gear))

;; Every stat list follows the order attack, defense, agility. fold starts
;; with Pip's base stats (4 3 4). For each equipped ID, sxml:num-attr reads
;; three numbers and map adds them to the running totals, column by column.
;; With the starting gear the result is (8 8 6).
(define (totals gear)
  (fold (lambda (k acc)
          (let ((n (relic k)))
            (map + acc (map (lambda (attr) (sxml:num-attr n attr)) '(atk def agi)))))
        '(4 3 4) gear))

;; Return a new list so a preview can try an action without changing gear.
;; A wrong slot leaves the list alone. Otherwise keep every other slot,
;; then add the requested item unless we just removed that very item.
(define (equip gear key where)
  (if (not (eq? where (slot key))) gear
      (let ((others (filter (lambda (k) (not (eq? (slot k) where))) gear)))
        (if (memq key gear) others (cons key others)))))

;; Swapping Dawnsteel (3 1 0) for the Willow bow (2 0 3) gives (7 7 9).
;; Subtract the current totals (8 8 6) to get the preview (-1 -1 +3).
;; Both the tooltip and the meters use this result.
(define (comparison gear key)
  (map - (totals (equip gear key (slot key))) (totals gear)))

;; Compare each stat to its own target. Extra attack cannot make up for
;; missing agility. One #f in the list means Pip still needs different gear.
(define (ready? gear)
  (let ((v (map >= (totals gear) targets))) (not (memq #f v))))
