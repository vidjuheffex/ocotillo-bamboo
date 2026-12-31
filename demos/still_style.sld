;; In make repl, change the heading from 0 to 35 and save. Editing
;; still_background.sld also reloads this module through its import below.
(define-library (still style)
  (export style-still!)
  (import (scheme base) (ocotillo python) (still background))
  (begin
    ;; Keep this module free of setup side effects. The application owns
    ;; the objects and calls the new procedure once per successful edit.
    (define (style-still! host root)
      (paint-background! host)
      (call-method root 'set-h 0))))
