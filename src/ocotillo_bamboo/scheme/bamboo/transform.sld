(define-library (bamboo transform)
  (export set-position! set-hpr! set-scale!)
  (import (scheme base) (ocotillo python) (only importlib import-module))
  (begin
    ;; Resolve NodePath methods on first use, not import, so (bamboo) stays
    ;; headless. Unbound methods skip a name conversion and lookup per call.
    ;; Calls stay out of tail position to avoid a trampoline per transform.
    (define loaded #f)
    (define empty-path? #f)
    (define set-pos #f)
    (define set-hpr #f)
    (define set-scale #f)
    (define (load-methods!)
      (let ((path (attribute-ref (import-module "panda3d.core") 'NodePath)))
        (set! empty-path? (attribute-ref path 'is-empty))
        (set! set-pos (attribute-ref path 'set-pos))
        (set! set-hpr (attribute-ref path 'set-hpr))
        (set! set-scale (attribute-ref path 'set-scale))
        (set! loaded #t)))

    ;; All transforms use the parent's coordinates and the host's axes.
    (define (check-path node)
      (unless loaded (load-methods!))
      (when (empty-path? node) (error "empty transform target")))

    (define (set-position! node x y z)
      (check-path node)
      (set-pos node x y z)
      node)

    (define (set-hpr! node heading pitch roll)
      (check-path node)
      (set-hpr node heading pitch roll)
      node)

    (define (set-scale! node x y z)
      (check-path node)
      (set-scale node x y z)
      node)))
