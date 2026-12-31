;; Shared by the UI and diagnostics. Panda's loader needs a string in
;; Panda syntax, while DynamicTextFont takes the Filename itself.
(define (font-filename)
  (let ((filename (core 'Filename)))
    (if (string=? platform "emscripten")
        (filename "LexendDeca.ttf")
        (let* ((files (attribute-ref (import-module "importlib.resources") 'files))
               (path (call-method (files "ocotillo_bamboo") 'joinpath "fonts" "LexendDeca.ttf")))
          (call-method filename 'from-os-specific (str path))))))
