;; Input routing is independent of Panda and of the application's frame rate.
(define-library (bamboo actions)
  (export make-action-map action-map? action-defined? set-active-contexts! action-down? action-value
          action-device send-stick! set-stick-thresholds!
          on-action! send-input! release-input! disconnect-input! on-text-input! send-text!
          action-repeat! action-repeat? cancel-action-repeats! advance-actions!
          repeat-delay repeat-interval accelerate-to
          capture-binding! binding-capture? binding-conflicts action-bindings default-action-bindings
          replace-bindings! swap-bindings! reset-bindings!
          binding-overrides load-binding-overrides!)
  (import (scheme base) (only (scheme process-context) get-environment-variable)
          (srfi 211 syntax-case) (scheme case-lambda) (scheme inexact) (only (scheme cxr) caddr)
          (only (reactive) define-reactive batch current-history)
          (only (srfi 1) filter find every any last drop-right delete-duplicates))
  (begin
    (define-record-type <actions>
      (new-map defaults contexts overlaps active overrides held listeners capture queue repeats text device stick) action-map?
      (device device-cell) (stick stick-of)
      (text text-handlers set-text-handlers!)
      (defaults defaults-of)
      (contexts contexts-of)
      (overlaps overlaps-of)
      (active active-of set-active!)
      (overrides override-cell)
      (held held-of set-held!)
      (listeners listeners-of set-listeners!)
      (capture capture-of set-capture!)
      (queue queue-of set-queue!)
      (repeats repeats-of set-repeats!))

    ;; Prompts read live bindings and device changes without adding input
    ;; events to the application's undo history.
    (define (input-cell initial)
      (parameterize ((current-history #f))
        (define-reactive state initial)
        (case-lambda (() state) ((next) (set! state next)))))
    (define (overrides-of m) ((override-cell m)))
    ;;> Return the last device used for an action, capture or text entry.
    (define (action-device m) ((device-cell m)))
    (define (use-device! m device)
      (unless (eq? (action-device m) device) ((device-cell m) device)))

    ;; A navigation stick emits digital edges independent of the D-pad.
    ;; Samples arrive in pairs so a diagonal never publishes two presses.
    (define-record-type <stick>
      (stick engage release margin direction) stick?
      (engage engage set-engage!) (release release set-release!)
      (margin margin set-margin!) (direction direction set-direction!))
    ;;> Set the engage threshold, release threshold and margin for a turn.
    (define (set-stick-thresholds! m enter leave advantage)
      (unless (and (real? enter) (real? leave) (real? advantage)
                   (<= 0 leave) (< leave enter) (<= enter 1) (<= 0 advantage 1))
        (error "expected 0 <= release < engage <= 1 and a turn margin in [0,1]"))
      (let ((s (stick-of m)))
        (set-engage! s enter) (set-release! s leave) (set-margin! s advantage)))
    ;;> Sample both normalized axes together. Positive Y points up.
    (define (send-stick! m x y)
      (unless (and (real? x) (real? y) (<= -1 x 1) (<= -1 y 1))
        (error "expected normalized stick axes" x y))
      (let* ((s (stick-of m)) (old (direction s)) (size (max (abs x) (abs y)))
             (strength (case old ((stick-right) x) ((stick-left) (- x))
                         ((stick-up) y) ((stick-down) (- y)) (else 0)))
             (next (cond ((<= size (release s)) #f)
                         ((eq? old 'blocked) 'blocked)
                         ((and (> strength (release s))
                               (or (< size (engage s)) (<= (- size strength) (margin s)))) old)
                         ((< size (engage s)) #f)
                         ((> (abs x) (abs y)) (if (> x 0) 'stick-right 'stick-left))
                         (else (if (> y 0) 'stick-up 'stick-down)))))
        (unless (eq? old next)
          (set-direction! s next)
          (when (and old (not (eq? old 'blocked)))
            (send-input! m (list 'gamepad-button old) #f))
          (when (and next (eq? next (direction s)))
            (send-input! m (list 'gamepad-button next) #t)))))

    ;; A source remains down even if its route is canceled. Only its own
    ;; release can rearm it. This prevents a held key from reaching a new page.
    (define-record-type <press>
      (press source amount route) press?
      (source source-of)
      (amount amount-of)
      (route route-of))

    (define devices '(keyboard pointer gamepad))
    (define (device-of b)
      (case (car b)
        ((key physical-key) 'keyboard)
        ((pointer-button wheel) 'pointer)
        ((gamepad-button gamepad-axis) 'gamepad)
        ((chord) (device-of (last b)))))
    (define (check-device d)
      (unless (memq d devices) (error "unknown input device" d)))
    ;;> Test whether a map declares an action, even if currently unbound.
    (define (action-defined? m id) (and (assq id (defaults-of m)) #t))
    (define (check-action m id)
      (unless (action-defined? m id) (error "unknown action" id)))
    (define (unique? xs) (equal? xs (delete-duplicates xs)))
    (define (copy-data x)
      (if (pair? x) (cons (copy-data (car x)) (copy-data (cdr x))) x))
    (define (pair-of-symbols? x)
      (and (list? x) (= 2 (length x)) (every symbol? x)))
    (define (button? b)
      (and (pair-of-symbols? b) (memq (car b) '(key physical-key pointer-button gamepad-button))))
    (define (binding? b)
      (and (list? b) (pair? b)
           (case (car b)
             ((gamepad-axis) (and (= 3 (length b)) (symbol? (cadr b)) (memq (caddr b) '(+ -))))
             ((wheel) (and (pair-of-symbols? b) (memq (cadr b) '(up down left right))))
             ((chord) (and (>= (length b) 3) (every button? (cdr b)) (unique? (cdr b))
                           (every (lambda (key) (eq? (device-of key) (device-of (last b)))) (cdr b))))
             (else (button? b)))))
    (define (trigger b) (if (eq? (car b) 'chord) (last b) b))
    (define (modifiers b) (if (eq? (car b) 'chord) (drop-right (cdr b) 1) '()))
    (define (same-binding? a b)
      (and (equal? (trigger a) (trigger b)) (= (length a) (length b))
           (every (lambda (k) (member k (modifiers b))) (modifiers a))))
    (define (valid-bindings? xs)
      (and (every binding? xs) (equal? xs (delete-duplicates xs same-binding?))))

    (define (effective m edits id device)
      (let ((row (find (lambda (e) (and (eq? id (car e)) (eq? device (cadr e)))) edits)))
        (if row (cddr row)
            (filter (lambda (b) (eq? device (device-of b))) (cdr (assq id (defaults-of m)))))))

    ;;> Return the current alternatives for one action and device family.
    (define (action-bindings m id device)
      (check-action m id) (check-device device)
      (copy-data (effective m (overrides-of m) id device)))
    ;;> Return the declared alternatives, ignoring player overrides.
    (define (default-action-bindings m id device)
      (check-action m id) (check-device device)
      (copy-data (effective m '() id device)))

    (define (coexist? m a b)
      (or (eq? a b) (not (overlaps-of m))
          (any (lambda (pair) (and (memq a pair) (memq b pair))) (overlaps-of m))))
    (define (share-context? m a b)
      (any (lambda (left)
             (and (memq a (cdr left))
                  (any (lambda (right)
                         (and (memq b (cdr right)) (coexist? m (car left) (car right))))
                       (contexts-of m))))
           (contexts-of m)))

    ;;> Report other actions using this gesture in potentially simultaneous contexts.
    (define (binding-conflicts m id candidate)
      (check-action m id)
      (unless (binding? candidate) (error "invalid candidate"))
      (filter (lambda (other)
                (and (not (eq? id other)) (share-context? m id other)
                     (any (lambda (b) (same-binding? candidate b))
                          (effective m (overrides-of m) other (device-of candidate)))))
              (map car (defaults-of m))))

    (define (validate-layout m edits)
      (for-each
        (lambda (context)
          (for-each
            (lambda (device)
              (let ((all (apply append (map (lambda (id) (effective m edits id device)) (cdr context)))))
                (unless (valid-bindings? all) (error "ambiguous context bindings" (car context) device))))
            devices))
        (contexts-of m)))

    ;;> Accept application-defined defaults, contexts and optional pairs of
    ;;> contexts allowed to coexist. Initially no context receives input.
    (define make-action-map
      (case-lambda
        (() (make-action-map '() '()))
        ((defaults contexts) (make-action-map defaults contexts #f))
        ((defaults contexts overlaps)
         (define (rows? xs)
           (and (list? xs) (every (lambda (r) (and (list? r) (pair? r) (symbol? (car r)))) xs)
                (unique? (map car xs))))
         (unless (and (rows? defaults) (rows? contexts)
                      (every (lambda (r) (valid-bindings? (cdr r))) defaults)
                      (every (lambda (c) (and (unique? (cdr c))
                                         (every (lambda (id) (assq id defaults)) (cdr c)))) contexts)
                      (or (not overlaps)
                          (and (list? overlaps)
                               (every (lambda (p) (and (pair-of-symbols? p) (unique? p)
                                                  (every (lambda (id) (assq id contexts)) p))) overlaps))))
           (error "invalid action map"))
         (let ((m (new-map (copy-data defaults) (copy-data contexts) (copy-data overlaps)
                           '() (input-cell '()) '() '() #f #f '() '()
                           (input-cell 'keyboard) (stick .55 .35 .15 'blocked))))
           (validate-layout m '())
           m))))

    ;; Routes are (context action binding). Captured and unmatched sources
    ;; have no route, but still suppress key repeat until release.
    (define (contribution held id)
      (let loop ((rest held) (best 0))
        (if (null? rest) best
            (let ((r (route-of (car rest))))
              (loop (cdr rest)
                    (if (and (pair? r) (eq? (cadr r) id))
                        (max best (amount-of (car rest))) best))))))
    (define (action-value m id)
      (check-action m id)
      (contribution (held-of m) id))
    (define (action-down? m id) (positive? (action-value m id)))

    ;;> Receive (phase value) synchronously. Return an idempotent unsubscribe procedure.
    (define (register-action! m id proc)
      (check-action m id)
      (unless (procedure? proc) (error "expected action callback"))
      (let ((entry (cons id proc)))
        (set-listeners! m (append (listeners-of m) (list entry)))
        (lambda ()
          (set-cdr! entry #f)
          (set-listeners! m (filter (lambda (p) (not (eq? entry p))) (listeners-of m))))))

    ;; A listener can switch context during a press or repeat. Finish
    ;; notifying subscribers before delivering the resulting cancellation.
    (define (enqueue! m deliver)
      (if (queue-of m)
          (set-queue! m (append (queue-of m) (list deliver)))
          (dynamic-wind
            (lambda () (set-queue! m (list deliver)))
            (lambda ()
              (let loop ()
                (when (pair? (queue-of m))
                  (let ((next (car (queue-of m))))
                    (set-queue! m (cdr (queue-of m)))
                    (next)
                    (loop)))))
            (lambda () (set-queue! m #f)))))
    (define (notify! listeners id phase amount)
      (for-each (lambda (entry)
                  (when (and (eq? id (car entry)) (cdr entry))
                    ((cdr entry) phase amount)))
                listeners))

    ;; One clock per set of mutually exclusive actions. A fresh direction
    ;; takes over immediately, even while another key is still down.
    (define-record-type <repeat>
      (repeater ids delay interval ramp active elapsed due) repeater?
      (ids repeat-ids) (delay initial-delay) (interval cadence) (ramp ramp)
      (active repeating set-repeating!) (elapsed elapsed set-elapsed!) (due due set-due!))
    (define (repeat-delay seconds) (list 'delay seconds))
    (define (repeat-interval seconds) (list 'interval seconds))
    (define (accelerate-to seconds duration) (list 'ramp seconds duration))
    (define (policy m id)
      (find (lambda (r) (memq id (repeat-ids r))) (repeats-of m)))
    (define (action-repeat? m id) (check-action m id) (and (policy m id) #t))
    ;;> Arm future presses. Return a procedure that removes this policy.
    (define (action-repeat! m ids . options)
      (define (seconds? x) (and (real? x) (finite? x) (> x 0)))
      (define (option? x)
        (and (list? x) (pair? x)
             (case (car x)
               ((delay interval) (= (length x) 2))
               ((ramp) (= (length x) 3))
               (else #f))
             (every seconds? (cdr x))))
      (unless (and (list? ids) (pair? ids) (unique? ids)
                   (every (lambda (id) (not (action-repeat? m id))) ids)
                   (every option? options) (unique? (map car options)))
        (error "expected distinct actions and repeat options" ids options))
      (let* ((delay (cadr (or (assq 'delay options) (repeat-delay .35))))
             (interval (cadr (or (assq 'interval options) (repeat-interval .12))))
             (ramp (assq 'ramp options))
             (r (repeater (copy-data ids) delay interval (copy-data ramp) #f 0 0)))
        (when (and ramp (> (cadr ramp) interval)) (error "repeat interval would increase"))
        (set-repeats! m (cons r (repeats-of m)))
        (lambda ()
          (set-repeating! r #f)
          (set-repeats! m (filter (lambda (entry) (not (eq? entry r))) (repeats-of m))))))
    ;;> Keep physical input down across a scope change, but require a fresh press.
    (define (cancel-action-repeats! m ids)
      (for-each (lambda (r) (when (memq (repeating r) ids) (set-repeating! r #f)))
                (repeats-of m)))
    (define (track! r id phase)
      (cond ((eq? phase 'press)
             (set-repeating! r id) (set-elapsed! r 0) (set-due! r (initial-delay r)))
            ((and (eq? id (repeating r)) (memq phase '(release cancel)))
             (set-repeating! r #f))))
    (define (interval-at r time)
      (let ((a (ramp r)) (base (cadence r)))
        (if a (+ base (* (- (cadr a) base)
                         (min 1 (/ (- time (initial-delay r)) (caddr a)))))
            base)))
    (define (tick! m r dt)
      (let ((id (repeating r)))
        (when id
          (let ((now (+ dt (elapsed r))) (deadline (due r)))
            (set-elapsed! r now)
            (when (>= (+ now 1e-10) deadline)
              ;; Keep fractional frame time, but drop missed ticks after a stall.
              (let* ((step (interval-at r deadline)) (next (+ deadline step))
                     (amount (contribution (held-of m) id)) (listeners (listeners-of m)))
                (set-due! r (if (<= next now) (+ now step) next))
                (when (positive? amount)
                  (enqueue! m (lambda () (notify! listeners id 'repeat amount))))))))))
    (define (advance-actions! m dt)
      (unless (and (real? dt) (finite? dt) (>= dt 0)) (error "invalid action time" dt))
      (when (and (positive? dt) (pair? (repeats-of m)))
        (for-each (lambda (r) (tick! m r dt)) (repeats-of m))))

    (define (publish! m held ending)
      (let ((old (held-of m)) (listeners (listeners-of m)))
        (define (deliver)
          (for-each
            (lambda (id)
              (let ((before (contribution old id)) (after (contribution held id)))
                (unless (= before after)
                  (let ((phase (cond ((zero? after) ending) ((zero? before) 'press) (else 'change))))
                    (let ((r (policy m id))) (when r (track! r id phase)))
                    (notify! listeners id phase after)))))
            (delete-duplicates
              (map (lambda (p) (cadr (route-of p)))
                   (filter (lambda (p) (pair? (route-of p))) (append old held))))))
        (set-held! m held)
        (enqueue! m deliver)))

    (define (cancel-where! m match?)
      (publish! m
        (map (lambda (p)
               (if (and (route-of p) (match? p)) (press (source-of p) (amount-of p) #f) p))
             (held-of m)) 'cancel))

    ;;> Enable contexts highest first. A (modal name) entry covers later entries.
    (define (set-active-contexts! m ordered)
      (define (name entry)
        (cond ((symbol? entry) entry)
              ((and (pair-of-symbols? entry) (eq? (car entry) 'modal)) (cadr entry))
              (else (error "invalid context" entry))))
      (unless (list? ordered) (error "expected context list"))
      (let ((ids (map name ordered)))
        (unless (and (unique? ids)
                     (every (lambda (id) (and (assq id (contexts-of m))
                                             (every (lambda (other) (coexist? m id other)) ids))) ids))
          (error "unknown, duplicate or incompatible contexts"))
        (let loop ((entries ordered) (active '()))
          (cond ((and (pair? entries) (symbol? (car entries)))
                 (loop (cdr entries) (cons (car entries) active)))
                (else
                 (set-active! m (reverse (if (null? entries) active (cons (name (car entries)) active))))
                 (cancel-where! m (lambda (p)
                                    (let ((r (route-of p)))
                                      (and (pair? r) (not (memq (car r) (active-of m))))))))))))

    (define (held-source m source)
      (find (lambda (p) (equal? (source-of p) source)) (held-of m)))
    ;;> The newest active text receiver has first refusal on keyboard input.
    (define (on-text-input! m handler)
      (unless (procedure? handler) (error "expected text event handler"))
      (let ((entry (lambda (event data) (handler event data))))
        (set-text-handlers! m (cons entry (text-handlers m)))
        (lambda ()
          (set-text-handlers! m (filter (lambda (h) (not (eq? h entry))) (text-handlers m))))))
    (define (deliver-text! m event data)
      (any (lambda (handle) (handle event data)) (text-handlers m)))
    (define (modifier? m names)
      (any (lambda (name) (and (held-source m (list 'key name)) #t)) names))
    (define (shortcut? m)
      (modifier? m '(control lcontrol rcontrol meta lmeta rmeta command)))
    (define (key-event! m event key)
      (deliver-text! m event (list key (modifier? m '(shift lshift rshift)) (shortcut? m))))
    (define (send-text! m event data)
      (case event
        ((text preedit)
         (unless (string? data) (error "expected text string"))
         (and (pair? (text-handlers m))
              (or (eq? event 'preedit)
                  (and (not (shortcut? m)) (positive? (string-length data))
                       (or (> (string-length data) 1)
                           (let ((code (char->integer (string-ref data 0))))
                             (and (>= code 32) (not (= code 127)))))))
              (deliver-text! m event data)
              (begin (use-device! m 'keyboard) #t)))
        ((repeat-key) (key-event! m event data))
        (else (error "unknown text input event" event))))
    (define (modifier-down? m key)
      (let ((p (held-source m key))) (and p (not (memq (route-of p) '(blocked captured))))))
    (define (choose-route m source)
      (let loop ((rest (active-of m)))
        (and (pair? rest)
             (let ((winner #f) (score -1) (context (car rest)))
               (for-each
                 (lambda (id)
                   (for-each
                     (lambda (b)
                       (when (and (equal? source (trigger b))
                                  (> (length (modifiers b)) score)
                                  (every (lambda (k) (modifier-down? m k)) (modifiers b)))
                         (set! score (length (modifiers b)))
                         (set! winner (list context id b))))
                     (effective m (overrides-of m) id (device-of source))))
                 (cdr (assq context (contexts-of m))))
               (or winner (loop (cdr rest)))))))

    (define-record-type <capture>
      (capture device kind proc threshold mods token) capture?
      (device capture-device) (kind capture-kind) (proc receive)
      (threshold capture-threshold) (mods capture-modifiers) (token capture-token))

    ;;> Check whether a capture still awaits input, including after focus loss.
    (define (binding-capture? m) (and (capture-of m) #t))
    ;; Capture is exclusive for a device. Already-held inputs must return to
    ;; neutral. An optional modifier list lets the UI collect a chord.
    (define capture-binding!
      (case-lambda
        ((m device proc) (capture-binding! m device proc .5))
        ((m device proc threshold) (capture-binding! m device proc threshold '()))
        ((m selector proc threshold modifiers)
         (let* ((kind (and (memq selector '(key physical-key)) selector))
                (device (if kind 'keyboard selector)))
           (check-device device)
           (unless (and (procedure? proc) (real? threshold) (< 0 threshold) (<= threshold 1)
                        (list? modifiers) (unique? modifiers)
                        (every (lambda (k) (and (button? k) (eq? (device-of k) device))) modifiers))
             (error "invalid capture"))
           (when (capture-of m) (error "capture already in progress"))
           (let ((request (capture device kind proc threshold (copy-data modifiers) (vector 'pending))))
             (set-capture! m request)
             (lambda () (when (eq? (capture-of m) request) (set-capture! m #f))))))))

    (define (release-source! m source)
      (when (held-source m source)
        (publish! m
          (map (lambda (p)
                 (let ((r (route-of p)))
                   (if (and (pair? r) (member source (modifiers (caddr r))))
                       (press (source-of p) (amount-of p) #f) p)))
               (filter (lambda (p) (not (equal? source (source-of p)))) (held-of m)))
          'release)))

    (define (down! m source amount)
      (let* ((old (held-source m source)) (request (capture-of m))
             (capturing? (and request (eq? (capture-device request) (device-of source))))
             (rest (if old (filter (lambda (p) (not (eq? old p))) (held-of m)) (held-of m))))
        (define (keep! route)
          (define held (cons (press (copy-data source) amount route) rest))
          (if (or (eq? route 'captured)
                  (and (pair? route)
                       (or (not (eq? (car source) 'gamepad-axis))
                           (and (>= amount .5) (or (not old) (< (amount-of old) .5))))))
              (batch (use-device! m (device-of source)) (publish! m held 'release))
              (publish! m held 'release)))
        (cond
          ((and old (not (and capturing? (eq? (route-of old) (capture-token request)))))
           (unless (= amount (amount-of old)) (keep! (route-of old))))
          (capturing?
           (let ((mods (capture-modifiers request)) (kind (capture-kind request)))
             (cond ((and kind (not (eq? (car source) kind))) (keep! 'blocked))
                   ((< amount (capture-threshold request)) (keep! (capture-token request)))
                   ((and (pair? mods) (or (not (button? source)) (member source mods)
                                         (not (every (lambda (k) (modifier-down? m k)) mods))))
                    (keep! #f))
                   (else
                    (set-capture! m #f)
                    (keep! 'captured)
                    ((receive request)
                     (copy-data (if (null? mods) source (cons 'chord (append mods (list source))))))))))
          ((and (pair? (text-handlers m))
                (case (car source)
                  ((key) (key-event! m 'key (cadr source)))
                  ((physical-key) (deliver-text! m 'raw (cadr source)))
                  (else #f)))
           (use-device! m 'keyboard)
           (keep! 'blocked))
          ;; Some keyboards report the raw and translated key in either
          ;; order. Keep the second stream out of play until key-up.
          ((and (eq? 'keyboard (device-of source))
                (any (lambda (p)
                       (and (eq? 'captured (route-of p))
                            (eq? 'keyboard (device-of (source-of p)))
                            (not (eq? (car source) (car (source-of p))))))
                     (held-of m)))
           (keep! 'blocked))
          (else (keep! (choose-route m source))))))

    ;;> Deliver a digital edge, a wheel pulse or a signed axis sample.
    (define (send-input! m control value)
      (unless (pair-of-symbols? control) (error "expected source kind and code" control))
      (case (car control)
        ((gamepad-axis)
         (unless (and (real? value) (<= -1 value 1)) (error "invalid axis sample"))
         (let ((pos (append control '(+))) (neg (append control '(-))))
           (when (<= value 0) (release-source! m pos))
           (when (>= value 0) (release-source! m neg))
           (unless (zero? value) (down! m (if (positive? value) pos neg) (abs value)))))
        (else
         (unless (and (binding? control) (boolean? value)) (error "invalid digital sample"))
         (if value (down! m control 1) (release-source! m control))
         (when (eq? (car control) 'wheel) (release-source! m control)))))

    ;;> Stop all contributions on focus loss. A held source stays blocked until up.
    (define (release-input! m)
      (deliver-text! m 'blur #f)
      (set-capture! m #f)
      (let* ((old (direction (stick-of m)))
             (button (and old (not (eq? old 'blocked)) (list 'gamepad-button old))))
        (set-direction! (stick-of m) 'blocked)
        ;; The stick's own neutral latch replaces its synthetic held button.
        (publish! m (map (lambda (p) (press (source-of p) (amount-of p) 'blocked))
                         (filter (lambda (p) (not (equal? (source-of p) button)))
                                 (held-of m))) 'cancel)))
    (define (disconnect-input! m device)
      (check-device device)
      (when (and (capture-of m) (eq? device (capture-device (capture-of m)))) (set-capture! m #f))
      (batch
        (when (eq? device 'gamepad) (set-direction! (stick-of m) 'blocked))
        (when (eq? device (action-device m)) (use-device! m 'keyboard))
        (publish! m (filter (lambda (p) (not (eq? device (device-of (source-of p))))) (held-of m)) 'cancel)))

    (define (edit-key row) (list (car row) (cadr row)))
    (define (commit! m changes mode)
      (unless (and (list? changes)
                   (every (lambda (r)
                            (and (list? r) (>= (length r) 2) (assq (car r) (defaults-of m))
                                 (memq (cadr r) devices) (valid-bindings? (cddr r))
                                 (every (lambda (b) (eq? (cadr r) (device-of b))) (cddr r))))
                          changes)
                   (unique? (map edit-key changes)))
        (error "invalid binding edits"))
      ;; Explicit replacements can pin today's defaults. A swap back
      ;; to the original controls should inherit future defaults again.
      (let* ((keys (map edit-key changes))
             (keep (if (eq? mode 'load) '()
                       (filter (lambda (e) (not (member (edit-key e) keys))) (overrides-of m))))
             (edits (if (eq? mode 'swap)
                        (filter (lambda (e)
                                  (not (equal? (cddr e) (effective m '() (car e) (cadr e)))))
                                changes)
                        changes))
             (next (append keep (copy-data edits))))
        (validate-layout m next)
        (batch
          ((override-cell m) next)
          (cancel-where! m
            (lambda (p)
              (let ((r (route-of p)))
                (and (pair? r)
                     (not (member (caddr r) (effective m next (cadr r) (device-of (source-of p))))))))))))

    ;;> Validate and apply a whole set of (action device binding ...) rows.
    (define (replace-bindings! m changes) (commit! m changes 'replace))
    ;;> Exchange two current gestures on one device without moving any
    ;;> other alternatives. Reject stale selections before either edit.
    (define (swap-bindings! m a first b second)
      (define (exchange id old new)
        (let* ((device (device-of old)) (xs (action-bindings m id device)))
          (unless (member old xs same-binding?) (error "binding no longer assigned" id old))
          (cons id (cons device (map (lambda (x) (if (same-binding? x old) new x)) xs)))))
      (unless (and (not (eq? a b)) (binding? first) (binding? second)
                   (eq? (device-of first) (device-of second)))
        (error "expected two actions and two bindings on one device"))
      (commit! m (list (exchange a first second) (exchange b second first)) 'swap))

    ;;> Drop one action/device override or restore the entire map.
    (define reset-bindings!
      (case-lambda
        ((m) (commit! m '() 'load))
        ((m id device)
         (check-action m id) (check-device device)
         (commit! m (filter (lambda (row) (not (and (eq? id (car row)) (eq? device (cadr row)))))
                            (overrides-of m)) 'load))))
    (define (binding-overrides m)
      (cons 'bamboo-bindings (cons 1 (copy-data (overrides-of m)))))
    (define (load-binding-overrides! m data)
      (unless (and (list? data) (>= (length data) 2)
                   (eq? 'bamboo-bindings (car data)) (equal? 1 (cadr data)))
        (error "unsupported binding profile"))
      (commit! m (cddr data) 'load))

    ;; Keep procedural syntax last so it does not split the compiler’s definition batch.
    ;; Only direct identifiers can be read again without repeating effects.
    (define-syntax on-action!
      (lambda (form)
        (syntax-case form ()
          ((_ inputs action handler)
           (identifier? #'handler)
           #'(register-action! inputs action
               (if (and (equal? (get-environment-variable "BAMBOO_DEV") "1")
                        (procedure? handler))
                   (lambda (phase value) (handler phase value))
                   handler)))
          ((_ args ...) #'(register-action! args ...))
          (_ #'register-action!))))))
