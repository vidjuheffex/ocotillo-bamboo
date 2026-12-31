;;> Theme-aware, lazily rasterized icons.
(define-library (bamboo icons)
  (export icon icon-set icon-names)
  (import (scheme base) (bamboo private icons) (only (bamboo theme) widget-theme))
  (begin (define (icon props) (icon-node (widget-theme) props))))
