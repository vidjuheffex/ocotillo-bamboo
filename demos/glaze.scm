;; Run make glaze. bamboo.scm includes this file and passes the finished
;; bowl and its graphics context to the glaze! procedure. A small
;; texture supplies the motif. The shader places it on the curved surface.
;; One repeat of the painted band, in rows from the foot to the lip.
(define (band-texture)
  (let ((pixels (make-bytevector (* 16 16 4) 255)))
    (do ((y 0 (+ y 1))) ((= y 16))
      (do ((x 0 (+ x 1))) ((= x 16))
        ;; The sum of the distances along X and Y traces a diamond.
        ;; Store the center, outline and borders in the red channel.
        ;; The fragment shader reads just that channel as the amount of ink.
        (let* ((d (+ (abs (- 7.5 x)) (abs (- 7.5 y))))
               (tone (cond ((or (= y 0) (= y 15)) 160)
                           ((or (= d 6.0) (<= d 2.0)) 255)
                           (else 0))))
          (bytevector-u8-set! pixels (* 4 (+ x (* 16 y))) tone))))
    (let ((tex (make-texture "paint" 16 16 pixels)))
      (set-texture-sampling! tex 'repeat 'linear)
      tex)))

(define (glaze! bowl gsg)
  ;; The vertex shader passes the original local position and baked color
  ;; to the fragment shader. Moving the bowl moves the design with it.
  (define vertex "#version 150
uniform mat4 p3d_ModelViewProjectionMatrix;
in vec4 p3d_Vertex;
in vec4 p3d_Color;
out vec3 point;
out vec3 clay;
void main(){
  point = p3d_Vertex.xyz;
  clay = p3d_Color.rgb;
  gl_Position = p3d_ModelViewProjectionMatrix * p3d_Vertex;
}")
  ;; Read the fragment shader from h and r down. Height and radius select
  ;; the glazed surface. Angle wraps the motif 16 times around the bowl,
  ;; and band maps one strip of height onto the texture. The red component
  ;; of clay brings the original facet shading back into the painted color.
  (define fragment "#version 150
uniform struct { vec4 baseColor; } p3d_Material;
uniform sampler2D p3d_Texture0;
uniform vec3 paint;
in vec3 point;
in vec3 clay;
out vec4 color;
void main(){
  float h = point.z;
  float r = length(point.xy);
  vec3 rgb = clay;
  if (h > -0.47 && (h < 0.15 || r > 0.945)) {
    float angle = atan(point.y,point.x);
    float band = (h + 0.205) / 0.27;
    float ink = texture(p3d_Texture0,vec2(angle*16.0/6.2831853,band)).r;
    if (band < 0.0 || band > 1.0) ink = 0.0;
    float shine = pow(max(0.0,cos(angle+1.93)),42.0);
    vec3 glaze = p3d_Material.baseColor.rgb;
    glaze += vec3(0.08,0.14,0.12)*smoothstep(-0.45,0.16,h);
    rgb = mix(glaze,paint,ink) * (0.40 + 0.69*clay.r);
    rgb += 0.14*shine + 0.012*sin(h*235.0);
    if (h > 0.215 || abs(h-0.145) < 0.012) rgb = paint*clay.r;
  }
  color = vec4(rgb,1.0);
}")
  ;; Bind the base glaze, pattern mask and paint color separately. Try
  ;; changing the three paint values here to recolor the pattern and rim.
  (set-material! bowl (make-material "lagoon" (base-color 0.025 0.29 0.32 1.0)))
  (set-texture! bowl (band-texture))
  (set-shader-input! bowl "paint" 1.0 0.88 0.61)
  (set-shader! bowl (make-shader vertex fragment) gsg))
