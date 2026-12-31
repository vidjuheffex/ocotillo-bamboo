;; A desktop host for a fixed Walk West survey. No game window or game
;; application modules are needed. Run through showcase.sh for private paths.
;; Run make showcase to explore the riverbank, or make check-showcase
;; to compare two upload paths. Start with dynamic-wind at the end.
;; Follow setup! for scene ownership, setup-light! for the shadow pass,
;; and survey! and install! for the terrain. The included helpers below
;; share this file's bindings.
(import (scheme base) (scheme inexact) (scheme write)
        (scheme vector f32) (scheme vector f64) (scheme vector u32)
        (ocotillo python)
        (only sys argv stdout) (only gc collect)
        (only cProfile Profile) (only pstats Stats) (only builtins bytes bytearray len)
        (only operator setitem) (only importlib import-module) (bamboo repl) (bamboo development)
        (only panda3d.core Filename ClockObject
              Geom GeomNode GeomVertexArrayFormat GeomVertexData GeomVertexFormat GeomTriangles
              Mat4 Vec4 PTALVecBase4f Texture TransparencyAttrib ShaderAttrib
              RenderState NodePath WeakNodePath loadPrcFileData)
        (bamboo application) (bamboo camera) (bamboo input) (bamboo light)
        (world mesh)
        (only (world terrain) CHUNK-SIZE SEA-LEVEL seed-offset set-world-seed!
              swell-components storm-wave-glsl)
        (only (world prop-geometry) prop-materials-glsl)
        (bamboo) (bamboo mesh) (bamboo texture) (bamboo shader) (bamboo shader-source))

;; The launcher supplies the private copy of Walk West as the first
;; argument. Both shader reloads and texture loads read from that copy.
(define snapshot (vector-ref argv 1))
(define checking? (member "--check" (vector->list argv)))
(define (report . args)
  (for-each (lambda (item) (display item) (display " ")) args)
  (newline)
  (call-method stdout 'flush))

;; The survey uses X and Z for the ground plane and Y for elevation.
;; Use the game's coordinate convention before creating lights or cameras.
(define offscreen? (or checking? (member "--offscreen" (vector->list argv))))
(loadPrcFileData "" "gl-version 3 2\naudio-library-name null")
(when offscreen? (loadPrcFileData "" "back-buffers 0\nsync-video false"))
(define app
  (make-application (title "Bamboo | Riverbank") (size 960 600)
                    (coordinate-system 'y-up-left)
                    (output-mode (if offscreen? 'offscreen 'onscreen))))
(define clock (call-method ClockObject 'get-global-clock))
(define sun #f)
;; Keep these bindings visible to the live terminal.
(define root #f)
(define console #f)
(define development #f)
(define camera #f)
(define win #f)
(define gsg #f)
(define landscape #f)
(define ground #f)
(define water #f)
(define plants #f)
(define lamp #f)

;; The application is open by now. Keep the output and graphics context
;; (gsg) handy so the shader loader can check programs against this host.
(define (setup!)
  (set! win (application-output app))
  (set! camera (application-camera app))
  (set! gsg (call-method win 'get-gsg))
  (call-method (application-host app) 'set-background-color 0.66 0.80 0.93)
  (set-perspective! (application-lens app) 64.0 0.15 250.0)
  (set-world-seed! 4242)
  ;; root belongs to the host. landscape belongs to this application.
  ;; One parent per surface lets the checks hide a layer or replace its
  ;; geometry while keeping its shader and lighting setup.
  (set! root (attribute-ref (application-host app) 'render))
  (set! landscape (scene-root (application-scene app)))
  (set! ground (attach-node! landscape "ground"))
  (set! water (attach-node! landscape "water"))
  (set! plants (attach-node! landscape "plants"))
  ;; DirectionalLight takes its forward axis from Panda at construction.
  (set! sun (make-directional-light "sun"))
  ;; Preserve the camera's original host parent, not the Bamboo scene root.
  (set! lamp (attach-light! (application-scene app) root sun)))

;; The benchmark supplies panda-attach!, the direct upload used for
;; comparison. Normal play uses build! from showcase-mesh.scm.
(include "showcase-light.scm")
(include "../benchmarks/panda-mesh.scm")
(include "showcase-mesh.scm")
(include "showcase-controls.scm")
(include "showcase-check.scm")

;; Both modes build the same scene and start at the home camera.
;; Only the last step differs. interact! runs the live controls and
;; compare! drives a repeatable sequence of checks before closing.
(dynamic-wind
  (lambda () (open-application! app))
  (lambda ()
    (setup!)
    (report "Bamboo | seed 4242 |" (call-method gsg 'get-driver-renderer))
    (setup-light!)
    (set! development (make-development-session app (globals)))
    (set! console (development-repl development))
    ;; The interactive watcher prepares all four programs now. Every
    ;; shader-source read, including a nested include, joins the watch.
    (if checking?
        (reload-shaders!)
        (watch-shader! development reload-shaders!))
    (survey!)
    (install! build!)
    (home)
    (bind-controls!)
    (if checking? (compare!) (interact!)))
  (lambda () (close-application! app)))
