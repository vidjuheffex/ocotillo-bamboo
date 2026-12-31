# Geometry and scenes

Use `make demo` from the checkout to render the [sample](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/bamboo.scm)
to `dist/bamboo.png` with Panda's software renderer. `make window` opens
the same scene in a desktop window. Each stalk shares one segment Geom
and each sprig reuses one folded leaf. The [application](application.md)
owns ShowBase and the output. The demo chooses an orthographic lens and
positions the camera.

Press **R** in the window to change seasons. All 21 leaf paths pick up
the [reloaded geometry](resources.md) while keeping their own transforms.

## Share one triangle

Save this program in the checkout and run it with
`uv run --locked --group native ocotillo triangle.scm`.
It builds and tears down a scene without opening a window.

```scheme
(import (scheme base) (scheme write) (scheme vector f32) (scheme vector u32)
        (only panda3d.core NodePath) (bamboo) (bamboo mesh))

(define host (NodePath "host"))
(define west (make-scene host "west"))
(define east (make-scene host "east"))
(define shape
  (make-geometry
    (f32vector 0.0 0.0 0.0  2.0 0.0 0.0  0.0 3.0 0.0)
    (u32vector 0 1 2)
    (mesh-colors (f32vector 0.1 0.3 0.2 1.0
                            0.4 0.8 0.3 1.0
                            0.8 0.9 0.5 1.0))))
(define a (attach-geometry! (scene-root west) "leaf" shape))
(define b (attach-geometry! (scene-root east) "leaf" shape))
(set-position! a -2.0 0.0 0.0)
(set-hpr! b 45.0 0.0 0.0)
(set-scale! b 0.5 0.5 0.5)

(on-dispose! west (lambda () (display "Retiring west") (newline)))
(dispose! west)
;; The other placement remains attached.
(set-position! b 2.0 0.0 0.0)
(dispose! east)
```

## Mesh inputs

Import `(bamboo mesh)` on the scene thread. It imports `panda3d.core`.
Use the Scheme vector libraries alone when preparing data in a worker.

| Input to `make-geometry` | Packed representation |
| --- | --- |
| First argument | Nonempty `f32vector` of XYZ positions |
| Second argument | Nonempty `u32vector` of zero-based triangle index triples |
| `(mesh-normals data)` | Three float32 components per vertex |
| `(mesh-colors data)` | Four float32 components per vertex in RGBA order |
| `(mesh-uvs data)` | Two float32 texture coordinates per vertex |

Pass optional channels in any order, at most once each. Supply inexact
numbers to `f32vector`. Bamboo checks vector types, tuple widths, row
counts and the maximum referenced vertex. The caller controls triangle
winding, normal direction and the meaning of the values. Bamboo does
not generate normals or reject degenerate triangles.

Construction copies each channel once into a pre-sized Panda array.
The caller may reuse the input buffers on return. `make-geometry` returns
a static Panda `Geom`, independent of a scene. `(attach-geometry! parent
name geometry)` places it under a live parent and returns a native
`NodePath`. Use multiple placements for independent transforms. Treat
the shared Geom as immutable. Panda controls GPU upload timing.

## Ownership and transforms

`(bamboo)` re-exports `(bamboo scene)` and `(bamboo transform)`. Importing
these libraries leaves Panda3D and ShowBase unloaded.

| Procedure | Effect |
| --- | --- |
| `(make-scene parent name)` | Borrow a live path and create an owned child root |
| `(scene? value)`, `(scene-disposed? scene)` | Inspect the ownership record and its state |
| `(scene-root scene)` | Return the owned path, empty after disposal |
| `(attach-node! parent name)` | Return a native child path |
| `(set-position! path x y z)` | Set parent-relative position |
| `(set-hpr! path heading pitch roll)` | Set Panda heading, pitch and roll in degrees |
| `(set-scale! path x y z)` | Set parent-relative scale |
| `(remove-node! path)` | Remove this path, safely repeatable |
| `(on-dispose! scene thunk)` | Register a zero-argument cleanup procedure |
| `(dispose! scene)` | Run cleanups and remove the scene root once |

