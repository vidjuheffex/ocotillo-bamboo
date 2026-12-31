(define-library (bamboo shader-source)
  (export shader-source with-shader-source-observer)
  (import (scheme base) (ocotillo python) (only pathlib Path)
          (rename (only re compile) (compile pattern)))
  (begin
    ;; Report reads before opening files so a watcher can also notice
    ;; the creation of a missing include. Generated sources have no path.
    (define observer (make-parameter #f))
    (define (with-shader-source-observer observe thunk)
      (parameterize ((observer observe)) (thunk)))
    ;; Match comments first so examples inside them stay verbatim.
    (define directive
      (pattern "(?m)/\\*[\\s\\S]*?\\*/|//[^\\n]*|^[ \\t]*#[ \\t]*include[ \\t]*\"([^\"\\r\\n]+)\""))
    (define identifier (pattern "[A-Za-z_][A-Za-z_0-9]*"))
    (define version-line (pattern "\\A[ \\t]*#[ \\t]*version[ \\t]+[^\\n]+\\n"))
    (define (flag-line name)
      (when (none? (call-method identifier 'fullmatch (str name)))
        (error "invalid shader flag" name))
      (string-append "#define " name "\n"))

    ;; Generated files use root-relative names. Resolve each occurrence
    ;; independently because a repeated include may be under another #if.
    (define (shader-source directory entry generated flags)
      (define root (call-method (Path (str directory)) 'resolve))
      (define (expand parent name stack)
        (let ((path (call-method (call-method parent 'joinpath (str name)) 'resolve)))
          (unless (call-method path 'is-relative-to root)
            (error "shader path outside source directory" name))
          (let* ((key (call-method (call-method path 'relative-to root) 'as-posix))
                 (generator (assoc key generated)))
            (when (member key stack) (error "shader include cycle" key))
            (call-method directive 'sub
              (lambda (match)
                (let ((target (call-method match 'group 1)))
                  (if (none? target) (call-method match 'group 0)
                      (expand (attribute-ref path 'parent) target (cons key stack)))))
              (if generator (str ((cdr generator)))
                  (begin
                    (when (observer) ((observer) (str path)))
                    (call-method path 'read-text)))))))
      (let ((source (expand root entry '())))
        (if (null? flags) source
            (let ((version (call-method version-line 'match source)))
              (when (none? version) (error "flags require a leading #version" entry))
              (string-append (call-method version 'group 0)
                             (apply string-append (map flag-line flags))
                             (substring source (call-method version 'end) (string-length source)))))))))
