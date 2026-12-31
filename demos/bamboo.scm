;; A small still life with one shared stem segment and one shared leaf.
;; The same Bamboo application can open a window or render a still.
;; Run make demo for a PNG, make window for the interactive window, or
;; make glaze for the painted bowl. Try make repl to edit the live scene.
;; All modes start at dynamic-wind below.
;; Read compose! for the whole picture, stalk and sprig for placement,
;; then lathe for the triangle data shared by the stems and bowl.
(import (scheme base) (scheme inexact) (scheme write) (scheme read) (scheme file)
        (only time monotonic sleep) (only operator eq) (bamboo input) (bamboo resources)
        (scheme vector f32) (scheme vector u32)
        (ocotillo python) (only sys argv)
        (bamboo application) (bamboo diagnostics) (bamboo camera) (bamboo repl)
        (bamboo development) (still style)
        (only panda3d.core Filename OrthographicLens loadPrcFileData)
        (bamboo) (bamboo mesh) (bamboo material) (bamboo texture) (bamboo shader))

;; Select the renderer before opening the application. The still can use
;; TinyDisplay. The glaze shaders need an OpenGL context.
(define glaze? (member "--glaze" (vector->list argv)))
(define window? (member "--window" (vector->list argv)))
(define interactive? (member "--repl" (vector->list argv)))
(define check? (member "--check-resources" (vector->list argv)))
(loadPrcFileData "" "audio-library-name null")
(cond (glaze? (loadPrcFileData "" "gl-version 3 2\nback-buffers 0"))
      ((not window?) (loadPrcFileData "" "load-display p3tinydisplay")))
(define output (cond (check? "dist/autumn.png") (glaze? "dist/glaze.png") (else "dist/bamboo.png")))
(define app (make-application (size 960 800)
                              (output-mode (if window? 'onscreen 'offscreen))))
