(define-library (bamboo shader)
  (export make-shader set-shader! clear-shader! set-shader-input! clear-shader-input!)
  (import (scheme base) (scheme case-lambda) (ocotillo python)
          (only panda3d.core Shader) (bamboo binding))
  (begin
    (define (source text)
      (unless (and (string? text) (positive? (string-length text)))
        (error "expected nonempty GLSL source"))
      (str text))

    ;; Keep version directives and feature selection with the source author.
    (define (make-shader vertex fragment)
      (let ((program (call-method Shader 'make (attribute-ref Shader 'SL-GLSL)
                                  (source vertex) (source fragment))))
        (when (or (none? program) (call-method program 'get-error-flag))
          (error "could not create GLSL program"))
        program))

    (define (check-program path program)
      (check-path path)
      (check-resource program Shader)
      (when (call-method program 'get-error-flag) (error "invalid shader")))

    ;; For a live replacement, prepare on the host's current graphics
    ;; context before touching the path. The two-argument form is deferred.
    (define set-shader!
      (case-lambda
        ((path program)
         (check-program path program)
         (call-method path 'set-shader program))
        ((path program gsg)
         (check-program path program)
         (let ((context (call-method program 'prepare-now
                                     (call-method gsg 'get-prepared-objects) gsg)))
           (when (or (none? context) (call-method program 'get-error-flag))
             (error "GLSL preparation failed")))
         (call-method path 'set-shader program))))

    (define (clear-shader! path)
      (check-path path)
      (call-method path 'clear-shader))

    (define (input-name name)
      (unless (and (string? name) (positive? (string-length name)))
        (error "expected a shader input name" name))
      (str name))

    (define (set-shader-input! path name value . more)
      (check-path path)
      (call-method path 'set-shader-input (input-name name)
        (if (null? more) value (apply make-tuple value more))))

    (define (clear-shader-input! path name)
      (check-path path)
      (call-method path 'clear-shader-input (input-name name)))))
