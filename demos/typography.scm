;; Run make typography. Space exchanges the first two rows in place.
;; Press T to reverse contrast or F to shift each sample by half a pixel.
;; All four rows use Lexend Deca. The first two are actual Bamboo views.
;; The two distance fields below are experiments local to this demo.
(import (scheme base) (scheme cxr) (scheme process-context) (scheme write)
        (ocotillo python) (reactive)
        (only panda3d.core TextNode TextFont DynamicTextFont Filename PNMImage loadPrcFileData)
        (bamboo application) (bamboo scene) (bamboo screen) (bamboo ui) (bamboo layout)
        (bamboo input) (bamboo shader))
(define checking? (member "--check" (command-line)))
(define smoke? (member "--smoke" (command-line)))
(loadPrcFileData "" "gl-version 3 2\naudio-library-name null")
(when checking? (loadPrcFileData "" "back-buffers 0"))
(define app (make-application (size 1080 716) (title "Bamboo   /   Typography")
              (output-mode (if checking? 'offscreen 'onscreen))))
(define-reactive reverse? #f)
(define-reactive light? #f)
(define-reactive shifted? #f)
(define (tone night day) (if light? day night))
(define (ink) (tone "#f5f7ff" "#172331"))
(define (muted) (tone "#a3b7ca" "#526372"))
(define (accent) (tone "#87ebca" "#006651"))
(define (row-y i) (+ 102 (* 136 i)))
;; A half framebuffer pixel is a quarter of a logical unit on a 2×
;; display. Use the actual canvas ratio so this also works after resizing.
(define (sample-origin w)
  (+ (/ (- w 1080) 2)
     (if shifted? (/ (* .5 w) (max 1 (call-method (application-output app) 'get-fb-x-size))) 0.)))
;; Each line specifies a logical size, left edge and top offset in the row.
;; The same strings and positions feed every rendering method.
(define samples
  '((12 224 14 "Willow bow    +2 Agility    0123456789    89% HP")
    (14 224 39 "Frostline Pass    /    Attack  8    Defense  7")
    (16 224 66 "Gear locker    0123456789    03 / 12")
    (20 224 93 "The quick brown fox jumps")
    (32 638 16 "Frostline Pass")
    (56 636 54 "Embertrail")))
(define (text-at x y size value tint)
  (text value (@ (style (offset x y) (font-size size) (color tint) (width 'fit) (height 'fit)))))
(define (sample w index)
  (define origin (sample-origin w))
  (map (lambda (s)
         (text-at (+ origin (cadr s)) (+ (row-y index) (caddr s))
                  (car s) (cadddr s) (ink))) samples))
(define (classic w h) (stack (sample w (if reverse? 1 0))))
(define (board w h)
  (define left (/ (- w 1080) 2))
  (define (label x y size value tint) (text-at (+ x left) y size value tint))
  (define (panel i title detail)
    (define y (row-y i))
    (define current? (string=? title "Bamboo"))
    (list (box (@ (style (offset (+ 24 left) y) (width 1032) (height 128) (radius 12)
               (background (tone "#172635" "#ffffff"))
               (and current? (border 1 (accent))))))
          (label 46 (+ y 37) 22 title (if current? (accent) (ink)))
          (label 46 (+ y 72) 13 detail (muted))))
  (stack (@ (style (background (tone "#0c1520" "#e7edf3"))))
    (label 30 19 30 "Text rendering" (ink))
    (label 32 61 15 "Lexend Deca     /     12, 14, 16, 20, 32 and 56 units" (muted))
    (label 848 38 15 (if shifted? "Half-pixel offset" "Whole-pixel origin") (accent))
    (panel (if reverse? 1 0) "Classic" "Panda default")
    (panel (if reverse? 0 1) "Bamboo" "Filtered coverage")
    (panel 2 "SDF" "Single channel")
    (panel 3 "MSDF" "Three channels")
    (sample w (if reverse? 0 1))
    (label 32 666 15 "Space    Swap top rows         T    Contrast         F    Half-pixel shift         Esc    Exit" (muted))))

;; Distance fields store distance to the outline. The shader converts
;; distance back to opacity using the footprint of one output pixel.
(define (distance-shader multi?)
  (make-shader
    "#version 150
uniform mat4 p3d_ModelViewProjectionMatrix;
in vec4 p3d_Vertex;
in vec2 p3d_MultiTexCoord0;
out vec2 uv;
void main() {
  gl_Position = p3d_ModelViewProjectionMatrix * p3d_Vertex;
  uv = p3d_MultiTexCoord0;
}"
    (string-append "#version 150
uniform sampler2D p3d_Texture0;
uniform vec4 p3d_ColorScale;
in vec2 uv;
out vec4 result;
void main() {
"
      (if multi?
          ;; The median preserves sharp corners. The reference atlas
          ;; stores an eight-texel distance range in 1024 x 512 pixels.
          "  vec3 c = texture(p3d_Texture0, uv).rgb;
  float d = max(min(c.r,c.g), min(max(c.r,c.g),c.b));
  float w = length(dFdx(uv) * vec2(1024.,512.)) / 8.;"
          "  float d = texture(p3d_Texture0, uv).a;
  float w = length(dFdx(uv) * 512.) / 8.;")
      "
  float a = clamp((d - 0.5) / max(w,0.0001) + 0.5, 0., 1.);
  result = vec4(1.,1.,1.,a) * p3d_ColorScale;
}")))

;; These two rows have their own scene-owned layer. Neither changes the
;; font, transparency or shader of a mounted UI. Create native paths once.
(define (references! layer detector)
  (define root (attach-node! (screen-anchor layer 'top-left) "Distance fields"))
  (define loader (attribute-ref (application-host app) 'loader))
  (define sdf (DynamicTextFont (Filename "src/ocotillo_bamboo/fonts/LexendDeca.ttf")))
  (define msdf (call-method loader 'load-font "typography/reference.egg"))
  (define gsg (call-method (application-output app) 'get-gsg))
  (define (add-row i font multi?)
    (define group (attach-node! root "Reference"))
    (set-shader! group (distance-shader multi?) gsg)
    ;; Override Panda's binary threshold so partial edge coverage survives.
    (call-method group 'set-transparency #t 1)
    (for-each
      (lambda (s)
        (let* ((node (TextNode "Sample")) (path (call-method group 'attach-new-node node)))
          (call-method node 'set-font font)
          (call-method node 'set-text (str (cadddr s)))
          (call-method path 'set-scale (inexact (car s)))
          (call-method path 'set-pos (screen-position layer (inexact (cadr s))
            (- (+ (row-y i) (caddr s) (* .92 (car s))))))))
      samples))
  (call-method sdf 'set-pixels-per-unit 40)
  (call-method sdf 'set-page-size 512 512)
  (call-method sdf 'set-texture-margin 4)
  (call-method sdf 'set-poly-margin -3.)
  (call-method sdf 'set-render-mode (attribute-ref TextFont 'RM-distance-field))
  (add-row 2 sdf #f)
  (add-row 3 msdf #t)
  ;; Reposition only when the canvas or an input setting changes.
  (let ((last #f))
    (on-frame! app
      (lambda (dt)
        (let ((tree (ui-layout detector)))
          (unless (or (not tree) (eq? tree last))
            (set! last tree)
            (let* ((r (placement-rect tree)) (scale (/ 1. (cadddr r))))
              (call-method root 'set-scale scale)
              (call-method root 'set-pos
                (screen-position layer (* (sample-origin (caddr r)) scale) 0.))
              (if light? (call-method root 'set-color-scale .090 .137 .192 1.)
                  (call-method root 'set-color-scale .961 .969 1. 1.))))))
      "Position reference glyphs")))

(define (setup!)
  (define current (mount-ui! app board 1080 716 50))
  (define keys (make-keyboard app))
  (define (press key act) (bind-key! keys key (lambda (down?) (when down? (act)))))
  (unless (eq? (ui-text-method current) 'coverage)
    (error "The comparison needs a working desktop OpenGL shader"))
  (parameterize ((ui-text-mode 'classic)) (mount-ui! app classic 1080 716 51))
  (references! (make-screen-layer app 52) current)
  (press "space" (lambda () (set! reverse? (not reverse?))))
  (press "t" (lambda () (set! light? (not light?))))
  (press "f" (lambda () (set! shifted? (not shifted?))))
  (press "escape" (lambda () (request-stop! app))))

(define (capture! file)
  (step! app) (step! app)
  (let ((picture (PNMImage)))
    (unless (and (call-method (application-output app) 'get-screenshot picture)
                 (call-method picture 'write (Filename (str file))))
      (error "capture failed"))
    picture))

;; The fixed offscreen canvas gives us the same sample regions on every
;; run. Count partially covered edge pixels, allowing for GPU differences.
(define (check-pixels! picture)
  (define (count-ink x y w h low high)
    (let ((n 0))
      (do ((row y (+ row 1))) ((>= row (+ y h)) n)
        (do ((col x (+ col 1))) ((>= col (+ x w)))
          (when (< low (call-method picture 'get-red col row) high)
            (set! n (+ n 1)))))))
  (define (edges i) (count-ink 222 (+ 12 (row-y i)) 305 71 .21 .83))
  (let ((counts (map edges '(0 1 2 3))))
    (display "Partial coverage in Classic, Bamboo, SDF and MSDF rows ") (write counts) (newline)
    (unless (and (> (apply min counts) 100) (> (cadr counts) (car counts)))
      (error "missing glyphs or filtering" counts)))
  ;; The empty bands above both large labels should contain no stray
  ;; strokes from neighboring cells in the glyph atlas.
  (for-each
    (lambda (offset)
      (unless (zero? (count-ink 636 (+ (row-y 1) offset) 325 7 .14 1.1))
        (error "ink above a filtered label" offset)))
    '(10 50))
  ;; The second word of Frostline Pass must stay on the first line.
  (unless (> (count-ink 786 (+ (row-y 1) 20) 70 28 .5 1.1) 100)
    (error "fitted heading wrapped or disappeared")))
(define (check!)
  (let ((picture (capture! "dist/typography.png")))
    (when checking? (check-pixels! picture)))
  (batch (set! reverse? #t) (set! shifted? #t) (set! light? #t))
  (capture! "dist/typography-light.png"))
(dynamic-wind
  (lambda () (open-application! app))
  (lambda () (setup!) (if (or checking? smoke?) (check!) (run! app)))
  (lambda () (close-application! app)))
