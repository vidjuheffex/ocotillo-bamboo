;; Scene operations can be imported before the host loads Panda3D.
(define-library (bamboo)
  (export make-scene scene? scene-root scene-disposed? on-dispose! dispose!
          attach-node! remove-node! set-position! set-hpr! set-scale!)
  (import (bamboo scene) (bamboo transform)))
