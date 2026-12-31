(import (scheme base) (only operator eq) (scheme cxr) (scheme inexact) (scheme process-context) (srfi 64)
        (scheme vector f32) (scheme vector u32) (ocotillo python)
        (only panda3d.core NodePath CollisionNode CollisionSphere loadPrcFileData
                          getDefaultCoordinateSystem CS_yup_left)
        (bamboo scene) (bamboo mesh) (bamboo transform) (bamboo collision))
;; As in test_axes.scm, select the host convention before constructing any paths.
;; Bamboo itself must not force it. The pre-existing axis-independent solid tests
;; still use explicit XYZ rays; the asymmetric mesh below exercises +Y-up/+Z-forward.
(loadPrcFileData "" "coordinate-system y-up-left")
(define-syntax test-native
  (syntax-rules ()
    ((_ label expected actual) (test-assert label (eq expected actual)))))
(test-begin "collision")
(define results (test-runner-current))
(define host (NodePath "host"))
(define owner (make-scene host "owner"))
(define root (attach-node! host "targets"))
(define reference (attach-node! host "reference"))
(define sibling (attach-node! host "sibling"))
(define (sphere parent name x y z mask)
  (let ((node (CollisionNode name)))
    (call-method node 'add-solid (CollisionSphere 0 0 0 1))
    (call-method node 'set-into-collide-mask mask)
    (let ((path (call-method parent 'attach-new-node node)))
      (call-method path 'set-pos x y z) path)))
(define far (sphere root "far" 0 9 0 1))
(define near (sphere root "near" 0 4 0 1))
(define behind (sphere root "behind" 0 -4 0 1))
(define outside (sphere sibling "outside" 0 2 0 1))
(define high (sphere root "high" 0 6 0 #x80000000))
(define query (make-ray-query owner root reference))
(define (cast distance mask) (raycast query 0 0 0 0 1 0 distance mask))
(test-assert "query predicate" (ray-query? query))
(test-assert "open" (not (ray-query-closed? query)))
(define hit (cast 20 1))
(test-assert "hit predicate" (ray-hit? hit))
(test-native "nearest in subtree" near (ray-hit-path hit))
(test-approximate "distance" 3 (ray-hit-distance hit) 0.0001)
(test-approximate "point" 3 (attribute-ref (ray-hit-point hit) 'y) 0.0001)
(test-approximate "normal" -1 (attribute-ref (ray-hit-normal hit) 'y) 0.0001)
(test-assert "near finite miss" (not (cast 2.9 1)))
(test-assert "inclusive endpoint" (ray-hit? (cast 3 1)))
(test-assert "mask zero" (not (cast 20 0)))
(test-native "high mask bit" high (ray-hit-path (cast 20 #x80000000)))
(test-native "nonunit direction" near
  (ray-hit-path (raycast query 0 0 0 0 57 0 3 1)))
(test-native "huge direction normalized before native conversion" near
  (ray-hit-path (raycast query 0 0 0 0 1e300 0 3 1)))
(test-native "tiny direction normalized robustly" near
  (ray-hit-path (raycast query 0 0 0 0 1e-300 0 3 1)))
(test-assert "behind not hit by forward finite ray"
  (not (raycast query 0 0 0 0 1 0 2 1)))
(test-assert "sideways miss" (not (raycast query 0 0 0 1 0 0 20 1)))
(test-native "hit after miss" near (ray-hit-path (cast 20 1)))
(test-approximate "saved point independent of next cast" 3
  (attribute-ref (ray-hit-point hit) 'y) 0.0001)
;; Transform both coordinate reference and targets; distances stay in reference units.
(call-method reference 'set-pos 10 20 30)
(call-method reference 'set-h 90)
(call-method root 'set-transform (call-method reference 'get-transform))
(test-native "translated rotated reference and targets" near (ray-hit-path (cast 3 1)))
(test-approximate "transformed point in reference coordinates" 3
  (attribute-ref (ray-hit-point (cast 3 1)) 'y) 0.0001)
(test-approximate "transformed normal in reference coordinates" -1
  (attribute-ref (ray-hit-normal (cast 3 1)) 'y) 0.0001)
(call-method root 'set-scale 2 1 1)
(test-error "reject nonuniform target transform" #t (cast 20 1))
(call-method root 'set-scale 0 0 0)
(test-error "reject singular transform" #t (cast 20 1))
(call-method root 'set-scale 1 1 1)
(for-each (lambda (n) (test-error "invalid reach" #t (cast n 1)))
  (list 0 -1 +inf.0 +nan.0 1e300 1e-300))
(for-each (lambda (n) (test-error "invalid mask" #t (cast 20 n)))
  (list -1 #x100000000 1.0 0.5))
(test-error "zero direction" #t (raycast query 0 0 0 0 0 0 10 1))
(test-error "nonfinite origin" #t (raycast query +inf.0 0 0 0 1 0 10 1))
(test-error "native coordinate overflow" #t (raycast query 1e300 0 0 0 1 0 10 1))
(test-error "nonfinite direction" #t (raycast query 0 0 0 0 +nan.0 0 10 1))
(test-native "valid after errors" near (ray-hit-path (cast 3 1)))
;; Native Bamboo triangle, front-facing toward -Y.
(define triangle-root (attach-node! host "triangle-root"))
(define triangle (attach-geometry! triangle-root "triangle"
  (make-geometry (f32vector -2.0 4.0 -2.0 2.0 4.0 -2.0 0.0 4.0 2.0)
                 (u32vector 0 1 2))))
(call-method triangle 'set-collide-mask 2)
(define triangle-query (make-ray-query owner triangle-root host))
(define triangle-hit (raycast triangle-query 0 0 0 0 1 0 4 2))
(test-native "native Bamboo triangle" triangle (ray-hit-path triangle-hit))
(test-approximate "triangle distance" 4 (ray-hit-distance triangle-hit) 0.0001)
;; A labeled scalene triangle: A=(0,0,0), B=(0,2,0), C=(4,0,0).
;; Its winding faces -Z (not the optional shading normals). Unequal legs and
;; off-centre contact P=(1,0.5,0) expose axis swaps and accidental symmetry.
(test-equal "host explicitly uses Y-up-left" CS_yup_left (getDefaultCoordinateSystem))
(define coordinate-parent (attach-node! host "coordinate-parent"))
(define coordinate-pivot (attach-node! coordinate-parent "coordinate-pivot"))
(set-position! coordinate-parent 10 20 30)
(set-hpr! coordinate-parent 90 0 0)
(set-position! coordinate-pivot 2 3 4)
(define asymmetric (attach-geometry! coordinate-pivot "asymmetric-ABC"
  (make-geometry (f32vector 0.0 0.0 0.0  0.0 2.0 0.0  4.0 0.0 0.0)
                 (u32vector 0 1 2)
                 ;; Deliberately opposite: contact normals must follow winding.
                 (mesh-normals (f32vector 0.0 0.0 1.0  0.0 0.0 1.0  0.0 0.0 1.0)))))
(call-method asymmetric 'set-collide-mask 4)
;; Render culling is explicit but must not be mistaken for collision sidedness.
(call-method asymmetric 'set-two-sided #f)
(define reversed (attach-geometry! coordinate-pivot "reversed-ACB"
  (make-geometry (f32vector 0.0 0.0 0.0  0.0 2.0 0.0  4.0 0.0 0.0)
                 (u32vector 0 2 1))))
(call-method reversed 'set-collide-mask 8)
(define coordinate-query (make-ray-query owner coordinate-parent host))
(define local-query (make-ray-query owner coordinate-parent coordinate-pivot))
(define (check-vector label expected actual tolerance . offsets)
  ;; A world point goes through Panda's inverse and forward transforms.
  ;; Allow three float32 steps at each translation's scale. Subtracting
  ;; the origin later cannot restore precision lost in those transforms.
  (for-each (lambda (axis value shift)
              (test-approximate (string-append label " " (symbol->string axis))
                value (attribute-ref actual axis)
                (max tolerance (* 3.0 (expt 2 -23) (abs shift)))))
            '(x y z) expected (if (null? offsets) '(0 0 0) (car offsets))))
(define (check-contact label hit path point normal distance tolerance . offsets)
  (test-assert (string-append label " hit") (ray-hit? hit))
  ;; Keep a native miss diagnostic useful instead of aborting the whole suite.
  (when (ray-hit? hit)
    (test-native (string-append label " path") path (ray-hit-path hit))
    (apply check-vector (string-append label " point") point (ray-hit-point hit) tolerance offsets)
    (check-vector (string-append label " normal") normal (ray-hit-normal hit) 0.00001)
    (test-approximate (string-append label " distance") distance
      (ray-hit-distance hit) tolerance)))
;; Actual Panda Y-up-left heading +90 maps +Z forward to -X, keeps +Y
;; height, and maps +X right to +Z. Do not infer the sign from Z-up conventions.
;; Check explicit coordinates, not Panda-derived expected-value oracles.
(check-vector "translated rotated pivot" '(6 23 32)
  (call-method coordinate-pivot 'get-pos host) 0.00001)
(define coordinate-hit (raycast coordinate-query 10 23.5 33 -1 0 0 4 4))
(check-contact "Y-up-left translated quarter-turn" coordinate-hit asymmetric
  '(6 23.5 33) '(1 0 0) 4 0.00001)
(check-contact "same contact in parent-relative coordinates"
  (raycast local-query 1 0.5 -4 0 0 1 4 4) asymmetric
  '(1 0.5 0) '(0 0 -1) 4 0.00001)
;; Native ray/Geom tests admit both sides; winding fixes the normal, not culling.
(check-contact "native back-side contact retains winding normal"
  (raycast coordinate-query 2 23.5 33 1 0 0 4 4) asymmetric
  '(6 23.5 33) '(1 0 0) 4 0.00001)
(check-contact "reversed winding flips normal not ray admission"
  (raycast coordinate-query 10 23.5 33 -1 0 0 4 8) reversed
  '(6 23.5 33) '(-1 0 0) 4 0.00001)
(check-contact "reversed winding admits opposite front"
  (raycast coordinate-query 2 23.5 33 1 0 0 4 8) reversed
  '(6 23.5 33) '(-1 0 0) 4 0.00001)
(test-assert "clear point inside bounds but outside asymmetric triangle"
  (not (raycast coordinate-query 10 24.5 35 -1 0 0 8 4)))
(test-assert "clear +Y path does not become forward"
  (not (raycast coordinate-query 10 23.5 33 0 1 0 8 4)))
(test-assert "clear finite path stops before triangle"
  (not (raycast coordinate-query 10 23.5 33 -1 0 0 3.9 4)))
;; A reflection has equal absolute axis scales, so is a supported similarity.
;; Panda transforms the local winding normal: mirroring X changes geometric
;; world winding but does not silently reverse the native contact normal.
(set-scale! coordinate-pivot -2 2 2)
(check-contact "mirrored uniformly scaled contact"
  (raycast coordinate-query 14 24 30 -1 0 0 8 4) asymmetric
  '(6 24 30) '(1 0 0) 8 0.00001)
(check-contact "mirrored reference keeps local point normal and distance"
  (raycast local-query 1 0.5 -4 0 0 1 4 4) asymmetric
  '(1 0.5 0) '(0 0 -1) 4 0.00001)
(check-contact "mirrored back-side contact retains native normal"
  (raycast coordinate-query -2 24 30 1 0 0 8 4) asymmetric
  '(6 24 30) '(1 0 0) 8 0.00001)
(test-assert "mirrored clear point inside bounds but outside triangle"
  (not (raycast coordinate-query 14 26 26 -1 0 0 16 4)))
(check-contact "mirrored reversed winding flips native normal"
  (raycast coordinate-query 14 24 30 -1 0 0 8 8) reversed
  '(6 24 30) '(-1 0 0) 8 0.00001)
(check-contact "mirrored reversed winding opposite front"
  (raycast coordinate-query -2 24 30 1 0 0 8 8) reversed
  '(6 24 30) '(-1 0 0) 8 0.00001)
(set-scale! coordinate-pivot 1 1 1)
;; The offsets are exact powers of two. At 16384 the float32 spacing
;; is 0.001953125. Windows Panda reports about 0.00488 of Z error here.
(define far-offset '(8192 4096 -16384))
(define far-contact #f)
(for-each
  (lambda (placement offset)
    (let ((x (car offset)) (y (cadr offset)) (z (caddr offset)))
      (set-position! coordinate-parent (+ x 10) (+ y 20) (+ z 30))
      (let ((contact (raycast coordinate-query (+ x 10) (+ y 23.5) (+ z 33)
                             -1 0 0 4 4)))
        (check-contact placement contact asymmetric
          (list (+ x 6) (+ y 23.5) (+ z 33)) '(1 0 0) 4 0.004 offset)
        (when (string=? placement "far origin") (set! far-contact contact))
        (when (and (string=? placement "rebased origin") far-contact contact)
          (check-vector "same contact after subtracting origin shift"
            (map (lambda (axis shift)
                   (- (attribute-ref (ray-hit-point far-contact) axis) shift))
                 '(x y z) far-offset)
            (ray-hit-point contact) 0.004 far-offset)
          (check-vector "rebase leaves normal unchanged"
            (map (lambda (axis) (attribute-ref (ray-hit-normal far-contact) axis)) '(x y z))
            (ray-hit-normal contact) 0.00001)
          (test-approximate "rebase leaves contact distance unchanged"
            (ray-hit-distance far-contact) (ray-hit-distance contact) 0.004)))
      (check-contact (string-append placement " explicit local reference")
        (raycast local-query 1 0.5 -4 0 0 1 4 4) asymmetric
        '(1 0.5 0) '(0 0 -1) 4 0.00001)
      (test-assert (string-append placement " unobstructed miss")
        (not (raycast coordinate-query (+ x 10) (+ y 24.5) (+ z 35) -1 0 0 8 4)))
      (check-contact (string-append placement " back-side contact")
        (raycast coordinate-query (+ x 2) (+ y 23.5) (+ z 33) 1 0 0 4 4) asymmetric
        (list (+ x 6) (+ y 23.5) (+ z 33)) '(1 0 0) 4 0.004 offset)
      (test-assert (string-append placement " short reach miss")
        (not (raycast coordinate-query (+ x 10) (+ y 23.5) (+ z 33) -1 0 0 3.9 4)))))
  '("near origin" "far origin" "rebased origin")
  (list '(0 0 0) far-offset '(0 0 0)))
(close-ray-query! local-query)
(close-ray-query! coordinate-query)
(remove-node! coordinate-parent)
(define count (call-method (scene-root owner) 'get-num-children))
(define reference-count (call-method reference 'get-num-children))
(call-method root 'set-scale 0)
(test-error "constructor rejects singular target" #t (make-ray-query owner root reference))
(call-method root 'set-scale 1)
(test-equal "constructor failure leaves reference unchanged" reference-count
  (call-method reference 'get-num-children))
(test-assert "finite endpoint excludes farther surface" (not (cast 2.999 1)))
(test-native "reverse direction" behind
  (ray-hit-path (raycast query 0 0 0 0 -1 0 3 1)))
(test-approximate "nonzero reference origin" 2
  (ray-hit-distance (raycast query 0 1 0 0 1 0 2 1)) 0.0001)
(test-error "disconnected constructor" #t (make-ray-query owner (NodePath "isolated") host))
(test-error "invalid constructor path" #t (make-ray-query owner #f host))
(test-equal "constructor rollback children" count (call-method (scene-root owner) 'get-num-children))
;; Additional validation must leave the query reusable, and never mutate hits.
(test-approximate "saved normal independent of later casts" -1
  (attribute-ref (ray-hit-normal hit) 'y) 0.0001)
(test-native "all unsigned mask bits" near (ray-hit-path (cast 20 #xffffffff)))
(call-method near 'set-scale 1 2 1)
(test-error "reject nonuniform descendant transform" #t (cast 20 1))
(call-method near 'set-scale 1 1 1)
(call-method near 'set-shear 0.25 0 0)
(test-error "reject descendant shear" #t (cast 20 1))
(call-method near 'set-shear 0 0 0)
(call-method root 'detach-node)
(test-error "disconnected target each query" #t (cast 20 1))
(call-method root 'reparent-to host)
(test-native "valid after target validation errors" near (ray-hit-path (cast 3 1)))
(call-method reference 'set-scale 2)
(call-method root 'set-scale 2)
(test-approximate "uniform scaled reference distance" 3 (ray-hit-distance (cast 3 1)) 0.0001)
(test-approximate "uniform scaled reference unit normal" -1
  (attribute-ref (ray-hit-normal (cast 3 1)) 'y) 0.0001)
(call-method reference 'set-scale 1)
(call-method root 'set-scale 1)
(call-method reference 'detach-node)
(test-error "disconnected reference each query" #t (cast 20 1))
(call-method reference 'reparent-to host)
(remove-node! reference)
(test-error "removed reference each query" #t (cast 20 1))
(close-ray-query! query)
(close-ray-query! query)
(test-assert "manual close" (ray-query-closed? query))
(test-error "closed query" #t (cast 20 1))
(test-assert "borrowed targets survive manual close" (not (call-method near 'is-empty)))
(define cycle-count (call-method host 'get-num-children))
(do ((i 0 (+ i 1))) ((= i 50))
  (let* ((scene (make-scene host "cycle")) (q (make-ray-query scene root host)))
    (close-ray-query! q) (dispose! scene)))
(test-equal "repeated cleanup restores host" cycle-count (call-method host 'get-num-children))
(dispose! owner)
(dispose! owner)
(test-assert "owner automatically closes query" (ray-query-closed? triangle-query))
(test-assert "siblings and borrowed roots survive" (and (not (call-method sibling 'is-empty))
  (not (call-method root 'is-empty)) (not (call-method triangle 'is-empty))))
(test-approximate "hit point survives disposal" 4
  (attribute-ref (ray-hit-point triangle-hit) 'y) 0.0001)
(test-error "disposed constructor" #t (make-ray-query owner root host))
(test-end "collision")
(exit (and (zero? (test-runner-fail-count results)) (zero? (test-runner-xpass-count results))))
