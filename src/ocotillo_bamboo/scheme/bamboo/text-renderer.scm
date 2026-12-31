;; This file is included by (bamboo ui). No graphics imports at library
;; load time. A view chooses its text renderer once, before layout starts.
;;> Choose auto, bitmap or classic when mounting a UI.
(define ui-text-mode
  (make-parameter 'auto
    (lambda (mode)
      (unless (memq mode '(auto bitmap classic)) (error "unknown UI text mode" mode))
      mode)))

;; The stock OpenGL context on macOS accepts GLSL 1.20. A core profile
;; needs the newer attribute, varying and output declarations instead.
(define (coverage-shader gsg)
  (define shader (core 'Shader))
  (define major (call-method gsg 'get-driver-version-major))
  (define modern? (>= major 3))
  (define version
    (cond ((not modern?) "#version 120\n")
          ((and (= major 3) (< (call-method gsg 'get-driver-version-minor) 2)) "#version 130\n")
          (else "#version 150\n")))
  (define vertex
    (string-append version
      (if modern? "#define INPUT in\n#define PASS out\n" "#define INPUT attribute\n#define PASS varying\n")
      "uniform mat4 p3d_ModelViewProjectionMatrix;
INPUT vec4 p3d_Vertex;
INPUT vec4 p3d_Color;
INPUT vec2 p3d_MultiTexCoord0;
PASS vec2 uv;
PASS vec4 ink;
void main() {
  gl_Position = p3d_ModelViewProjectionMatrix * p3d_Vertex;
  uv = p3d_MultiTexCoord0;
  ink = p3d_Color;
}"))
  (define fragment
    (string-append version
      (if modern? "#define PASS in\n#define SAMPLE texture\nout vec4 result;\n"
          "#define PASS varying\n#define SAMPLE texture2D\n#define result gl_FragColor\n")
      "uniform sampler2D p3d_Texture0;
uniform vec4 p3d_ColorScale;
PASS vec2 uv;
PASS vec4 ink;
void main() {
  // Integrate the glyph over one output pixel. Separate taps keep the
  // stems of small letters stable when they land between atlas texels.
  // Limit the outermost tap to 2.5 texels even on a tiny canvas.
  vec2 limit = vec2((2.5 / 0.375) / 512.0);
  vec2 dx = clamp(dFdx(uv), -limit, limit);
  vec2 dy = clamp(dFdy(uv), -limit, limit);
  float alpha = 0.0;
  for (int y = 0; y < 4; ++y) {
    for (int x = 0; x < 4; ++x) {
      vec2 stepUV = (float(x) - 1.5) * dx + (float(y) - 1.5) * dy;
      alpha += SAMPLE(p3d_Texture0, uv + 0.25 * stepUV).a;
    }
  }
  result = ink * p3d_ColorScale * vec4(1.0, 1.0, 1.0, alpha / 16.0);
}"))
  (let ((program (call-method shader 'make (attribute-ref shader 'SL-GLSL)
                              (str vertex) (str fragment))))
    (and (not (none? program))
         (not (none? (call-method program 'prepare-now (call-method gsg 'get-prepared-objects) gsg)))
         (not (call-method program 'get-error-flag))
         program)))

;; Use stock text on unsupported contexts, including the headless software
;; renderer. Shader preparation happens once on the owning graphics context.
(define (text-shader output)
  (and (eq? (ui-text-mode) 'auto) (not (string=? platform "emscripten"))
       (let ((gsg (call-method output 'get-gsg)))
         (and (call-method gsg 'get-supports-glsl)
              (>= (call-method gsg 'get-driver-version-major) 2)
              (guard (reason (else #f)) (coverage-shader gsg))))))

(define (text-face app shader . paths)
  (define filename
    (cond ((null? paths) (font-filename))
          ((integer? (car paths)) (font-filename (car paths)))
          (else (call-method (core 'Filename) 'from-os-specific (str (car paths))))))
  (if shader
      ;; Keep the same FreeType raster size as Panda's default 40 x 2.
      ;; Store all 80 pixels and filter at draw time. A private font keeps
      ;; these changes out of the host's shared font pool.
      (let ((font ((core 'DynamicTextFont) filename)))
        (unless (call-method font 'is-valid) (error "could not load UI font"))
        (call-method font 'set-pixels-per-unit 80)
        (call-method font 'set-scale-factor 1)
        (call-method font 'set-page-size 512 512)
        ;; Leave one texel of transparent border on the quad and reserve
        ;; the other three for the filter, away from the next glyph.
        (call-method font 'set-texture-margin 4)
        (call-method font 'set-poly-margin -3.)
        font)
      (call-method (attribute-ref (application-host app) 'loader) 'load-font (str filename))))
