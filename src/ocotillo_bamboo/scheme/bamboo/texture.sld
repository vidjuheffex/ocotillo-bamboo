(define-library (bamboo texture)
  (export make-texture load-texture set-texture-sampling! set-texture! clear-texture!)
  (import (scheme base) (ocotillo python) (only builtins bytes)
          (only panda3d.core Filename SamplerState Texture TextureStage)
          (bamboo binding))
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

    (define (set-texture! path tex)
      (check-path path)
      (check-resource tex Texture)
      (call-method path 'set-texture tex))

    (define (clear-texture! path)
      (check-path path)
      (call-method path 'clear-texture (call-method TextureStage 'get-default)))))
