(define-library (bamboo diagnostics)
  (export enable-diagnostics! diagnostics-mode diagnostics-show! diagnostics-hide!
          diagnostics-toggle! diagnostics-add! diagnostics-region)
  (import (scheme base) (scheme case-lambda) (only (scheme cxr) caddr) (only (srfi 1) filter)
          (ocotillo python) (only importlib import-module) (only builtins str)
          (only sys platform) (bamboo application) (bamboo scene) (bamboo input) (bamboo screen))
  (begin
    (define-record-type <overlay>
      (overlay app layer path text mode cancel metrics) overlay?
      (app owner set-owner!) (layer layer-of) (path path-of) (text text-of)
      (mode diagnostics-mode set-mode!) (cancel cancel-of set-cancel!)
      (metrics providers set-providers!))

    ;;> The native display region lets the caller choose the overlay draw order.
    (define (diagnostics-region hud) (screen-layer-region (layer-of hud)))

    (define (core name) (attribute-ref (import-module "panda3d.core") name))
    (define (font-path)
      (if (string=? platform "emscripten")
          "LexendDeca.ttf"
          (let ((files (attribute-ref (import-module "importlib.resources") 'files)))
            (str (call-method (files "ocotillo_bamboo") 'joinpath "fonts" "LexendDeca.ttf")))))

    (define (make-label app font)
      (let* ((type (core 'TextNode))
             (text (type "bamboo-diagnostics"))
             (face (call-method (attribute-ref (application-host app) 'loader) 'load-font font)))
        (call-method text 'set-font face)
        (call-method text 'set-align (attribute-ref type 'ARight))
        (call-method text 'set-shadow 0.06 0.06)
        (call-method text 'set-shadow-color 0.0 0.0 0.0 0.9)
        (let* ((layer (make-screen-layer app 100))
               (path (call-method (screen-anchor layer 'top-right) 'attach-new-node text)))
          (call-method path 'set-scale .0225)
          (call-method path 'set-pos (screen-position layer -.02 -.0325))
          (overlay app layer path text 'hidden #f '()))))

    ;;> Register a detailed-mode value thunk. Call the returned procedure to remove it.
    (define (diagnostics-add! hud label read-value)
      (unless (and (owner hud) (string? label) (procedure? read-value))
        (error "expected live overlay, label and procedure"))
      (let ((entry (cons label read-value)))
        (set-providers! hud (append (providers hud) (list entry)))
        (lambda () (set-providers! hud (filter (lambda (x) (not (eq? x entry))) (providers hud))))))

    (define (details hud worst)
      (let ((stats ((core 'SceneGraphAnalyzer))))
        (call-method stats 'add-node (call-method (scene-root (application-scene (owner hud))) 'node))
        (string-append "\n" (milliseconds worst) " peak"
          "\n" (number->string (call-method stats 'get-num-tris)) " scene tris"
          "\n" (number->string (call-method stats 'get-num-geoms)) " geoms"
          (apply string-append
            (map (lambda (entry)
                   (string-append "\n" (guard (e (else "n/a")) (str ((cdr entry)))) " " (car entry)))
                 (providers hud))))))

    (define (milliseconds seconds)
      (let ((tenths (exact (round (* 10000 seconds)))))
        (string-append (number->string (quotient tenths 10)) "."
                       (number->string (remainder tenths 10)) " ms")))

    ;; Keep four quarter-second buckets. Count frames over elapsed time so a
    ;; hitch contributes its full duration, even across a refresh boundary.
    (define (sampler hud)
      (let ((frames 0) (elapsed 0.0) (worst 0.0) (history '()))
        (lambda (dt)
          (set! frames (+ frames 1))
          (set! elapsed (+ elapsed dt))
          (set! worst (max worst dt))
          (when (>= elapsed 0.25)
            (set! history (cons (cons frames elapsed)
                                (if (= (length history) 4)
                                    (list (car history) (cadr history) (caddr history))
                                    history)))
            (let* ((mean (/ (apply + (map cdr history)) (apply + (map car history))))
                   (fps (exact (round (/ 1.0 mean))))
                   (extra (if (eq? (diagnostics-mode hud) 'detailed) (details hud worst) "")))
              (call-method (text-of hud) 'set-text
                (str (string-append (number->string fps) " FPS  " (milliseconds mean) extra))))
            (set! frames 0)
            (set! elapsed 0.0)
            (set! worst 0.0)))))

    (define (diagnostics-hide! hud)
      (when (cancel-of hud) ((cancel-of hud)) (set-cancel! hud #f))
      (when (owner hud)
        (call-method (diagnostics-region hud) 'set-active #f)
        (call-method (path-of hud) 'hide))
      (set-mode! hud 'hidden))

    (define (diagnostics-show! hud mode)
      (unless (and (owner hud) (memq mode '(minimal detailed)))
        (error "expected live overlay and minimal or detailed mode"))
      (diagnostics-hide! hud)
      (set-mode! hud mode)
      (call-method (text-of hud) 'set-text "-- FPS")
      (call-method (diagnostics-region hud) 'set-active #t)
      (call-method (path-of hud) 'show)
      (set-cancel! hud (on-frame! (owner hud) (sampler hud) "Diagnostics")))

    (define (diagnostics-toggle! hud)
      (case (diagnostics-mode hud)
        ((hidden) (diagnostics-show! hud 'minimal))
        ((minimal) (diagnostics-show! hud 'detailed))
        (else (diagnostics-hide! hud))))

    ;;> Start a scene-owned overlay. Pass #f for the key to control it manually.
    (define enable-diagnostics!
      (case-lambda
        ((app) (enable-diagnostics! app "f8"))
        ((app key) (enable-diagnostics! app key (font-path)))
        ((app key font)
         (unless (or (not key) (and (string? key) (positive? (string-length key))))
           (error "expected shortcut name or #f"))
         (let ((hud (make-label app font)))
           (on-dispose! (application-scene app)
             (lambda ()
               (diagnostics-hide! hud)
               (set-owner! hud #f)
               (set-providers! hud '())
               (call-method (path-of hud) 'remove-node)))
           (when key
             (bind-key! (make-keyboard app) key
               (lambda (down?) (when down? (diagnostics-toggle! hud)))))
           (diagnostics-show! hud 'minimal)
           hud))))))
