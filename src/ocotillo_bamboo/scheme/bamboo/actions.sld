;; Input routing is independent of Panda and of the application's frame rate.
(define-library (bamboo actions)
  (export make-action-map action-map? set-active-contexts! action-down? action-value
          on-action! send-input! release-input! disconnect-input!
          capture-binding! binding-conflicts action-bindings replace-bindings!
          binding-overrides load-binding-overrides!)
  (import (scheme base) (scheme case-lambda) (only (scheme cxr) caddr)
          (only (srfi 1) filter find every any last drop-right delete-duplicates))
  (begin
    (define-record-type <actions>
      (new-map defaults contexts overlaps active overrides held listeners capture queue) action-map?
      (defaults defaults-of)
      (contexts contexts-of)
      (overlaps overlaps-of)
      (active active-of set-active!)
      (overrides overrides-of set-overrides!)
      (held held-of set-held!)
      (listeners listeners-of set-listeners!)
      (capture capture-of set-capture!)
      (queue queue-of set-queue!))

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
    (define (check-action m id)
      (unless (assq id (defaults-of m)) (error "unknown action" id)))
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
                           '() '() '() '() #f #f)))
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
    (define (on-action! m id proc)
      (check-action m id)
      (unless (procedure? proc) (error "expected action callback"))
      (let ((entry (cons id proc)))
        (set-listeners! m (append (listeners-of m) (list entry)))
        (lambda ()
          (set-cdr! entry #f)
          (set-listeners! m (filter (lambda (p) (not (eq? entry p))) (listeners-of m))))))

    ;; A listener can switch context during a press. Finish the press for
    ;; all subscribers before delivering the resulting cancellation.
    (define (publish! m held ending)
      (let ((old (held-of m)) (listeners (listeners-of m)))
        (define (deliver)
          (for-each
            (lambda (id)
              (let ((before (contribution old id)) (after (contribution held id)))
                (unless (= before after)
                  (let ((phase (cond ((zero? after) ending) ((zero? before) 'press) (else 'change))))
                    (for-each (lambda (entry)
                                (when (and (eq? id (car entry)) (cdr entry))
                                  ((cdr entry) phase after)))
                              listeners)))))
            (delete-duplicates
              (map (lambda (p) (cadr (route-of p)))
                   (filter (lambda (p) (pair? (route-of p))) (append old held))))))
        (set-held! m held)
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
              (lambda () (set-queue! m #f))))))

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
          (publish! m (cons (press (copy-data source) amount route) rest) 'release))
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
      (set-capture! m #f)
      (publish! m (map (lambda (p) (press (source-of p) (amount-of p) 'blocked)) (held-of m)) 'cancel))
    (define (disconnect-input! m device)
      (check-device device)
      (when (and (capture-of m) (eq? device (capture-device (capture-of m)))) (set-capture! m #f))
      (publish! m (filter (lambda (p) (not (eq? device (device-of (source-of p))))) (held-of m)) 'cancel))

    (define (edit-key row) (list (car row) (cadr row)))
    (define (commit! m changes reset?)
      (unless (and (list? changes)
                   (every (lambda (r)
                            (and (list? r) (>= (length r) 2) (assq (car r) (defaults-of m))
                                 (memq (cadr r) devices) (valid-bindings? (cddr r))
                                 (every (lambda (b) (eq? (cadr r) (device-of b))) (cddr r))))
                          changes)
                   (unique? (map edit-key changes)))
        (error "invalid binding edits"))
      (let* ((old (overrides-of m)) (keys (map edit-key changes))
             (next (append (if reset? '() (filter (lambda (e) (not (member (edit-key e) keys))) old))
                           (copy-data changes))))
        (validate-layout m next)
        (set-overrides! m next)
        (cancel-where! m
          (lambda (p)
            (let ((r (route-of p)))
              (and (pair? r)
                   (not (member (caddr r) (effective m next (cadr r) (device-of (source-of p)))))))))))

    ;;> Validate and apply a whole set of (action device binding ...) rows.
    (define (replace-bindings! m changes) (commit! m changes #f))
    (define (binding-overrides m)
      (cons 'bamboo-bindings (cons 1 (copy-data (overrides-of m)))))
    (define (load-binding-overrides! m data)
      (unless (and (list? data) (>= (length data) 2)
                   (eq? 'bamboo-bindings (car data)) (equal? 1 (cadr data)))
        (error "unsupported binding profile"))
      (commit! m (cddr data) #t))))
