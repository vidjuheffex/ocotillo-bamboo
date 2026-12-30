;;> Orthographic layers in viewport-height units. The origin is the centre,
;;> with positive coordinates to the right and up for either host convention.
(define-library (bamboo screen)
  (export make-screen-layer screen-layer? screen-layer-root screen-layer-region
          screen-layer-closed? close-screen-layer! screen-position screen-point screen-anchor)
  (import (scheme base) (scheme case-lambda) (scheme inexact) (only (scheme cxr) caddr cadddr)
          (ocotillo python) (only importlib import-module)
          (bamboo application) (bamboo scene))
  (begin
    (define-record-type <screen-layer>
      (layer output region root camera lens position aspect anchors cancel pixels)
      screen-layer?
      (output output-of set-output!)
      (region screen-layer-region set-region!)
      (root screen-layer-root)
      (camera camera-of)
      (lens lens-of)
      (position position-of)
      (aspect aspect-of set-aspect!)
      (anchors anchors-of set-anchors!)
      (cancel cancel-of set-cancel!)
      (pixels pixels-of set-pixels!))

    (define (screen-layer-closed? layer) (not (output-of layer)))
    (define (require-live layer)
      (when (screen-layer-closed? layer) (error "screen layer closed")))

    ;;> Return a native Point3 for a right/up offset in this layer.
    (define (screen-position layer x y)
      (require-live layer)
      ((position-of layer) x y))

    (define corners '((top-left -.5 .5) (top-right .5 .5)
                      (bottom-left -.5 -.5) (bottom-right .5 -.5)))
    (define (place! layer entry)
      (let ((offset (cdr (assq (car entry) corners))))
        (call-method (cdr entry) 'set-pos
          (screen-position layer (* (aspect-of layer) (car offset)) (cadr offset)))))

    ;; Round shared edges once in top-left output pixels. At an odd split,
    ;; rounding independently from the bottom and top can disagree by a row.
    ;; Keep the requested fractions so repeated resizes do not accumulate error.
    (define (layout! layer bounds width height)
      (define (edge size fraction) (floor (+ .5 (* size fraction))))
      (let* ((left (edge width (car bounds))) (right (edge width (cadr bounds)))
             (top (edge height (- 1. (cadddr bounds))))
             (bottom (edge height (- 1. (caddr bounds))))
             (w (- right left)) (h (- bottom top)))
        (set-pixels! layer (vector left top w h))
        (when (and (> width 0) (> height 0))
          (call-method (screen-layer-region layer) 'set-dimensions
            (/ left width) (/ right width) (- 1. (/ bottom height)) (- 1. (/ top height))))
        (when (and (> w 0) (> h 0))
          (let ((aspect (/ w h)))
            (unless (= aspect (aspect-of layer))
              (set-aspect! layer aspect)
              (call-method (lens-of layer) 'set-film-size aspect 1.)
              (for-each (lambda (entry) (place! layer entry)) (anchors-of layer)))))))

    ;; Offscreen and browser hosts can resize without a window event. A
    ;; caller can also set new normalized bounds on the native region.
    (define (watch-layout! app layer bounds)
      (let ((output (output-of layer)) (region (screen-layer-region layer))
            (applied #f) (width -1) (height -1))
        (define (update dt)
          (let* ((w (call-method output 'get-x-size)) (h (call-method output 'get-y-size))
                 (dims (call-method region 'get-dimensions))
                 (changed? (and applied (not (equal? dims applied)))))
            (when (or changed? (not (= w width)) (not (= h height)))
              (when changed?
                (set! bounds (list (call-method region 'get-left) (call-method region 'get-right)
                                   (call-method region 'get-bottom) (call-method region 'get-top))))
              (layout! layer bounds w h)
              (set! width w)
              (set! height h)
              (set! applied (call-method region 'get-dimensions)))))
        (update 0.)
        (set-cancel! layer (on-frame! app
          (lambda (dt) (when (call-method region 'is-active) (update dt))) "Screen layout"))))

    ;;> Get the shared path at top-left, top-right, bottom-left or bottom-right.
    (define (screen-anchor layer corner)
      (require-live layer)
      (unless (assq corner corners) (error "unknown screen corner" corner))
      (let ((old (assq corner (anchors-of layer))))
        (if old (cdr old)
            (let ((entry (cons corner (attach-node! (screen-layer-root layer) (symbol->string corner)))))
              (place! layer entry)
              (set-anchors! layer (cons entry (anchors-of layer)))
              (cdr entry)))))

    ;;> Map an output pixel from the top left to a list (x y), or #f outside.
    (define (screen-point layer x y)
      (require-live layer)
      (let* ((rect (pixels-of layer))
             (u (- x (vector-ref rect 0))) (v (- y (vector-ref rect 1)))
             (w (vector-ref rect 2)) (h (vector-ref rect 3)))
        (and (<= 0 u) (< u w) (<= 0 v) (< v h)
             (list (/ (- u (* .5 w)) h) (- .5 (/ v h))))))

    ;;> Release only this layer's subscription, region, camera and paths.
    (define (close-screen-layer! layer)
      (unless (screen-layer-closed? layer)
        (let ((output (output-of layer)) (region (screen-layer-region layer)))
          (set-output! layer #f)
          (when (cancel-of layer) ((cancel-of layer)) (set-cancel! layer #f))
          (call-method output 'remove-display-region region)
          (set-region! layer #f)
          (remove-node! (camera-of layer))
          (for-each (lambda (entry) (remove-node! (cdr entry))) (anchors-of layer))
          (set-anchors! layer '())
          (remove-node! (screen-layer-root layer)))))

    (define (unit-quad? xs)
      (and (list? xs) (= (length xs) 4)
           (let loop ((rest xs))
             (or (null? rest)
                 (and (real? (car rest)) (<= 0 (car rest) 1) (loop (cdr rest)))))))

    ;;> Create a scene-owned layer at the given display sort. Optional bounds
    ;;> are (left right bottom top) in output fractions. Clear with an optional
    ;;> RGBA list or leave the lower layers visible with #f.
    (define make-screen-layer
      (case-lambda
        ((app order) (make-screen-layer app order '(0 1 0 1) #f))
        ((app order bounds) (make-screen-layer app order bounds #f))
        ((app order bounds clear)
         (unless (and (exact-integer? order) (<= -2147483648 order 2147483647))
           (error "expected display sort integer"))
         (unless (and (unit-quad? bounds) (< (car bounds) (cadr bounds)) (< (caddr bounds) (cadddr bounds)))
           (error "expected ordered viewport bounds" bounds))
         (unless (or (not clear) (unit-quad? clear)) (error "expected RGBA clear color" clear))
         (let* ((owner (application-scene app))
                (output (application-output app))
                (core (import-module "panda3d.core"))
                (point (attribute-ref core 'Point3))
                (position (if (= ((attribute-ref core 'getDefaultCoordinateSystem))
                                 (attribute-ref core 'CS-yup-left))
                              (lambda (x y) (point x y 0)) (lambda (x y) (point x 0 y))))
                (root ((attribute-ref core 'NodePath) "Bamboo screen"))
                (lens ((attribute-ref core 'OrthographicLens)))
                (camera (call-method root 'attach-new-node ((attribute-ref core 'Camera) "Screen camera")))
                (region (apply call-method output 'make-display-region bounds))
                (screen (layer output region root camera lens position 0. '() #f #f)))
           (guard (reason (else (close-screen-layer! screen) (raise reason)))
             (call-method root 'set-depth-test #f)
             (call-method root 'set-depth-write #f)
             (call-method lens 'set-near-far -1. 1.)
             (call-method (call-method camera 'node) 'set-lens lens)
             (call-method region 'set-camera camera)
             (call-method region 'set-sort order)
             (when clear
               (call-method region 'set-clear-color (apply make-tuple clear))
               (call-method region 'set-clear-color-active #t))
             (watch-layout! app screen bounds)
             (on-dispose! owner (lambda () (close-screen-layer! screen)))
             screen)))))))
