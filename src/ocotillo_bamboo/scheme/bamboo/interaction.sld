;;> Connect an existing action map and pointer to a scene-owned focus scope.
(define-library (bamboo interaction)
  (export interaction (rename number-field number-field-behavior) minimum maximum step scrub precision integer-mode suffix select-all-on-focus parse-number format-number rounding on-delta
          control-display-text control-suffix control-scrub binding-value set-binding-value!
          (rename button button-behavior) (rename toggle toggle-behavior) (rename checkbox checkbox-behavior) (rename slider slider-behavior) slider-gesture (rename radio-group radio-group-behavior) (rename dropdown dropdown-behavior) (rename scroll-list scroll-list-behavior) (rename progress-bar progress-bar-behavior)
          (rename text-field text-field-behavior) (rename text-area text-area-behavior) placeholder max-length validate-text control-placeholder control-limit
          control-editing control-selection control-cursor control-preedit begin-text!
          control-text! control-compose! control-edit! control-text-event! set-control-keyboard! activate-text!
          set-control-clipboard! current-text-clipboard control-keyboard-active?
          bind-value value-binding control-id control-kind control-label control-value
          control-options control-range control-rows control-state? control-choice
          make-controls reconcile-controls! controls? control? navigation wrap-focus control-focus focus-control! control-popup control-hover control-pressed
          control-grid-move! control-command! control-pointer! set-control-enabled! cancel-controls!
          on-control-drop! control-bindings control-context connect-controls!
          control-command-filter control-pointer-filter pointer-bindings pointer-context attach-controls! set-control-group! detach-controls!
          desktop-text-event! copy-text! control-screen-keyboard)
  (import (scheme base) (ocotillo python) (only builtins hasattr)
          (only sys platform) (only importlib import-module) (srfi 177)
          (bamboo application) (bamboo scene) (bamboo private behavior) (bamboo ui) (bamboo actions)
          (bamboo overlays) (bamboo keyboard) (only (bamboo private live) track-input-view!))
  (begin
    ;; Resolve clipboard tools only on explicit copy/paste. No shell sees
    ;; the contents. Hosts can override both procedures on a group.
    (define fallback "")
    (define (transfer data)
      (guard (ex (else fallback))
        (let* ((run (attribute-ref (import-module "subprocess") 'run))
               (which (attribute-ref (import-module "shutil") 'which))
               (args (cond ((string=? platform "darwin")
                            (if data #("/usr/bin/pbcopy") #("/usr/bin/pbpaste")))
                           ((and (not (none? (which "wl-copy"))) (not (none? (which "wl-paste"))))
                            (if data #("wl-copy") #("wl-paste" "--no-newline")))
                           ((not (none? (which "xclip")))
                            (if data #("xclip" "-selection" "clipboard") #("xclip" "-selection" "clipboard" "-o")))
                           (else #f))))
          (cond ((not args) fallback)
                (data (call/kw run args (input (str data) encoding "utf-8" timeout 1 check #t)))
                (else (attribute-ref (call/kw run args
                        (capture_output #t encoding "utf-8" timeout 1 check #t)) 'stdout))))))
    (define desktop-clipboard
      (value-binding (lambda () (transfer #f)) (lambda (s) (set! fallback s) (transfer s))))
    ;;> Copy an explicit selection. Return false if no desktop tool is available.
    (define (copy-text! s)
      (unless (string? s) (error "expected clipboard text"))
      (set! fallback s)
      (not (eq? (transfer s) fallback)))
    (define (desktop-text-event! group event data)
      (parameterize ((current-text-clipboard desktop-clipboard))
        (control-text-event! group event data)))
    ;; Captured once per mount. Return true to consume a logical pointer event.
    (define control-command-filter (make-parameter #f))
    (define control-pointer-filter (make-parameter #f))
    (define pointer-bindings
      '((click (pointer-button mouse1)) (wheel-up (wheel up)) (wheel-down (wheel down))))
    (define pointer-context (cons 'pointer (map car pointer-bindings)))
    (define-record-type <input>
      (input actions back current keys stops view root keyboard filter-command) input?
      (filter-command command-filter)
      (keyboard control-screen-keyboard)
      (root input-root)
      (view input-view set-input-view!)
      (actions actions) (back back) (current current set-current!)
      (keys keys set-keys!) (stops stops set-stops!))
    (define (move-grid! channel direction)
      (let* ((group (current channel)) (view (input-view channel))
             (key (control-focus group))
             (index (control-grid-move! group (ui-layout view) direction)))
        (and index (begin (ui-reveal! view key index) #t))))
    ;;> Cancel holds in the old group while preserving its focus for return.
    (define (set-control-group! channel group)
      (define board (control-screen-keyboard channel))
      (define root (input-root channel))
      (define (intercept id)
        (or (screen-keyboard-command! board id)
            (and (not (and root (overlay-top root))) (command-filter channel)
                 ((command-filter channel) id))
            (and (eq? id 'accept) (eq? (action-device (actions channel)) 'gamepad)
                 (open-screen-keyboard! board (or (and root (overlay-controls root)) group)))
            (and root (overlay-command! root id))
            (and (memq id '(up down left right))
                 (move-grid! channel id))))
      (unless (stops channel) (error "control input closed"))
      (when (keys channel) ((keys channel)))
      (set-current! channel group)
      (ui-scroll-pointer! (input-view channel) 'cancel 0 0)
      (when root (set-input-view! channel (overlay-source root)))
      (set-keys! channel
        (connect-controls! group (actions channel) (back channel)
          (lambda (id) (ui-reveal! (input-view channel) id))
          intercept
          (lambda () (ui-layout (input-view channel))))))
    (define (detach-controls! channel)
      (when (stops channel)
        (close-screen-keyboard! (control-screen-keyboard channel))
        (ui-scroll-pointer! (input-view channel) 'cancel 0 0)
        (for-each (lambda (stop) (stop)) (stops channel))
        (set-stops! channel #f)
        (when (keys channel) ((keys channel)) (set-keys! channel #f))))
    ;;> The optional reader returns output pixels (x y) or #f outside.
    (define (attach-controls! app target group map1 back . reader)
      (define out (application-output app))
      (define root (and (overlay-root? target) target))
      (define view (if root (overlay-source root) target))
      (define board (make-screen-keyboard app map1))
      (define channel (input map1 back group #f '() view root board (control-command-filter)))
      (define pointer-filter (control-pointer-filter))
      (define previous #f)
      (define (subscribe! cancel) (set-stops! channel (cons cancel (stops channel))))
      (define (point)
        (if (pair? reader) ((car reader))
            (and (hasattr out "get_pointer")
                 (let ((p (call-method out 'get-pointer 0)))
                   (and (call-method p 'get-in-window)
                        (list (call-method p 'get-x) (call-method p 'get-y)))))))
      (define (deliver! event xy)
        (let* ((view (input-view channel)) (logical (and xy (apply ui-point view xy))))
          (unless (or (and (ui-development-handler view)
                           ((ui-development-handler view) event xy))
                      (apply screen-keyboard-pointer! board event (or xy '(-1 -1)))
                      (and root (apply overlay-pointer! root event (or xy '(-1 -1))))
                      (and pointer-filter
                           (apply pointer-filter event (ui-layout view) (or logical '(-1 -1))))
                      (and (not (control-popup (current channel)))
                           (or logical (eq? event 'cancel))
                           (apply ui-scroll-pointer! view event (or xy '(0 0)))))
            (control-pointer! (current channel) (ui-layout view) event
                              (if logical (car logical) -1) (if logical (cadr logical) -1)
                              (ui-text-metrics view)))))
      (define (motion! dt)
        (let ((xy (point)))
          (unless (equal? previous xy)
            (set! previous xy)
            (deliver! (if xy 'move 'cancel) xy))))
      (guard (reason (else (detach-controls! channel) (raise reason)))
        (set-control-group! channel group)
        (for-each
          (lambda (action direction)
            (when (action-defined? map1 action)
              (subscribe! (on-action! map1 action
                (lambda (phase value)
                  (when (and (memq phase '(press repeat))
                             (not (and root (overlay-top root))))
                    (move-grid! channel direction)))))))
          '(grid-home grid-end grid-page-up grid-page-down)
          '(home end page-up page-down))
        (when (action-defined? map1 'keyboard-page)
          (subscribe! (on-action! map1 'keyboard-page
            (lambda (phase value)
              (when (eq? phase 'press) (screen-keyboard-command! board 'page))))))
        (subscribe! (on-text-input! map1
          (lambda (event data)
            (desktop-text-event! (or (and root (overlay-controls root)) (current channel)) event data))))
        (when root
          (subscribe! (on-overlay-scope! root
            (lambda (event)
              (cancel-action-repeats! map1 '(up down left right))
              (when (eq? event 'open) (cancel-controls! (current channel)))))))
        (subscribe! (on-action! map1 'click
          (lambda (phase value)
            (case phase
              ((press) (deliver! 'down (point)))
              ((release) (let ((xy (point))) (deliver! (if xy 'up 'cancel) xy)))
              ((cancel) (deliver! 'cancel #f))))))
        (for-each (lambda (direction)
                    (subscribe! (on-action! map1 direction
                      (lambda (phase value) (when (eq? phase 'press) (deliver! direction (point)))))))
                  '(wheel-up wheel-down))
        (subscribe! (on-frame! app motion! "Control pointer"))
        (let ((release (track-input-view! app view)))
          (when release (subscribe! release)))
        (on-dispose! (application-scene app) (lambda () (detach-controls! channel)))
        channel))))
