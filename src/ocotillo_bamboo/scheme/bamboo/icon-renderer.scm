;; Keep raster data scoped to a UI mounter. Colors are applied by the
;; surface node, so a hover or palette change reuses the same texture.
(define (read-icon source pixels)
  (define file
    (if (symbol? source)
        (let ((files (attribute-ref (import-module "importlib.resources") 'files)))
          (str (call-method (files "ocotillo_bamboo") 'joinpath "icons"
                            (string-append (symbol->string source) ".svg"))))
        (str source)))
  (define image ((core 'PNMImage)))
  (define tex ((core 'Texture) file))
  (define sampler (core 'SamplerState))
  (define svg? (string-ci=? ".svg" (substring file (- (string-length file) 4) (string-length file))))
  (unless
    (if svg?
        (let* ((raster (attribute-ref (import-module "resvg_py") 'svg_to_bytes))
               (null (attribute-ref (import-module "builtins") 'None))
               (raw (raster null file null #t #f pixels pixels null 96. "svg { color: white; }")))
          (call-method image 'read ((core 'StringStream) raw) "icon.png"))
        (call-method image 'read (call-method (core 'Filename) 'from-os-specific file)))
    (error "could not decode icon" file))
  (unless (and (= pixels (call-method image 'get-x-size)) (= pixels (call-method image 'get-y-size)))
    (let ((scaled ((core 'PNMImage) pixels pixels (call-method image 'get-num-channels))))
      (call-method scaled 'quick-filter-from image)
      (set! image scaled)))
  (unless (call-method tex 'load image) (error "could not upload icon" file))
  (call-method tex 'set-wrap-u (attribute-ref sampler 'WM-clamp))
  (call-method tex 'set-wrap-v (attribute-ref sampler 'WM-clamp))
  (call-method tex 'set-minfilter (attribute-ref sampler 'FT-linear))
  (call-method tex 'set-magfilter (attribute-ref sampler 'FT-linear))
  tex)
;; TinyDisplay only accepts power-of-two textures.
(define (cached-icon cache source extent pot?)
  (define pixels
    (let loop ((side 1))
      (cond ((not pot?) extent) ((>= side extent) side) (else (loop (* side 2))))))
  (let ((k (cons source pixels)))
    (or (hash-table-ref/default cache k #f)
        (let ((tex (read-icon source pixels)))
          (when (>= (hash-table-size cache) 256) (hash-table-clear! cache))
          (hash-table-set! cache k tex)
          tex))))
