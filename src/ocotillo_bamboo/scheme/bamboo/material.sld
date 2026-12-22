(define-library (bamboo material)
  (export make-material base-color roughness metallic set-material! clear-material!)
  (import (scheme base) (ocotillo python) (only panda3d.core Material)
          (bamboo binding))
  (begin
    (define-record-type <property>
      (property setter value) property?
      (setter property-setter)
      (value property-value))

    (define (unit x)
      (unless (and (real? x) (<= 0 x 1)) (error "expected a value from 0 to 1" x))
      (inexact x))

    (define (base-color r g b a)
      (property 'set-base-color (make-tuple (unit r) (unit g) (unit b) (unit a))))
    (define (roughness value) (property 'set-roughness (unit value)))
    (define (metallic value) (property 'set-metallic (unit value)))

    (define (make-material name . properties)
      (let ((surface (Material (str name))))
        (let loop ((remaining properties) (seen '()))
          (if (null? remaining) surface
              (let ((option (car remaining)))
                (unless (property? option) (error "unknown material property" option))
                (let ((setter (property-setter option)))
                  (when (memq setter seen) (error "duplicate material property" setter))
                  (call-method surface setter (property-value option))
                  (loop (cdr remaining) (cons setter seen))))))))

    (define (set-material! path surface)
      (check-path path)
      (check-resource surface Material)
      (call-method path 'set-material surface))

    (define (clear-material! path)
      (check-path path)
      (call-method path 'clear-material))))
