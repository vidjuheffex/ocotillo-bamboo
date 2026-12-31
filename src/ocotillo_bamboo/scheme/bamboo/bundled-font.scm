;; Shared by the UI and diagnostics. Panda's loader needs a string in
;; Panda syntax, while DynamicTextFont takes the Filename itself.
(define (font-filename . weight)
  (let ((filename (core 'Filename))
        (name (case (and (pair? weight) (car weight))
                ((500) "LexendDeca-500.ttf")
                ((600) "LexendDeca-600.ttf")
                ((700) "LexendDeca-700.ttf")
                (else "LexendDeca.ttf"))))
    (if (string=? platform "emscripten")
        (filename name)
        (let* ((files (attribute-ref (import-module "importlib.resources") 'files))
               (path (call-method (files "ocotillo_bamboo") 'joinpath "fonts" name)))
          (call-method filename 'from-os-specific (str path))))))
