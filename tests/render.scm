;; Requires a working native OpenGL context. Keep it separate from headless CI.
(import (scheme base) (only operator eq) (scheme process-context) (scheme vector f32) (scheme vector u32)
        (srfi 64) (srfi 177) (ocotillo python)
        (only panda3d.core PNMImage NodePath PerspectiveLens loadPrcFileData) (only direct.showbase.ShowBase ShowBase)
        (bamboo) (bamboo mesh) (bamboo shader) (bamboo texture) (bamboo material)
        (bamboo render-target))

(test-begin "render")
(define results (test-runner-current))
(loadPrcFileData "" "gl-version 3 2\nwin-size 64 64\nback-buffers 0\naudio-library-name null\nsync-video false\nframebuffer-srgb false")
(define app (call/kw ShowBase (windowType "offscreen")))
(define win (attribute-ref app 'win))
(define gsg (call-method win 'get-gsg))
(define scene (make-scene (attribute-ref app 'render) "render test"))
(define vertex "#version 150
in vec4 p3d_Vertex;
void main(){ gl_Position=p3d_Vertex; }")
(define fragment "#version 150
uniform sampler2D p3d_Texture0;
uniform struct { vec4 baseColor; } p3d_Material;
uniform vec4 tint;
out vec4 color;
void main(){ color=texture(p3d_Texture0,vec2(0.5))*p3d_Material.baseColor*tint; }")
(define (draw)
  (let ((image (PNMImage)))
    (call-method (attribute-ref app 'graphicsEngine) 'render-frame)
    (unless (call-method win 'get-screenshot image) (error "capture failed"))
    (call-method image 'get-xel 32 32)))
(define (exercise!)
  (define node
    (attach-geometry! (scene-root scene) "triangle"
      (make-geometry (f32vector -1.0 -1.0 0.0  1.0 -1.0 0.0  0.0 1.0 0.0) (u32vector 0 1 2))))
  (define program (make-shader vertex fragment))
  (call-method app 'set-background-color 0.0 0.0 0.0)
  (call-method node 'set-two-sided #t)
  (set-material! node (make-material "jade" (base-color 0.25 1.0 1.0 1.0)))
  (set-texture! node (make-texture "swatch" 1 1 (bytevector 255 128 255 255)))
  (set-shader-input! node "tint" 1.0 1.0 0.75 1.0)
  (set-shader! node program gsg)
  (let ((rgb (draw)))
    (test-approximate "material red" 0.25 (attribute-ref rgb 'x) 0.005)
    (test-approximate "texture green" 0.5 (attribute-ref rgb 'y) 0.005)
    (test-approximate "input blue" 0.75 (attribute-ref rgb 'z) 0.005)
    (test-error "reject broken replacement before binding" #t
      (set-shader! node (make-shader vertex "#version 150\ninvalid shader") gsg))
    (test-assert "original program still bound" (eq program (call-method node 'get-shader)))
    (test-assert "failed reload leaves pixels unchanged" (eq rgb (draw))))
  (set-shader-input! node "tint" 1.0 1.0 0.125 1.0)
  (test-approximate "live input" 0.125 (attribute-ref (draw) 'z) 0.005)
  (dispose! scene)
  (test-approximate "retired scene clears" 0.0 (attribute-ref (draw) 'y) 0.005))
;; A genuine two-pass use: render a private scene to RGBA, then sample it in
;; the host pass. No automatic shader policy or per-frame copying is needed.
(define (exercise-target!)
  (define engine (attribute-ref app 'graphicsEngine))
  (define parent (NodePath "private render scene"))
  (define source (make-scene parent "source"))
  (define screen (make-scene (attribute-ref app 'render) "screen"))
  (define windows (call-method engine 'get-num-windows))
  (define regions (call-method win 'get-num-display-regions))
  (define target #f)
  (define (triangle root name)
    (let ((path (attach-geometry! root name
                  (make-geometry (f32vector -1.0 -1.0 0.0  3.0 -1.0 0.0  -1.0 3.0 0.0)
                                 (u32vector 0 1 2)))))
      (call-method path 'set-two-sided #t)
      path))
  (dynamic-wind
    (lambda () #f)
    (lambda ()
      (set! target (make-render-target source engine win (scene-root source)
                      (PerspectiveLens) "two-pass" 32 32))
      (let ((emitter (triangle (scene-root source) "emitter"))
            (receiver (triangle (scene-root screen) "receiver")))
        (set-shader! emitter (make-shader vertex
          "#version 150\nout vec4 color; void main(){color=vec4(0.2,0.6,0.8,1.0);}") gsg)
        (set-shader! receiver (make-shader vertex
          "#version 150\nuniform sampler2D p3d_Texture0; out vec4 color; void main(){color=texture(p3d_Texture0,vec2(0.5));}") gsg)
        (set-texture! receiver (render-target-texture target))
        (draw)
        (let ((rgb (draw)) (image (PNMImage)))
          (test-approximate "target sampled red" 0.2 (attribute-ref rgb 'x) 0.005)
          (test-approximate "target sampled green" 0.6 (attribute-ref rgb 'y) 0.005)
          (test-approximate "target sampled blue" 0.8 (attribute-ref rgb 'z) 0.005)
          (test-assert "target pixel capture"
            (call-method (render-target-output target) 'get-screenshot image))
          (test-approximate "target capture matches sample" 0.6
            (attribute-ref (call-method image 'get-xel 16 16) 'y) 0.005)))
      (close-render-target! target)
      (test-equal "GL target output released" windows (call-method engine 'get-num-windows))
      (test-equal "GL host regions unchanged" regions (call-method win 'get-num-display-regions)))
    (lambda () (dispose! screen) (dispose! source) (remove-node! parent))))
(dynamic-wind (lambda () #f) (lambda () (exercise!) (exercise-target!))
              (lambda () (dispose! scene) (call-method app 'destroy)))
(test-end "render")
(exit (and (zero? (test-runner-fail-count results))
           (zero? (test-runner-xpass-count results))))
