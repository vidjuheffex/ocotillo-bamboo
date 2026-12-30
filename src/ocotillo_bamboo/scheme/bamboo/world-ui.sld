;;> Project local 3D points into the logical canvas of a full-window UI.
(define-library (bamboo world-ui)
  (export world-anchor project-anchor place-world-anchor!)
  (import (scheme base) (scheme cxr) (scheme inexact) (ocotillo python)
          (only importlib import-module) (bamboo application) (bamboo layout) (bamboo ui))
  (begin
    (define-record-type <anchor>
      (make-anchor target local projected) anchor?
      (target target) (local local) (projected projected))
    ;;> Borrow a target NodePath and a point in its own coordinate system.
    (define (world-anchor path x y z)
      (for-each (lambda (v) (unless (and (real? v) (finite? v)) (error "invalid anchor offset")))
                (list x y z))
      (let ((point (attribute-ref (import-module "panda3d.core") 'Point3)))
        (make-anchor path (point x y z) (point))))
    ;;> Return top-left logical coordinates or #f outside the camera frustum.
    (define (project-anchor anchor camera lens width height)
      (let ((path (target anchor)) (p (projected anchor)))
        (and (not (call-method path 'is-empty))
             (call-method lens 'project (call-method camera 'get-relative-point path (local anchor)) p)
             (<= -1. (call-method p 'get-z) 1.)
             (list (* width .5 (+ 1. (call-method p 'get-x)))
                   (* height .5 (- 1. (call-method p 'get-y)))))))
    ;;> Move the bottom center of a keyed, noninteractive label. Call after
    ;;> painting and whenever the target or camera changes. No relayout.
    (define (place-world-anchor! app ui key anchor)
      (let* ((tree (ui-layout ui)) (path (ui-node ui key))
             (item (and tree path (find-placement tree key))))
        (and item
             (let* ((canvas (placement-rect tree)) (r (placement-rect item))
                    (camera (attribute-ref (application-host app) 'cam))
                    (xy (project-anchor anchor camera (application-lens app)
                                        (caddr canvas) (cadddr canvas))))
               (if xy
                   (let ((x (- (car xy) (car r) (* .5 (caddr r))))
                         (y (- (+ (cadr r) (cadddr r)) (cadr xy)))
                         (core (import-module "panda3d.core")))
                     (if (= ((attribute-ref core 'getDefaultCoordinateSystem))
                            (attribute-ref core 'CS-yup-left))
                         (call-method path 'set-pos x y 0.)
                         (call-method path 'set-pos x 0. y))
                     (call-method path 'show))
                   (call-method path 'hide))
               xy))))))
