# Geometry and scenes

Use `make demo` from the checkout to render the [sample](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/bamboo.scm)
to `dist/bamboo.png` with Panda's software renderer. `make window` opens
the same scene in a desktop window. Each stalk shares one segment Geom
and each sprig reuses one folded leaf. The [application](application.md)
owns ShowBase and the output. The demo chooses an orthographic lens and
positions the camera.

## Share one triangle

Save this program in the checkout and run it with
`uv run --locked --extra desktop ocotillo triangle.scm`.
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
