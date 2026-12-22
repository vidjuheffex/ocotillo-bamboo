;; Exercise the public path with the browser's own GLSL dialect and framebuffer.
(import (scheme base) (scheme vector f32) (scheme vector u32) (scheme write)
        (ocotillo python) (bamboo application)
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
    (step! app)
    (unless (call-method win 'get-screenshot image) (error "cannot read WebGL framebuffer"))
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
(check-pixel 0.25 0.5 0.75)
(set-shader-input! triangle "tint" 1.0 1.0 0.125 1.0)
(check-pixel 0.25 0.5 0.125)
(dispose! scene)
(check-pixel 0 0 0)
(unless (= frames 3) (error "unexpected frame count" frames))
(close-application! app)
(display "WebGL2 passed all three pixel checks\n")
