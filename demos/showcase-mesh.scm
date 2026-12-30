;; From chunk data to Panda nodes
;; Start at survey! to see the 16 terrain jobs. Each job contributes
;; geometry packets for install! and a block of samples for the shaders.
;; A 4 by 4 tile with a 33 by 33 block reserved for each chunk, as
;; specified by ground_survey.glsl. Even a coarse block keeps its stride.
(define packets '())

;; Some game channels arrive as doubles. Convert those once so repeated
;; installs use the same single-precision vertex buffers.
(define (floats values)
  (if (f64vector? values) (vector->f32vector (f64vector->vector values)) values))

;; Ground, vegetation and water store their channels in different orders.
;; Normalize each nonempty mesh into the argument order of draw below.
;; Keep the chunk origin separate so vertices stay in local coordinates.
(define (collect! cx cz data)
  (define meta (chunk-metadata data))
  (define drawing (chunk-drawing data))
  (define vegetation (chunk-plant-mesh data))
  (define sheet (chunk-water data))
  (define (add layer pos normals colors uv faces)
    (when (positive? (u32vector-length faces))
      (set! packets (cons (list layer (* cx CHUNK-SIZE) (* cz CHUNK-SIZE)
                                 (floats pos) normals (floats colors)
                                 (and uv (positive? (f32vector-length uv)) uv) faces)
                           packets))))
  (define (river mesh)
    (when mesh
      (add water (car mesh) (list-ref mesh 2) (cadr mesh) (list-ref mesh 3) (list-ref mesh 4))))
  ;; Prefer the drawing mesh when provided. Otherwise use the chunk's
  ;; basic terrain triangles without a texture coordinate channel.
  (if drawing
      (add ground (car drawing) (cadr drawing) (list-ref drawing 2)
           (list-ref drawing 3) (list-ref drawing 4))
      (add ground (chunk-vertices data) (chunk-normals data)
           (chunk-colors data) #f (chunk-triangles data)))
  (when vegetation
    (add plants (car vegetation) (cadr vegetation) (list-ref vegetation 2)
         (list-ref vegetation 4) (list-ref vegetation 3)))
  ;; The water sheet can share terrain indices. Channels and underground
  ;; water can also contribute their own meshes independently.
  (when sheet
    (let ((surface (survey-water-surface meta)))
      (if surface (river surface)
          (add water (car sheet) (survey-flow meta) (cadr sheet) #f (chunk-triangles data)))))
  (river (survey-channel meta))
  (river (survey-gallery-water meta)))

;; The survey texture is a 4 by 4 atlas of 33-sample squares. Each texel
;; holds four 32-bit floats, so the copy offsets below count 16 bytes per
;; texel. The shader also needs the actual sample count for each square.
(define (survey!)
  (define first-x -5)
  (define first-z -3)
  (define atlas (Texture "river survey"))
  (define samples (make-bytevector (* 16 132 132) 0))
  (define sides (make-vector 16 0.0))
  (do ((i 0 (+ i 1))) ((= i 4))
    (do ((j 0 (+ j 1))) ((= j 4))
      (let* ((cx (+ first-x i)) (cz (+ first-z j))
             (data (car (mesh-job 4242 cx cz 'detail '() '())))
             (meta (chunk-metadata data))
             (block (bytearray (or (survey-ground-samples meta)
                                    (pack-ground-survey (survey-stage meta) (survey-hollows meta)
                                                        (survey-roof-light meta)))))
             (side (if (> (len block) (* 16 81)) 33 9))
             (row (* 16 side)))
        (collect! cx cz data)
        (vector-set! sides (+ (* i 4) j) (inexact side))
        ;; Copy one source row at a time. A coarse row has only 9 texels,
        ;; but the next destination row is always 132 texels away.
        (do ((b 0 (+ b 1))) ((= b side))
          (bytevector-copy! samples (* 16 (+ (* 132 (+ (* 33 j) b)) (* 33 i)))
                            block (* row b) (* row (+ b 1)))))))
  (call-method atlas 'setup-2d-texture 132 132 (attribute-ref Texture 'T-float)
               (attribute-ref Texture 'F-rgba32))
  (call-method atlas 'set-ram-image (bytes samples))
  (set-texture-sampling! atlas 'clamp 'linear)
  (set-shader-input! landscape "stage_origin" (* first-x CHUNK-SIZE) (* first-z CHUNK-SIZE) 2.0)
  (set-shader-input! landscape "stage_map" atlas)
  (set-shader-input! landscape "survey_sides" (apply Mat4 (vector->list sides)))
  (report "16 chunks," (length packets) "meshes"))

;; Bamboo's upload path. Only advertise the channels this packet has.
(define (build! layer pos normals colors uv faces)
  (attach-geometry! layer "patch"
    (apply make-geometry pos faces (mesh-colors colors)
           (append (if normals (list (mesh-normals normals)) '())
                   (if uv (list (mesh-uvs uv)) '())))))

;; Swap the attach! procedure to compare upload implementations without
;; changing placement. Apply each chunk's X and Z offset exactly once.
(define (install! attach!)
  (define (draw layer x z pos normals colors uv faces)
    (let ((node (attach! layer pos normals colors uv faces)))
      (call-method node 'set-pos x 0 z)
      (when (and (eq? layer water) uv) (call-method node 'set-two-sided #t))))
  (for-each (lambda (packet) (apply draw packet)) packets))
