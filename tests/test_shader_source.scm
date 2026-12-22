(import (scheme base) (scheme process-context) (srfi 64) (ocotillo python)
        (only tempfile TemporaryDirectory) (only pathlib Path) (bamboo shader-source))

(test-begin "shader-source")
(define results (test-runner-current))
(define temp (TemporaryDirectory))
(define parent (attribute-ref temp 'name))
(define root (str (Path parent "shaders")))
(call-method (Path root) 'mkdir)
(call-method (Path parent "main") 'write-text "outside")
(define (put file contents)
  (call-method (Path root file) 'write-text contents))

(call-method (Path root "lib") 'mkdir)
(put "main" "#version 150\n// #include \"missing\"\n#include \"lib/a\"\n#include \"lib/a\"\n")
(put "lib/a" "/*\n#include \"missing\"\n*/\n#include \"../generated\"")
(define generated (list (cons "generated" (lambda () "float n;"))))
(test-equal "relative, repeated and generated includes with comments intact"
  "#version 150\n#define WET\n// #include \"missing\"\n/*\n#include \"missing\"\n*/\nfloat n;\n/*\n#include \"missing\"\n*/\nfloat n;\n"
  (shader-source root "main" generated '("WET")))
(put "lib/a" "float k;")
(test-equal "a second load sees changed files"
  "#version 150\n// #include \"missing\"\nfloat k;\nfloat k;\n"
  (shader-source root "main" '() '()))
(test-error "require a leading version for flags" #t (shader-source root "lib/a" '() '("FLAG")))
(test-error "reject invalid flag" #t (shader-source root "main" '() '("A\n#error")))
(put "lib/a" "#include \".././main\"")
(test-error "cycle through a relative name" #t (shader-source root "main" '() '()))
(test-error "no escape through parent" #t (shader-source root "lib/../../main" '() '()))
(test-error "missing file" #t (shader-source root "never" '() '()))
(call-method temp 'cleanup)
(test-end "shader-source")
(exit (zero? (test-runner-fail-count results)))
