;; Panda event paths are private to a map. A host may also feed the portable
;; (bamboo actions) library directly, including from browser callbacks.
(define-library (bamboo action-input)
  (export attach-action-input! panda-gamepad-reader navigation-gamepad)
  (import (scheme base) (only operator eq getitem) (scheme case-lambda) (only (srfi 1) filter every)
          (ocotillo python) (only importlib import-module) (only builtins id hasattr len)
          (bamboo actions) (bamboo application) (bamboo scene))
  (begin
    ;;> Read one Panda InputDevice. Entries pair caller-defined names with
    ;;> native ButtonHandles or InputDevice.Axis values.
    (define (panda-gamepad-reader device buttons axes dead-zone)
      (define (rows? xs)
        (and (list? xs) (every (lambda (r) (and (list? r) (= (length r) 2) (symbol? (car r)))) xs)))
      (unless (and (rows? buttons) (rows? axes) (real? dead-zone) (<= 0 dead-zone) (< dead-zone 1))
        (error "invalid controller inputs"))
      (let ((sources
              (append
                (map (lambda (b)
                       (let ((key (list 'gamepad-button (car b))) (handle (cadr b)))
                         (lambda () (list key (attribute-ref (call-method device 'find-button handle) 'pressed)))))
                     buttons)
                (map (lambda (a)
                       (let ((key (list 'gamepad-axis (car a))) (axis (cadr a)))
                         (lambda ()
                           (let ((v (attribute-ref (call-method device 'find-axis axis) 'value)))
                             (list key (if (<= (abs v) dead-zone) 0 (max -1 (min 1 v))))))))
                     axes))))
        (lambda () (and (attribute-ref device 'connected) (map (lambda (read!) (read!)) sources)))))

    ;; Resolve native classes on attachment so importing actions stays headless.
    (define-record-type <navigation-gamepad>
      (navigation-source discover) navigation-source? (discover discover-pad))
    (define (first-gamepad)
      (let* ((core (import-module "panda3d.core"))
             (manager (call-method (attribute-ref core 'InputDeviceManager) 'get-global-ptr))
             (classes (attribute-ref (attribute-ref core 'InputDevice) 'DeviceClass))
             (pads (call-method manager 'get-devices (attribute-ref classes 'gamepad))))
        (and (positive? (len pads)) (getitem pads 0))))
    ;;> Follow one gamepad across connections. Optional discovery returns a
    ;;> connected Panda InputDevice or #f when none is available.
    (define navigation-gamepad
      (case-lambda
        (() (navigation-source first-gamepad))
        ((discover)
         (unless (procedure? discover) (error "expected gamepad discovery procedure"))
         (navigation-source discover))))
    ;; This macOS Bluetooth layout has gaps in the HID button numbers.
    ;; Panda calls physical X face_y, Y lshoulder, and RB rstick. Check
    ;; the layout once per connection so other Xbox pads keep native names.
    (define (xbox-ble? device axes)
      (and (hasattr device "name")
           (equal? (attribute-ref device 'name) "Xbox Wireless Controller")
           (= (len (attribute-ref device 'buttons)) 20)
           (not (attribute-ref (call-method device 'find-axis (attribute-ref axes 'right_x)) 'known))))
    (define (xbox-buttons device)
      (define (sample id down?) (list (list 'gamepad-button id) down?))
      (lambda ()
        (and (attribute-ref device 'connected)
             (let ((buttons (attribute-ref device 'buttons)))
               (define (held? index) (attribute-ref (getitem buttons index) 'pressed))
               ;; The hat reports zero (up) at rest and the four cardinal
               ;; directions as consecutive pairs of hat bits.
               (let ((l (held? 16)) (r (held? 17)) (d (held? 18)) (u (held? 19)))
                 (list (sample 'south (held? 0)) (sample 'east (held? 1))
                       (sample 'west (held? 3)) (sample 'north (held? 4))
                       (sample 'lshoulder (held? 6)) (sample 'rshoulder (held? 7))
                       (sample 'start (held? 11))
                       (sample 'up (and u r)) (sample 'right (and r d))
                       (sample 'down (and d l)) (sample 'left (and l u))))))))
    (define (navigation-reader device m focused?)
      (let* ((core (import-module "panda3d.core"))
             (button (attribute-ref core 'GamepadButton))
             (axes (attribute-ref (attribute-ref core 'InputDevice) 'Axis))
             (x (attribute-ref axes 'left_x)) (y (attribute-ref axes 'left_y))
             (buttons
               (if (xbox-ble? device axes)
                   (xbox-buttons device)
                   (panda-gamepad-reader device
                     (map (lambda (name handle) (list name (call-method button handle)))
                          '(south east north west rshoulder lshoulder start up down left right)
                          '(face-a face-b face-y face-x rshoulder lshoulder start dpad-up dpad-down dpad-left dpad-right))
                     '() 0))))
        (define (axis code)
          (max -1 (min 1 (attribute-ref (call-method device 'find-axis code) 'value))))
        (lambda ()
          (and (attribute-ref device 'connected)
               (begin
                 (call-method device 'poll)
                 (let ((samples (buttons)))
                   (when (and samples (focused?)) (send-stick! m (axis x) (axis y)))
                   samples))))))

    (define (source name raw?)
      (cond (raw? (list 'physical-key (string->symbol name)))
            ((call-method name 'startswith "mouse") (list 'pointer-button (string->symbol name)))
            ((call-method name 'startswith "wheel_")
             (list 'wheel (string->symbol (substring name 6 (string-length name)))))
            (else (list 'key (string->symbol name)))))

    (define attached '())
    (define attach-action-input!
      (case-lambda
        ((app m) (attach-action-input! app m #f))
        ((app m requested)
         (unless (and (action-map? m) (not (memq m attached))
                      (or (not requested) (procedure? requested) (navigation-source? requested)))
           (error "expected unattached action map and optional gamepad reader"))
         (let* ((scene (application-scene app)) (output (application-output app))
                (host (application-host app)) (devices (attribute-ref host 'buttonThrowers))
                (owner ((attribute-ref (import-module "direct.showbase.DirectObject") 'DirectObject)))
                (prefix (string-append "bamboo-actions-" (number->string (id owner)) "-"))
                (navigation? (navigation-source? requested)) (scan? navigation?) (device #f)
                (reader (and (procedure? requested) requested))
                (path #f) (cancel #f) (live? #t) (focused? #t) (previous #f) (blocked '()))
           (define (stop)
             (when live?
               (set! live? #f)
               (set! attached (filter (lambda (other) (not (eq? other m))) attached))
               (when cancel (cancel))
               (call-method owner 'ignore-all)
               (when path (call-method path 'remove-node))
               (for-each (lambda (d) (disconnect-input! m d)) '(keyboard pointer gamepad))))
           (define (connect! node setter suffix raw? down?)
             (let ((event (str (string-append prefix suffix))))
               (call-method node setter event)
               (call-method owner 'accept event
                 (lambda (name)
                   (when (and live? (or focused? (not down?)))
                     (send-input! m (source name raw?) down?))))))
           (define (lost-window win)
             (when (and (eq win output) (hasattr win "get_properties"))
               (set! focused? (call-method (call-method win 'get-properties) 'get-foreground))
               (unless focused? (release-input! m))))
           (define (text-event! node setter kind)
             (let ((event (str (string-append prefix (symbol->string kind)))))
               (call-method node setter event)
               (call-method owner 'accept event
                 (lambda (value)
                   (when (and live? focused?)
                     (send-text! m kind (if (eq? kind 'repeat-key) (string->symbol value) value)))))))
           (define (neutral? value) (or (eq? #f value) (and (number? value) (zero? value))))
           ;; Defer discovery until the next frame. A burst of device events
           ;; costs one scan and never evicts a controller that's still here.
           (define (lost-pad!)
             (when navigation?
               (set! reader #f) (set! device #f) (set! scan? #t))
             (when previous (disconnect-input! m 'gamepad))
             (set! previous #f) (set! blocked '()))
           (define (scan!)
             (set! scan? #f)
             (set! device ((discover-pad requested)))
             (when device
               (set! reader (navigation-reader device m (lambda () (and live? focused?))))))
           ;; Require neutral on initial attachment, reconnection and refocus.
           (define (poll)
             (let ((samples (reader)))
               (cond
                 ((not live?) #f)
                 ((not samples) (lost-pad!))
                 (else
                  (for-each
                    (lambda (sample)
                      (let* ((key (car sample)) (value (cadr sample)) (old (and previous (assoc key previous))))
                        (cond
                          ((neutral? value)
                           (when (pair? blocked)
                             (set! blocked (filter (lambda (k) (not (equal? key k))) blocked)))
                           (when (and old (not (neutral? (cadr old)))) (send-input! m key value)))
                          ((member key blocked) #f)
                          ((or (not old) (not focused?))
                           (set! blocked (cons key blocked)))
                          ((not (equal? value (cadr old)))
                           (send-input! m key value)))))
                    samples)
                  (set! previous samples)))))
           (guard (e (else (stop) (raise e)))
             (unless (or (none? devices) (zero? (vector-length devices)))
               (let* ((watcher (call-method (vector-ref devices 0) 'get-parent))
                      (node ((attribute-ref (import-module "panda3d.core") 'ButtonThrower) "Bamboo action input")))
                 (call-method node 'set-specific-flag #f)
                 (connect! node 'set-button-down-event "down" #f #t)
                 (connect! node 'set-button-up-event "up" #f #f)
                 (connect! node 'set-raw-button-down-event "raw-down" #t #t)
                 (connect! node 'set-raw-button-up-event "raw-up" #t #f)
                 (text-event! node 'set-keystroke-event 'text)
                 (text-event! node 'set-candidate-event 'preedit)
                 (text-event! node 'set-button-repeat-event 'repeat-key)
                 (set! path (call-method watcher 'attach-new-node node))))
             (call-method owner 'accept "window-event" lost-window)
             (when navigation?
               (call-method owner 'accept "connect-device"
                 (lambda (new) (unless device (set! scan? #t))))
               (call-method owner 'accept "disconnect-device"
                 (lambda (gone) (when (and device (eq device gone)) (lost-pad!)))))
             ;; Sample releases before advancing any repeat timers.
             (set! cancel (on-frame! app
               (lambda (dt)
                 (when scan? (scan!))
                 (when reader (poll))
                 (when live? (advance-actions! m dt)))
               "Action input"))
             (set! attached (cons m attached))
             (on-dispose! scene stop)
             stop)))))))
