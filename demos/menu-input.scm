;; This game has no text fields. Reserve both shoulders for the pack.
(define navigation-keys (filter (lambda (b) (not (eq? (car b) 'keyboard-page))) control-bindings))
(define shortcuts
  '((pack (key i) (gamepad-button north)) (pause (key p) (gamepad-button start))
    (earlier (key q) (gamepad-button lshoulder)) (later (key e) (gamepad-button rshoulder))))
;; Walking takes priority over focus navigation. Leaving its context
;; cancels held directions before the next menu receives input.
(define movement
  '((west (key a) (key arrow_left) (gamepad-button left) (gamepad-button stick-left))
    (east (key d) (key arrow_right) (gamepad-button right) (gamepad-button stick-right))
    (north (key w) (key arrow_up) (gamepad-button up) (gamepad-button stick-up))
    (south (key s) (key arrow_down) (gamepad-button down) (gamepad-button stick-down))))
(define (make-menu-actions)
  (make-action-map (append navigation-keys pointer-bindings shortcuts movement)
                   (list (cons 'ui (map car navigation-keys)) pointer-context
                         (cons 'walking (map car movement))
                         (cons 'shortcuts (map car shortcuts)))))

;; The first alternative is editable. Keep the other alternatives for
;; travel and leave menu actions entirely outside the editor.
(define (editable? id device)
  (or (assq id shortcuts) (and (eq? device 'keyboard) (assq id movement))))
(define (assignable? device gesture)
  (define code (cadr gesture))
  (and (= (length gesture) 2)
       (case device
         ((keyboard)
          (and (eq? (car gesture) 'key)
               (or (memq code '(f1 f2 f3 f4 f5 f6 f7 f8 f9 f10 f11 f12
                                home end page_up page_down insert delete))
                   (let ((name (symbol->string code)))
                     (and (= 1 (string-length name))
                          (let ((c (string-ref name 0)))
                            (or (char<=? #\a c #\z) (char<=? #\0 c #\9))))))))
         ((gamepad)
          (and (eq? (car gesture) 'gamepad-button)
               (memq code '(north west lshoulder rshoulder start))))
         (else #f))))
(define (primary inputs id device) (car (action-bindings inputs id device)))

;; An old or hand-edited profile must obey the same rules as a capture.
;; Stage the entire layout, including swaps, before checking conflicts
;; across walking, menu and shortcut contexts.
(define (restore-controls! inputs data)
  (define trial (make-menu-actions))
  (load-binding-overrides! trial data)
  (for-each
    (lambda (row)
      (let ((id (car row)) (device (cadr row)) (xs (cddr row)))
        (unless (and (editable? id device) (pair? xs) (assignable? device (car xs))
                     (equal? (cdr xs) (cdr (default-action-bindings trial id device)))
                     (null? (binding-conflicts trial id (car xs))))
          (error "unsafe control preference" row))))
    (cddr data))
  (load-binding-overrides! inputs data))
