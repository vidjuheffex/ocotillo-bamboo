;; Exercise the public path with the browser's own GLSL dialect and framebuffer.
(import (scheme base) (scheme vector f32) (scheme vector u32) (scheme write)
        (ocotillo python) (bamboo application) (bamboo camera)
        (only panda3d.core PNMImage loadPrcFileData)
        (bamboo) (bamboo mesh) (bamboo shader) (bamboo texture) (bamboo material))

(loadPrcFileData "" "audio-library-name null\nframebuffer-srgb false")
(define app (make-application (size 64 64)))
(open-application! app)
(define win (application-output app))
(define scene (application-scene app))
(define frames 0)
(on-frame! app (lambda (dt) (set! frames (+ frames 1))))
(define triangle
  (attach-geometry! (scene-root scene) "triangle"
    (make-geometry (f32vector -1.0 -1.0 0.0  1.0 -1.0 0.0  0.0 1.0 0.0) (u32vector 0 1 2))))
(define shader
  (make-shader "#version 300 es
in vec4 p3d_Vertex;
void main(){ gl_Position=p3d_Vertex; }"
    "#version 300 es
precision highp float;
uniform sampler2D p3d_Texture0;
uniform struct { vec4 baseColor; } p3d_Material;
uniform vec4 tint;
out vec4 color;
void main(){color=texture(p3d_Texture0,vec2(0.5))*p3d_Material.baseColor*tint;}"))
(define (check-pixel r g b)
  (let ((image (PNMImage)))
    (unless (call-method win 'get-screenshot image) (error "cannot read WebGL framebuffer"))
    (unless (and (= (call-method image 'get-x-size) (if (= frames 1) 64 96))
                 (= (call-method image 'get-y-size) (if (= frames 1) 64 48)))
      (error "unexpected actual framebuffer dimensions" frames
             (call-method image 'get-x-size) (call-method image 'get-y-size)))
    (let ((pixel (call-method image 'get-xel (quotient (call-method image 'get-x-size) 2)
                              (quotient (call-method image 'get-y-size) 2))))
      (unless (and (< (abs (- r (attribute-ref pixel 'x))) 0.006)
                   (< (abs (- g (attribute-ref pixel 'y))) 0.006)
                   (< (abs (- b (attribute-ref pixel 'z))) 0.006))
        (error "unexpected WebGL pixel" pixel)))))
(call-method (application-host app) 'set-background-color 0.0 0.0 0.0)
(call-method triangle 'set-two-sided #t)
(set-material! triangle (make-material "jade" (base-color 0.25 1.0 1.0 1.0)))
(set-texture! triangle (make-texture "swatch" 1 1 (bytevector 255 128 255 255)))
(set-shader-input! triangle "tint" 1.0 1.0 0.75 1.0)
(set-shader! triangle shader (call-method win 'get-gsg))
;; Loading returns with an open app and no steps. The page retains these
;; explicit closures and owns scheduling/cleanup; no synchronous dynamic-wind.
(define clock (attribute-ref (attribute-ref (application-host app) 'taskMgr) 'globalClock))
(define closed #f)
(define (probe-reset!)
  (reset-elapsed-time! app)
  (unless (< (abs (- (call-method clock 'get-real-time)
                    (call-method clock 'get-frame-time))) 0.5)
    (error "Panda clock baseline was not reset")))
(define (probe-gap!)
  ;; Deterministic two-minute inactive gap in the actual Panda clock.
  (call-method clock 'set-real-time (- (call-method clock 'get-frame-time) 120.0)))
(define (probe-step!)
  (when closed (error "step after disposal"))
  (step! app)
  (unless (< (call-method clock 'get-dt) 1.0) (error "inactive gap leaked into Panda dt"))
  (case frames
    ((1) (check-pixel 0.25 0.5 0.75)
         (set-shader-input! triangle "tint" 1.0 1.0 0.125 1.0))
    ((2) (check-pixel 0.25 0.5 0.125) (dispose! scene))
    ((3) (check-pixel 0 0 0))
    (else (error "unexpected frame count" frames))))
(define (probe-frames) frames)
(define (probe-close!)
  (when closed (error "duplicate close"))
  (close-application! app)
  (set! closed #t)
  (unless (= frames 3) (error "closed before pixel checks" frames)))
(define (probe-closed?) closed)
(display "WebGL2 startup returned with live application\n")

;; Page-owned native acknowledgement; no task-manager step while sizing.
;; The browser backend's CSS observer delivers changes between page callbacks.
(define resize-checks 0)
(define (probe-resize! width height)
  (when closed (error "resize after disposal"))
  (if (and (= (call-method win 'get-x-size) width)
           (= (call-method win 'get-y-size) height))
      (begin
        ;; Explicit authority over this owned application's lens only.
        (set-aspect! (application-lens app) width height)
        (unless (< (abs (- (call-method (application-lens app) 'get-aspect-ratio)
                          (/ width height))) 0.0001)
          (error "selected lens aspect did not update"))
        (set! resize-checks (+ resize-checks 1))
        #t)
      #f))
