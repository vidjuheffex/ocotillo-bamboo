;; Replay the actual ground packet. CPU timing starts after the game has
;; generated the chunk and converted any double-precision contact channels.
(import (scheme base) (scheme write) (scheme vector f32) (scheme vector f64)
        (scheme vector u32) (srfi 177) (only (srfi 132) list-sort)
        (ocotillo python) (only time perf-counter) (only importlib.metadata version)
        (only platform python-version machine system) (only sys argv)
        (only operator getitem) (only builtins bytes) (only ursina Mesh)
        (only panda3d.core OrthographicLens Filename PNMImage loadPrcFileData)
        (only direct.showbase.ShowBase ShowBase)
        (only (world mesh) mesh-job chunk-drawing chunk-vertices chunk-colors
              chunk-normals chunk-triangles)
        (bamboo) (bamboo mesh) (bamboo material) (bamboo texture) (bamboo shader))
(include "common.scm")

(loadPrcFileData "" "coordinate-system y-up-left\ngl-version 3 2\nwin-size 512 512\nback-buffers 0\naudio-library-name null\nsync-video false")
(define app (call/kw ShowBase (windowType "offscreen")))
(define root (attribute-ref app 'render))
(define camera (attribute-ref app 'camera))
(define win (attribute-ref app 'win))
(define gsg (call-method win 'get-gsg))
(define lens (OrthographicLens))
(call-method app 'disable-mouse)
(call-method app 'set-background-color 0.0 0.0 0.0)
(call-method (attribute-ref app 'camNode) 'set-lens lens)

;; A common diagnostic pass isolates mesh differences from game lighting,
;; water captures, weather and the many uniforms of the full terrain shader.
(define vertex "#version 150
uniform mat4 p3d_ModelViewProjectionMatrix;
in vec4 p3d_Vertex;
in vec3 p3d_Normal;
in vec4 p3d_Color;
out vec3 normal;
out vec3 pos;
out vec4 biome;
void main(){
  gl_Position = p3d_ModelViewProjectionMatrix * p3d_Vertex;
  normal = p3d_Normal;
  pos = p3d_Vertex.xyz;
  biome = p3d_Color;
}")
(define fragment "#version 150
uniform sampler2D p3d_Texture0;
uniform sampler2D rock_tex;
uniform struct { vec4 baseColor; } p3d_Material;
in vec3 pos;
in vec3 normal;
in vec4 biome;
out vec4 color;
void main(){
  vec3 n = normalize(normal);
  vec3 grass = texture(p3d_Texture0, pos.xz / 6.0).rgb;
  vec3 rock = texture(rock_tex, (pos.xz + pos.y * vec2(0.7,0.3)) / 5.0).rgb;
  vec3 ground = mix(grass, rock, smoothstep(0.12,0.48,1.0-n.y));
  ground *= mix(p3d_Material.baseColor.rgb, vec3(1.35,1.12,0.83), biome.r);
  ground = mix(ground, vec3(0.93,0.95,1.0), biome.b);
  float sun = max(dot(n, normalize(vec3(-0.6,0.8,0.4))),0.0);
  color = vec4(ground * (0.48 + 0.78 * sun),1.0);
}")
(define program (make-shader vertex fragment))
(define surface (make-material "soil" (base-color 0.96 1.0 0.90 1.0)))
(define (tile name)
  (let ((tex (load-texture (string-append (vector-ref argv 1) "/" name))))
    (set-texture-sampling! tex 'repeat 'trilinear)
    tex))
(define grass (tile "grass.png"))
(define rock (tile "rock.png"))

(define (frame! path)
  (let* ((bounds (call-method path 'get-tight-bounds))
         (lo (getitem bounds 0)) (hi (getitem bounds 1))
         (center (call-method (call-method lo '__add__ hi) '__mul__ 0.5))
         (span (call-method (call-method hi '__sub__ lo) 'length))
         (x (attribute-ref center 'x)) (y (attribute-ref center 'y)) (z (attribute-ref center 'z)))
    (call-method lens 'set-film-size span span)
    (call-method camera 'set-pos (+ x 36.0) (+ y 65.0) (- z 54.0))
    (call-method camera 'look-at x y z)))

(define (capture path bamboo? file)
  (let ((image (PNMImage)))
    (if bamboo?
        (begin
          (frame! path)
          (set-material! path surface)
          (set-texture! path grass)
          (set-shader-input! path "rock_tex" rock)
          (set-shader! path program gsg))
        (begin
          (call-method path 'set-material surface)
          (call-method path 'set-texture grass)
          (call-method path 'set-shader-input "rock_tex" rock)
          (call-method path 'set-shader program)))
    (call-method (attribute-ref app 'graphicsEngine) 'render-frame)
    (unless (call-method win 'get-screenshot image) (error "capture failed"))
    (remove-node! path)
    (unless (and (= 512 (call-method image 'get-x-size)) (= 512 (call-method image 'get-y-size)))
      (error "expected a 512 by 512 render target"))
    (unless (call-method image 'write (Filename (str file))) (error "image write failed" file))
    image))

(define (verify-pixels! a b)
  (let ((lit 0))
    (do ((y 0 (+ y 1))) ((= y 512))
      (do ((x 0 (+ x 1))) ((= x 512))
        (unless (equal? (call-method a 'get-xel x y) (call-method b 'get-xel x y))
          (error "different pixel" x y))
        (when (positive? (call-method a 'get-green-val x y)) (set! lit (+ lit 1)))))
    (when (zero? lit) (error "empty terrain image"))
    (report "matching pixels" (* 512 512) "lit" lit)))

(define (floats values)
  (if (f64vector? values) (vector->f32vector (f64vector->vector values)) values))

(define (compare! cx cz detail)
  (let* ((data (car (mesh-job 4242 cx cz detail '() '())))
         (drawing (chunk-drawing data))
         (positions (if drawing (car drawing) (floats (chunk-vertices data))))
         (normals (if drawing (cadr drawing) (chunk-normals data)))
         (colors (if drawing (list-ref drawing 2) (floats (chunk-colors data))))
         (uvs (and drawing (list-ref drawing 3)))
         (indices (if drawing (list-ref drawing 4) (chunk-triangles data)))
         (prefix (string-append "dist/terrain/" (number->string cx) "_" (number->string cz)
                                "_" (symbol->string detail)))
         (before (call-method root 'get-num-children)))
    (define (candidate!)
      (let ((shape (if uvs
                       (make-geometry positions indices (mesh-normals normals)
                                      (mesh-colors colors) (mesh-uvs uvs))
                       (make-geometry positions indices (mesh-normals normals) (mesh-colors colors)))))
        (attach-geometry! root "ground" shape)))
    (define (reference!)
      (let ((path (if uvs
                      (call/kw Mesh (vertices positions normals normals colors colors uvs uvs triangles indices))
                      (call/kw Mesh (vertices positions normals normals colors colors triangles indices)))))
        (call-method path 'reparent-to root)
        path))
    (report cx cz detail (if drawing 'surface 'grid)
            (quotient (f32vector-length positions) 3) "vertices"
            (quotient (u32vector-length indices) 3) "triangles")
    (verify! (candidate!) (reference!)
             (if uvs '("vertex" "normal" "color" "texcoord") '("vertex" "normal" "color")))
    (let* ((a (capture (candidate!) #t (string-append prefix "_bamboo.png")))
           (b (capture (reference!) #f (string-append prefix "_ursina.png"))))
      (verify-pixels! a b))
    (do ((run 1 (+ run 1))) ((> run 3))
      (measure "CPU build, attach, remove (microseconds): Bamboo vs Ursina" 50
        (lambda () (remove-node! (candidate!)))
        (lambda () (remove-node! (reference!)))))
    (unless (= before (call-method root 'get-num-children)) (error "leaked paths"))))

(dynamic-wind
  (lambda () #f)
  (lambda ()
    (report "seed 4242" (call-method gsg 'get-driver-renderer) "median p95")
    (compare! 0 0 'detail)
    (compare! 0 4 'detail)
    (compare! -21 -49 'detail)
    (compare! 0 0 'distant))
  (lambda () (call-method app 'destroy)))
