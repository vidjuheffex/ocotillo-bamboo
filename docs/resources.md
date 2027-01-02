# Shared resources

Run `make window` and press **R**. The demo rereads
`demos/leaf-palettes.scm`, changes seasons, and replaces one mesh shared
by 21 leaves. Each leaf keeps its own orientation and scale. Edit the
palette while the window is open and press **R** again. A bad palette
leaves the previous mesh visible. Press **F8** for resource counters.

## Keep a display transform current

Use `(bamboo resources)` to compute a value from reactive settings and
apply it to an existing native object. For example, a viewer can build
a lookup table once per settings change and reuse it during playback.

```scheme
(define stop-display!
  (bind-derived! app (display-transform exposure gamma channel)
    (lambda (next)
      (frame-texture shot frame check? next)
      (set! transform next))))
```

The viewer supplies both procedures. The producer runs immediately and
tracks reactive reads in the expression. The publisher receives the
initial result and subsequent changes. Reading the current frame in the
publisher keeps playback outside the computation. Call `(stop-display!)`
to detach early. Closing the application stops the binding automatically.

Under `bamboo dev`, a new definition of the named producer also triggers
the computation. If initialization fails, the previous subscription stays
active. Bamboo cannot undo a publisher's partial native writes, so validate
the result before changing the display.

## Refresh resource code

When you call `(resource key prepare build size release)` directly with
named preparation or build procedures, Bamboo checks their bindings after
a successful development reload. Changed procedures queue a rebuild for
each cached entry. Late worker results are ignored. Live bindings follow
successful replacements and acquired versions stay pinned. Size and release
procedures retain their original lifetime contract.

Factories and anonymous closures keep their original values. For changes
to external data files, use `reload-resource!` or a
[file watch](repl.md#watch-shaders-and-other-files).

## Share a texture

Import `(bamboo resources)` and `(bamboo texture)` alongside
`(bamboo application)` and `(bamboo scene)`. Give each open application
its own library. Use one library across scenes that share assets.

```scheme
(define assets (make-resource-library app (* 32 1024 1024)))
(define grass
  (texture-resource "assets/grass.png"
    (sampling 'trilinear) (anisotropy 8) (texture-wrap 'repeat)))

;; During setup, with two live owners and their model paths.
(set-texture! west-path (acquire! west assets grass))
(set-texture! east-path (acquire! east assets grass))
```

`acquire!` returns the native value. A cold acquisition runs synchronously.
Repeated acquisitions of the same version in a scene register one cleanup.
Each owner keeps that version until its scene is disposed, even across a
reload. Clear references that the game holds outside those scenes.

Texture keys include the absolute path and all sampling settings. The
defaults are linear filtering, repeat wrapping and anisotropy 1. Other
choices are `nearest` or `trilinear` for sampling and `clamp` for wrapping.
`texture-resource` reads local image files with a desktop filesystem path.
Use `load-texture` for independent Panda loads.

## Prefetch and follow changes

```scheme
(prefetch! assets grass)
(define detach!
  (bind-resource! west assets grass
    (lambda (texture) (set-texture! west-path texture))))

;; Call this from a key binding or a local development command.
(reload-resource! assets grass)
```

Each distinct key has at most one pending load. Requests share that load.
A binding calls its setter immediately for a cached value. Otherwise it
starts or joins background loading and delivers on the scene thread.
Disposing the owner detaches the binding. Call `(detach!)` to stop early.
A successful setter moves the binding to the new version. A setter that
raises keeps its old version pinned. Bamboo cannot undo changes a setter
has already made to game state.

A reload is explicit. Bamboo does no file polling. The existing value
stays usable until a replacement is ready. A preparation or construction
failure preserves the old value. After fixing the input, call
`reload-resource!` again.

| Query | Result |
| --- | --- |
| `(resource-state assets grass)` | `missing`, `loading`, `ready`, `reloading` or `failed` |
| `(resource-error assets grass)` | Last load or delivery error, otherwise `#f` |
| `(resource-stats assets)` | An association list with `entries`, `bytes`, `budget`, `pinned`, `pending`, `evictions` and `failed` |

If the first load is pending, `acquire!` signals an error to avoid
blocking the frame. Use a binding or wait for `ready` in your frame logic.
During a reload, `acquire!` can still return the last published value.

## Define an asset

```scheme
(define leaf
  (resource 'leaf read-palettes make-leaf
    (lambda (geometry) 188)
    (lambda (geometry) #f)))
```

The five arguments are a stable key compared with `equal?`, a zero-argument
preparation procedure, a constructor that accepts the prepared data, a
byte estimator and a release procedure. Use a distinct key for each
recipe. The first registered recipe for a key stays in use until eviction.
The estimator returns a nonnegative exact integer. Release is called once
per retired value. For native reference-counted geometry, dropping the
library reference is sufficient. See [the complete demo](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/bamboo.scm).

All library operations belong on the application thread. During prefetch
and reload a single executor prepares detached data. The scene thread
publishes at most one finished asset per frame, including while paused.
Image I/O runs in the executor. Image decoding, texture creation and
setters still cost frame time. For large procedural workloads see
[isolated worker jobs](transitions.md#using-a-games-existing-workers).

## Budget and eviction

The default budget is 64 MiB. The library counts estimated bytes, including
previous versions still in use. Texture estimates use the RAM image size.
GPU allocations and driver caches can differ. The library evicts the least
recently requested idle asset first. A prefetch can be evicted immediately
under pressure. Live scenes may exceed the budget until they release
assets. `(evict-resource! assets grass)` removes an unpinned entry and
discards late results. Application shutdown releases all remaining values.

To include the counters in detailed diagnostics, import
`(bamboo diagnostics)` and call
`(add-resource-diagnostics! (enable-diagnostics! app) assets)`. The library
removes its frame callback when the load queue drains.

## Loading a component's current selection

Use one slot per independently changing component. Create the slot once
on its owning scene. The returned procedure selects a resource descriptor.
Use immutable keys that identify both source and version.

```scheme
(define select-preview!
  (make-resource-slot owner library
    (lambda (state data)
      (set! preview-state state)
      (set! preview-data data)
      (invalidate-ui! preview-view))))
(select-preview! descriptor)
```

On a cold request the callback receives `loading` and `#f` during the
input event. Clear the old image and paint a local placeholder. The
library prepares data on its worker. The scene thread builds the native
value and calls the observer with `ready` and that value, or `failed` and
the error. Cached values can arrive immediately. Retry a failed cold
load by selecting the descriptor again. Call `(select-preview! #f)` to
detach and receive `idle` with `#f`. Disposal detaches silently.

Selecting another resource detaches the previous listener and drops
unshared cold requests owned only by slots. A running worker can finish
but its abandoned result cannot install. A library has one worker, so
a long running request can delay later preparation. Shared bindings and
explicit prefetch requests continue. Keep file reads and decoding in
the preparation procedure. Native creation, callbacks and cleanup still
run on the scene thread and must stay short.
