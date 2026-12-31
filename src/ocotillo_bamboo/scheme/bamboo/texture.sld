(define-library (bamboo texture)
  (export make-texture load-texture set-texture-sampling! set-texture! clear-texture!
          texture-resource sampling anisotropy texture-wrap)
  (import (scheme base) (ocotillo python) (only builtins bytes)
          (only panda3d.core Filename SamplerState Texture TextureStage StringStream PNMImage)
          (only pathlib Path) (bamboo resources) (bamboo binding))
  (begin
    ;; Rows go from bottom to top. Let Panda convert RGBA into its native order.
    (define (make-texture name width height pixels)
      (unless (and (exact-integer? width) (positive? width)
                   (exact-integer? height) (positive? height)
                   (bytevector? pixels) (= (bytevector-length pixels) (* width height 4)))
        (error "expected positive dimensions and four bytes per pixel" width height))
      (let ((tex (Texture (str name))))
        (call-method tex 'setup-2d-texture width height
                     (attribute-ref Texture 'T-unsigned-byte) (attribute-ref Texture 'F-rgba8))
        (call-method tex 'set-ram-image-as (bytes pixels) "RGBA")
        tex))

    ;; Independent loads can use different wrap and filter settings.
    (define (load-texture path)
      (let ((tex (Texture)) (file (call-method Filename 'from-os-specific (str path))))
        (unless (call-method tex 'read file) (error "could not read texture" path))
        tex))

    (define (set-texture-sampling! tex wrap filter)
      (check-resource tex Texture)
      (let ((mode (case wrap
                    ((repeat) (attribute-ref SamplerState 'WM-repeat))
                    ((clamp) (attribute-ref SamplerState 'WM-clamp))
                    (else (error "unknown texture wrap" wrap))))
            (sample (case filter
                      ((nearest) (attribute-ref SamplerState 'FT-nearest))
                      ((linear) (attribute-ref SamplerState 'FT-linear))
                      ((trilinear) (attribute-ref SamplerState 'FT-linear-mipmap-linear))
                      (else (error "unknown texture filter" filter)))))
        (call-method tex 'set-wrap-u mode)
        (call-method tex 'set-wrap-v mode)
        (call-method tex 'set-minfilter sample)
        (call-method tex 'set-magfilter
                     (if (eq? filter 'trilinear) (attribute-ref SamplerState 'FT-linear) sample))))

    (define-record-type <sampler-option>
      (setting name data) option? (name name) (data data))
    (define (sampling v)
      (unless (memq v '(nearest linear trilinear)) (error "invalid texture sampling" v))
      (setting 'filter v))
    (define (texture-wrap v)
      (unless (memq v '(repeat clamp)) (error "invalid texture wrap" v))
      (setting 'wrap v))
    (define (anisotropy v)
      (unless (and (exact-integer? v) (> v 0)) (error "invalid anisotropy" v))
      (setting 'anisotropy v))
    ;;> Read file bytes off-thread during prefetch. Decode and upload
    ;;> on the scene thread, keeping distinct sampler choices independent.
    (define (texture-resource path . options)
      (define settings '())
      (define (get k fallback)
        (let ((pair (assq k settings))) (if pair (cdr pair) fallback)))
      (unless (and (string? path) (positive? (string-length path))) (error "expected texture path"))
      (for-each
        (lambda (o)
          (unless (and (option? o) (not (assq (name o) settings))) (error "invalid sampler option"))
          (set! settings (cons (cons (name o) (data o)) settings)))
        options)
      (let ((file (str (call-method (Path path) 'absolute)))
            (wrap (get 'wrap 'repeat)) (filter (get 'filter 'linear)) (degree (get 'anisotropy 1)))
        (resource (list 'texture file wrap filter degree)
          (lambda () (call-method (Path file) 'read-bytes))
          (lambda (raw)
            (let ((image (PNMImage)) (tex (Texture file)))
              (unless (and (call-method image 'read (StringStream raw) file)
                           (call-method tex 'load image))
                (error "cannot decode texture" file))
              (set-texture-sampling! tex wrap filter)
              (call-method tex 'set-anisotropic-degree degree)
              tex))
          (lambda (tex) (call-method tex 'get-ram-image-size))
          ;; Panda retains a texture while a render state references it.
          (lambda (tex) #f))))

    (define (set-texture! path tex)
      (check-path path)
      (check-resource tex Texture)
      (call-method path 'set-texture tex))

    (define (clear-texture! path)
      (check-path path)
      (call-method path 'clear-texture (call-method TextureStage 'get-default)))))