`set-position!`, `set-hpr!` and `set-scale!` each return the same native
NodePath passed in. An empty path raises an error. On first use Bamboo caches
Panda's NodePath methods and calls those methods directly for subsequent transforms.
Transforms inherit the host axes. The default convention is Z-up.
Walk West's Y-up convention is tested separately. Bamboo leaves global
configuration alone. Use native Panda operations for relative queries,
render state, masks, lights and cameras.

Register cleanup for subscriptions and other resources outside the tree.
Callbacks run in reverse registration order while the root is still present.
The scene closes to new registrations first. Recursive or repeated disposal
does nothing. After all callbacks and removal have been attempted, Bamboo
reports collected exceptions as irritants of a Scheme error.

Removing a root disconnects its subtree from the host. Retained descendant
paths and geometry references may keep objects alive. Drop these references
when finished. An independent child scene needs its own disposal call.
Register that call with its owner if their lifetimes should end together.

## Finite ray queries

Import `(bamboo collision)` for scene-owned, synchronous ray queries. Importing
it leaves Panda3D and ShowBase unloaded; construction loads `panda3d.core`
without starting an application or opening a window. Run queries and graph
changes on the scene thread.

```scheme
(import (bamboo collision))
;; owner is an open scene; targets and reference are live native NodePaths.
(define query (make-ray-query owner targets reference))
(define hit (raycast query 0 0 0  0 1 0  100 #xffffffff))
(when hit
  (ray-hit-path hit)       ; native into NodePath
  (ray-hit-distance hit)   ; distance in reference units
  (ray-hit-point hit)      ; independent native Point3, in reference coordinates
  (ray-hit-normal hit))    ; independent unit Vec3, in reference coordinates
(close-ray-query! query)
```

`(make-ray-query owner target reference)` borrows the target subtree and the
coordinate reference. All paths, including the owner's root, must remain in
one connected graph. The query owns one collider child of `reference`, its
traverser and its queue. It only traverses `target`, never sibling subtrees.
Native collision solids and collidable Geom triangles are supported, subject
to Panda's into-mask and triangle winding rules. Native ray/Geom tests admit
contacts from either side: index winding determines the contact normal, not
vertex shading normals or render back-face culling. Mirrored uniform-magnitude
scales preserve Panda's transformed local contact normal; Bamboo does not
reverse it to match the mirrored world-space vertex winding. Bamboo does not
install colliders on game objects or define movement/contact policy.

`(raycast query ox oy oz dx dy dz reach mask)` returns the nearest hit or `#f`.
Origin, direction, returned point/normal and reach use `reference` coordinates.
Direction is normalized before native conversion, including very large or
small finite components; zero or nonfinite directions are errors. Origin
components must be finite and fit native float32; reach must also be positive
and remain nonzero after conversion. Reach is inclusive, with a relative
one-part-per-million allowance for native transform roundoff at the endpoint.
The mask must be an exact integer from `0` through `#xffffffff`; zero misses.
Masks filter native into masks, not draw masks. No entries survive a query,
miss or error, and saved hit points/normals do not depend on subsequent queries
or disposal. Hit paths remain native graph references, not frozen graph copies.

Construction and every query validate connectivity and transforms, including
target descendants. Net transforms must have finite native components,
nonsingular uniform scale and no shear (relative tolerance `1e-5` for native
roundoff). Translation, rotation and uniform-magnitude scale (including
reflections) are supported; unsupported transforms raise rather than returning
misleading sphere intersections. Native points and transforms use float32:
fitting the native range does not guarantee small-feature accuracy far from
the origin. Shift the target and ray origin together under caller-controlled
rebasing; no double-precision world-coordinate contact guarantee is provided.
Validation walks the target subtree per query; this is a small adapter, not
a cached spatial index or a batched physics system.

`ray-query?`, `ray-query-closed?` and `ray-hit?` inspect the records.
`close-ray-query!` is idempotent, clears native collision state and removes
only the owned collider. Scene disposal closes its queries automatically;
manual close never removes borrowed targets or reference paths. Construction
failure rolls back the collider attachment. Casting after close or scene
disposal is an error.
