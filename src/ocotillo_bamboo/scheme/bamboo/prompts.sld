;;> Binding-aware layout flows for keyboard, mouse and gamepad hints.
(define-library (bamboo prompts)
  (export action-prompt action-label prompt-binding binding-label binding-prompt)
  (import (scheme base) (scheme char) (scheme cxr) (only (srfi 152) string-join)
          (bamboo actions) (bamboo layout) (bamboo theme))
  (begin
    ;; Mouse and keyboard share a desktop. A controller-only player should
    ;; never be told to use a key when there is no controller binding.
    ;;> Choose the first binding for the current device, or #f if absent.
    (define (prompt-binding inputs id)
      (define (first device)
        (let ((xs (action-bindings inputs id device))) (and (pair? xs) (car xs))))
      (case (action-device inputs)
        ((gamepad) (first 'gamepad))
        ((pointer) (or (first 'pointer) (first 'keyboard)))
        (else (or (first 'keyboard) (first 'pointer)))))
    (define (name code)
      (case code
        ((escape) "Esc") ((control lcontrol rcontrol) "Ctrl") ((meta lmeta rmeta) "Meta")
        ((arrow_up) "Up") ((arrow_down) "Down") ((arrow_left) "Left") ((arrow_right) "Right")
        ((page_up) "PgUp") ((page_down) "PgDn")
        (else
         (let ((s (symbol->string code)))
           (if (<= (string-length s) 2) (string-upcase s)
               (string-append (string-upcase (substring s 0 1))
                              (substring s 1 (string-length s))))))))
    ;;> Format one action binding as a plain text shortcut.
    (define (binding-label b)
      (case (car b)
        ((chord) (string-join (map binding-label (cdr b)) " + "))
        ((key physical-key) (name (cadr b)))
        ((pointer-button)
         (case (cadr b) ((mouse1) "LMB") ((mouse2) "MMB") ((mouse3) "RMB") (else (name (cadr b)))))
        ((wheel) (string-append "Wheel " (name (cadr b))))
        ((gamepad-axis) (string-append (name (cadr b)) " " (symbol->string (caddr b))))
        ((gamepad-button)
         (case (cadr b)
           ((up down left right) (string-append "D-pad " (name (cadr b))))
           ((stick-up) "LS Up") ((stick-down) "LS Down")
           ((stick-left) "LS Left") ((stick-right) "LS Right")
           ((rshoulder) "RB") ((lshoulder) "LB")
           (else (name (cadr b)))))
        (else (error "unknown binding" b))))
    ;;> Return the current shortcut as text, or #f if absent.
    (define (action-label inputs id)
      (let ((b (prompt-binding inputs id))) (and b (binding-label b))))
    ;; Highlight a physical position instead of assuming a particular
    ;; manufacturer's face button lettering.
    (define (face-button which accent muted)
      (define (dot side x y)
        (let ((d (if (eq? side which) 9 5)))
          (box (@ (style (width d) (height d) (offset x y) (radius (/ d 2))
               (background (if (eq? side which) accent muted)))))))
      (stack (@ (style (width 26) (height 26) (align 'center)))
        (dot 'north 0 -8) (dot 'south 0 8) (dot 'east 8 0) (dot 'west -8 0)))
    ;;> Build the hint inside a mounted view to follow device and binding edits.
    (define (action-prompt inputs id caption . palette)
      (apply binding-prompt (prompt-binding inputs id) caption palette))
    ;;> Render a specific binding without consulting the active device.
    ;;> Like action-prompt, an absent binding produces no flow.
    (define (binding-prompt b caption . palette)
      (define theme (if (pair? palette) (car palette) (widget-theme)))
      (define font (caddr (widget-metrics theme '())))
      (define inset (horizontal-spacing 3/2 theme))
      (define (t role) (theme-color theme role))
      (define (resolve name) (widget-resolved-style theme 'binding-prompt name '()))
      (and b
        (row (@ (style (align 'center) (gap inset) (height (max 26 (+ font 12))) (resolve 'root)))
          (if (and (eq? (car b) 'gamepad-button) (memq (cadr b) '(north south east west)))
              (face-button (cadr b) (t 'accent) (t 'hover))
              (row (@ (style (height (+ font 9)) (min-width (+ font 9)) (padding 0 inset) (align 'center) (justify 'center)
                   (background (t 'well)) (radius 5) (resolve 'keycap)))
                (text (binding-label b) (@ (style (text-baseline 'center)
                    (font-size (max 1 (- font 1))) (color (t 'accent)) (resolve 'key-label))))))
          (text caption (@ (style (text-baseline 'center) (font-size font) (color (t 'ink)) (resolve 'label)))))))))
