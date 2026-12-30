;; Asset-free world-space geometry. Runtime/Panda are explicitly host-provided.
;; Start here for the scene, or in app.mjs for page controls. scene.mjs
;; loads this file once. The page then calls the probe procedures below
;; to advance, inspect and close that same running application.
(import (scheme base) (scheme vector f32) (scheme vector u32)
        (ocotillo python) (bamboo) (bamboo application) (bamboo diagnostics) (bamboo camera)
        (bamboo mesh) (bamboo shader) (bamboo browser-audio)
        (only panda3d.core loadPrcFileData PandaSystem))
(include "policy.scm")
(loadPrcFileData "" "audio-library-name null\nframebuffer-srgb false")
(define app (make-application (title "Bamboo browser triangle") (size 480 320)))
(open-application! app)
(define diagnostics (enable-diagnostics! app))
(define scene (application-scene app))
(define win (application-output app))
(define lens (application-lens app)) ;; explicitly selected, not discovered
(define camera (application-camera app))

;; The camera looks along positive Y toward the origin. The three XYZ
;; positions lie in the XZ plane and indices 0, 1, 2 connect them in order.
(set-perspective! lens 60.0 0.1 100.0)
(set-position! camera 0.0 -6.0 0.0)
(look-at! camera 0.0 0.0 0.0)
(define triangle (attach-geometry! (scene-root scene) "world-triangle"
  (make-geometry (f32vector -1.0 0.0 -1.0 1.0 0.0 -1.0 0.0 0.0 1.0) (u32vector 0 1 2))))
(call-method triangle 'set-two-sided #t)

;; The vertex shader projects each point using Panda's camera matrix.
;; The fragment shader supplies a constant blue so the triangle is visible
;; without any lighting or textures.
(set-shader! triangle
  (make-shader
    "#version 300 es\nuniform mat4 p3d_ModelViewProjectionMatrix;\nin vec4 p3d_Vertex;\nvoid main(){gl_Position=p3d_ModelViewProjectionMatrix*p3d_Vertex;}"
    "#version 300 es\nprecision highp float;\nout vec4 color;\nvoid main(){color=vec4(0.25,0.5,0.75,1.0);}")
  (call-method win 'get-gsg))
(define heading 0.0)
(define pitch 0.0)
(define frames 0)
(define resets 0)
(on-frame! app (lambda (dt)
  ;; ShowBase processes window events before this callback and may restore its
  ;; default aspect. This page owns exactly this selected lens, before drawing.
  (let ((width (call-method win 'get-x-size)) (height (call-method win 'get-y-size)))
    (when (> (abs (- (call-method lens 'get-aspect-ratio) (/ width height))) 0.0001)
      (set-aspect! lens width height)))
  (set! frames (+ frames 1))))
;; The shared lifecycle transport currently uses these explicit procedure names.
(define (probe-own-audio! backend) (own-browser-audio! scene backend))
(define (probe-reset!) (reset-elapsed-time! app) (set! resets (+ resets 1)))

;; The page can resize before Panda catches up. Confirm the actual output
;; dimensions before changing the lens and acknowledging the new size.
(define (probe-resize! width height)
  (if (and (= width (call-method win 'get-x-size)) (= height (call-method win 'get-y-size)))
    (begin (set-aspect! lens width height) #t) #f))

;; policy.scm turns pointer movement into angles. A stationary pointer
;; skips the transform change. Still step the application to draw a frame.
(define (probe-step! dx dy)
  (set! heading (example-heading heading dx))
  (set! pitch (example-pitch pitch dy))
  (unless (and (zero? dx) (zero? dy))
    (call-method triangle 'set-hpr heading pitch 0.0))
  (step! app))
;; Pause is handled by the page scheduler; its first resumed step resets the clock.
;; The status button reads this JSON snapshot across the browser bridge.
(define (probe-status)
  (string-append "{\"frames\":" (number->string frames)
    ",\"resets\":" (number->string resets)
    ",\"width\":" (number->string (call-method win 'get-x-size))
    ",\"height\":" (number->string (call-method win 'get-y-size))
    ",\"aspect\":" (number->string (inexact (call-method lens 'get-aspect-ratio)))
    ",\"panda\":\"" (call-method PandaSystem 'get-version-string) "\"}"))
(define (probe-close!) (close-application! app))
