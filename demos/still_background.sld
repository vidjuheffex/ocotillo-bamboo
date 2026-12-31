;; Run make repl, then try 0.35 0.48 0.52 here and save. Bamboo
;; discovers this module through the import in still_style.sld.
(define-library (still background)
  (export paint-background!)
  (import (scheme base) (ocotillo python))
  (begin
    (define (paint-background! host)
      (call-method host 'set-background-color 0.97 0.95 0.89))))