(define root #f)

;; Only make repl accepts trusted Scheme from the terminal and local CLI.
;; This module owns root and assets. Passing its globals lets each command
;; reach the very same objects used by the renderer and the R key.
(define console #f)
(define development #f)
(define (restyle!) (style-still! (application-host app) root))
(define (start-console!)
  (set! development (make-development-session app (globals)))
  (set! console (development-repl development))
  ;; Start at style. Follow imports in our still namespace, including
  ;; (still background). Leave Bamboo and the application running.
  (watch-library-tree! development '(still style)
    (lambda (name) (eq? (car name) 'still)))
  ;; The leaf palette is data. Its handler queues a resource refresh.
  (watch-files! development '("demos/leaf-palettes.scm")
    (lambda () (reload-resource! assets leaf)))
  ;; Apply the current style once even if both Scheme files changed.
  ;; A palette-only edit leaves a heading set from the REPL alone.
  (on-reload! development
    (lambda (files libraries)
      (when (member '(still style) libraries) (restyle!))))
  (attach-repl-socket! console)
  (display "Local Bamboo REPL on port ") (display (repl-socket-port console)) (newline)
  (display "In demos/, edit still_style.sld, still_background.sld or leaf-palettes.scm and save.") (newline)
  (display "Try (switch-season!), (call-method root 'set-h 25) or (resource-stats assets).")
  (newline)
  (display "Use (request-stop! app) to close the window.")
  (newline)
  (flush-output-port)
  (attach-repl-terminal! console))

;; Scale RGB by the brightness of this facet and append opaque alpha.
(define (tint rgb shade)
  (append (map (lambda (x) (min 1.0 (* x shade))) rgb) '(1.0)))

;; Revolve a profile of (height radius color) rings around Z. Duplicate
;; the edges between facets so the baked lighting stays crisp.
(define (lathe sides profile)
  (define xyz '())
  (define rgba '())
  (define faces '())
  (define base 0)
  (define step (/ 6.283185307179586 sides))
  (define (point row angle)
    (let ((r (cadr row)))
      (list (* r (cos angle)) (* r (sin angle)) (car row))))
  ;; One outer iteration covers a wedge from angle a to angle b. Walk
  ;; successive pairs of profile rings to build the wall of that wedge.
  (do ((i 0 (+ i 1))) ((= i sides))
    (let* ((a (* i step)) (b (+ a step))
           (shade (+ 0.81 (* 0.19 (cos (+ a (* 0.5 step) 2.45))))))
      (let loop ((rows profile))
        (when (pair? (cdr rows))
          (let ((lo (car rows)) (hi (cadr rows)))
            ;; Walk around the four corners in order. The matching colors
            ;; follow the same order. Two triangles share the 0-to-2 diagonal,
            ;; then base advances to the next four vertices.
            (set! xyz (cons (append (point lo a) (point lo b) (point hi b) (point hi a)) xyz))
            (let ((low (tint (car (cddr lo)) shade)) (high (tint (car (cddr hi)) shade)))
              (set! rgba (cons (append low low high high) rgba)))
            (set! faces (cons (list base (+ base 1) (+ base 2) base (+ base 2) (+ base 3)) faces))
            (set! base (+ base 4)))
          (loop (cdr rows))))))
  ;; cons built all three lists backwards. Restore their order before
  ;; packing coordinates and colors as floats and triangle indices as integers.
  (make-geometry (list->f32vector (apply append (reverse xyz)))
                 (list->u32vector (apply append (reverse faces)))
                 (mesh-colors (list->f32vector (apply append (reverse rgba))))))

;; Each placement gets its own transform. Many paths can refer to the
;; same geometry, so changing one leaf's angle leaves the others alone.
(define (place parent name shape x y z)
  (let ((path (attach-geometry! parent name shape)))
    (set-position! path x y z)
    path))

;; The rings near the top form a raised joint. The final radius of zero
;; closes the end. Keep the height in sync with the 0.67 spacing in stalk.
(define segment
  (lathe 10 '((0.0 0.094 (0.19 0.40 0.25))
              (0.05 0.088 (0.39 0.67 0.29))
              (0.60 0.095 (0.57 0.77 0.32))
              (0.62 0.108 (0.79 0.85 0.39))
              (0.65 0.108 (0.53 0.70 0.29))
              (0.67 0.094 (0.18 0.39 0.24))
              (0.67 0.0 (0.67 0.76 0.36)))))

;; The executor reads plain data. The scene thread chooses a palette and
;; uploads one Geom, even though all 21 leaves subscribe to this recipe.
(define assets #f)
(define autumn? #f)
(define (make-leaf palettes)
  (make-geometry
    (f32vector 0.0 0.0 0.0   0.45 0.03 -0.07   0.40 -0.06 0.07
               0.44 0.04 0.18   1.0 0.0 -0.05)
    (u32vector 0 1 2  0 2 3  2 1 4  3 2 4)
    (mesh-colors (list->f32vector (if autumn? (cadr palettes) (car palettes))))))
(define leaf
  (resource 'leaf
    (lambda () (call-with-input-file "demos/leaf-palettes.scm" read))
    make-leaf
    ;; Five XYZ + RGBA vertices and twelve indices, four bytes per element.
    (lambda (geometry) (* 4 (+ (* 5 7) 12)))
    (lambda (geometry) #f)))
(define (switch-season!)
  (set! autumn? (not autumn?))
  (reload-resource! assets leaf))

;; Rotate the whole branch onto the requested side of the stem. The three
;; parallel lists below give each blade its own roll, yaw and length.
(define (sprig stem height side scale)
  (let ((branch (attach-node! stem "sprig")))
    (set-position! branch 0.0 0.0 height)
    (set-hpr! branch (if (negative? side) 180 0) 0 0)
    (set-scale! branch scale scale scale)
    (for-each
      (lambda (angle yaw length)
        (let ((blade #f))
          ;; Keep each transform and replace only the shared geometry.
          (define (paint! geometry)
            (if blade
                (call-method (call-method blade 'node) 'set-geom 0 geometry)
                (begin
                  (set! blade (place branch "leaf" geometry 0.0 0.0 0.0))
                  (set-hpr! blade yaw 0 angle)
                  (set-scale! blade length 1.0 1.0)
                  (call-method blade 'set-two-sided #t))))
          (if (or window? check?)
              (bind-resource! (application-scene app) assets leaf paint!)
              (paint! (acquire! (application-scene app) assets leaf)))))
      '(-53 -18 19) '(22 -12 10) '(0.82 1.02 0.76))))

;; A single lean on the stem parent tilts all the joints and both sprigs.
;; The sprigs grow from opposite sides near the top two joints.
(define (stalk x y lean count side)
  (let ((stem (attach-node! root "stem")))
    (set-position! stem x y 0.20)
    (set-hpr! stem 0 0 lean)
    (do ((i 0 (+ i 1))) ((= i count))
      (place stem "joint" segment 0.0 0.0 (* i 0.67)))
    (sprig stem (* (- count 1) 0.67) side 0.95)
    (sprig stem (* (- count 2) 0.67) (- side) 0.65)))

(include "glaze.scm")

;; Assemble the scene once. The orthographic lens keeps distant stems
;; at the same scale as nearby ones. Its 6 by 5 frame matches the output.
(define (compose!)
  (set! assets (make-resource-library app))
  (when (or window? check?) (prefetch! assets leaf))
  (set! root (scene-root (application-scene app)))
  (restyle!)
  (let ((lens (OrthographicLens)) (camera (application-camera app)))
    (call-method lens 'set-film-size 6.0 5.0)
    (call-method (attribute-ref (application-host app) 'camNode) 'set-lens lens)
    (call-method camera 'set-pos 2.6 -14.0 6.4)
    (look-at! camera 0.0 0.0 1.55))
  ;; Flatten a disk beneath the bowl for a soft-looking contact shadow.
  (let ((shadow (place root "shadow"
                  (lathe 40 '((0.0 1.0 (0.86 0.82 0.74)) (0.0 0.0 (0.78 0.72 0.60))))
                  0.25 0.10 -0.59)))
    (call-method shadow 'set-color 0.84 0.80 0.71 1.0)
    (set-scale! shadow 1.38 0.91 1.0))
  ;; Follow the bowl profile up the outside, across the rim and back to
  ;; the center. The optional glaze changes only this path's appearance.
  (place root "bowl"
    (lathe 32 '((-0.58 0.54 (0.12 0.21 0.22))
                (-0.48 0.56 (0.16 0.30 0.30))
                (-0.46 0.67 (0.80 0.38 0.20))
                (-0.22 0.90 (0.96 0.49 0.25))
                (0.13 1.01 (1.0 0.65 0.36))
                (0.16 1.06 (0.91 0.40 0.19))
                (0.25 1.06 (1.0 0.62 0.32))
                (0.25 0.94 (1.0 0.78 0.51))
                (0.20 0.94 (0.48 0.24 0.16))
                (0.20 0.0 (0.21 0.15 0.13))))
    0.0 0.0 0.0)
  (when glaze?
    (glaze! (call-method root 'find "bowl") (call-method (application-output app) 'get-gsg)))
  (stalk -0.37 0.0 -13 4 -1)
  (stalk 0.02 0.25 2 5 1)
  (stalk 0.44 -0.15 17 3 1)
  (sprig root 0.61 -1 0.53))

;; Only the automated check advances frames manually.
(define (await-leaves!)
  (let ((deadline (+ (monotonic) 5.)))
    (let loop ()
      (when (resource-error assets leaf) (raise (resource-error assets leaf)))
      (when (> (monotonic) deadline) (error "leaf reload timed out"))
      (unless (eq? (resource-state assets leaf) 'ready)
        (advance! app .016)
        (sleep .001)
        (loop)))))

;; Compare Panda objects by native identity across Python wrappers.
(define (shared-leaf)
  (define leaves (call-method root 'find-all-matches "**/leaf"))
  (define (geometry i)
    (call-method (call-method (call-method leaves 'get-path i) 'node) 'get-geom 0))
  (unless (= 21 (call-method leaves 'get-num-paths)) (error "unexpected leaf count"))
  (let ((first (geometry 0)))
    (do ((i 1 (+ i 1))) ((= i 21) first)
      (unless (eq first (geometry i)) (error "leaf lost its shared mesh" i)))))

;; The window runs until closed. The still needs just one draw before
;; saving the output. Both paths release the application on exit.
(dynamic-wind
  (lambda () (open-application! app))
  (lambda ()
    (compose!)
    (when check?
      (await-leaves!)
      (let ((first (shared-leaf)))
        (switch-season!)
        (await-leaves!)
        (when (eq first (shared-leaf)) (error "leaf geometry did not change"))))
    (if window?
        (begin
          (add-resource-diagnostics! (enable-diagnostics! app) assets)
          (bind-key! (make-keyboard app) "r" (lambda (down?) (when down? (switch-season!))))
          (when interactive? (start-console!))
          (run! app))
        (begin
          (call-method (attribute-ref (application-host app) 'graphicsEngine) 'render-frame)
          (unless (call-method (application-output app) 'save-screenshot (Filename output))
            (error "could not save" output))
          (display "Saved ") (display output) (newline))))
  (lambda () (close-application! app)))
