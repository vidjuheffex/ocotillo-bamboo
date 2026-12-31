# Profiling with PStats

Use the desktop profiler to find expensive callbacks, mesh uploads and scene
cleanup. Bamboo's timers start disabled. You can import `(bamboo profile)`
and create timers without loading Panda3D or opening a window.

## Live diagnostics

Run `make window` and press **F8** to cycle from minimal to detailed to
hidden and back. The browser triangle uses the same key. To get the same behavior
in your application, import `(bamboo diagnostics)` and enable it once after
opening the application.

```scheme
(define hud (enable-diagnostics! app))
```

The label uses a [screen layer](application.md#screen-layers) at display sort
100. It follows the top right of its viewport in both Z-up and Y-up-left
applications, even with the host UI camera disabled. Use the native region
returned by `(diagnostics-region hud)` to change the sort or viewport.

Omit that line in release builds. Bamboo installs no shortcut or sampler
until you opt in. To remap the shortcut, use `(enable-diagnostics! app "f9")`.
Pass `#f` instead of a key to manage the overlay from your own input or menu.
An optional third argument supplies a Panda font path. The default is the
regular Latin face of [Lexend Deca](assets/lexend-deca-LICENSE.txt), derived
from the manual's font. On desktop, Bamboo converts the bundled font's
filesystem path to Panda syntax, including Windows drive letters.
Browser hosts that load only compiled Scheme must
copy the wheel's `ocotillo_bamboo/fonts/LexendDeca.ttf` into the virtual
working directory or supply their own path.

```scheme
(define unwatch (diagnostics-add! hud "Pending" (lambda () (length pending))))
(diagnostics-show! hud 'detailed)
(unwatch)
(diagnostics-hide! hud)
(diagnostics-toggle! hud) ; back to minimal
```

The label refreshes at most four times per second. FPS and mean frame time
use the last four refresh intervals. Peak time covers the latest interval.
These measure the deltas passed to `advance!`, including while simulation
updates are paused. A host that stops stepping also stops the counter.

Detailed mode counts Geoms and polygon triangles under the application
scene before culling. It snapshots the matching paths in Panda and reads
primitive face counts over successive frames. A slice advances at most
192 steps across paths, Geoms and primitives, including transitions between
them. Path discovery still depends on the size of the scene. The step
limit does not guarantee a particular frame time.

The display says *Counting scene…* until the first total is ready. It
keeps the latest complete count during subsequent passes. Geometry can
change during a pass, so a streaming scene's totals can lag behind the
current frame. Frame timing and custom providers keep their normal cadence.
Use PStats for draw calls and CPU timing.

Value procedures run on the frame thread only in detailed mode. Keep them
cheap. An exception displays `n/a`. Leaving detailed mode drops the pending
count. Hidden mode stops sampling and deactivates the region. Scene disposal
releases the key, label and layer.

## Try a capture

In one terminal, start the text server supplied by the desktop dependency.

```sh
uv run --locked --group native text-stats
```

In a second terminal, run the [frame benchmark](benchmarks.md#whole-frame-benchmark).

```sh
make benchmark-frame ARGS="--pstats streaming"
```

Look for `Bamboo` under `App`. During streaming, `text-stats` reports mesh
and scene work in their own branches alongside `Callbacks`. The benchmark's
`callback-median` covers the whole update, including mesh and scene work.
For baseline measurements, run again without `--pstats`. Stop the server
with Ctrl-C when finished.

## Instrument an application

Panda's macOS build `1.11.0.dev3895` can abort in the PStats writer thread.
Bamboo defaults to synchronous writes for owned sessions on this build.
If connecting before opening the application, set `pstats-threaded-write false`
before calling `connect`. Synchronous writes can add time to profiled frames.

The host owns the PStats connection. The following example assumes an open
desktop application named `app`, a procedure `move!` taking elapsed seconds
and a zero-argument procedure `update-map!`. Import these bindings alongside
your application imports.

```scheme
(import (scheme base) (ocotillo python) (only panda3d.core PStatClient)
        (bamboo application) (bamboo profile))

(define map-timer (make-timer "App:Game:Map"))
(define cancel-move (on-update! app move! "Movement"))
(define cancel-map
  (on-frame! app (lambda (dt) (with-timer map-timer (update-map!))) "HUD"))

(unless (call-method PStatClient 'connect)
  (error "Start a PStats server before capturing"))
(dynamic-wind
  (lambda () #f)
  (lambda ()
    (enable-profiling!)
    (do ((i 0 (+ i 1))) ((= i 300)) (step! app)))
  (lambda ()
    (disable-profiling!)
    (call-method PStatClient 'disconnect)))
(cancel-map)
(cancel-move)
```

If a borrowed host already owns the connection and frame loop, leave both
to the host. Panda activates collectors on subsequent ticks and can omit
the first frames after connecting. Keep stepping the application. A standalone
probe without ShowBase can drive ticks with `(call-method PStatClient 'main-tick)`.

## Timer API

| Form | Effect |
| --- | --- |
| `(enable-profiling!)` | Load Panda's collector class on first use and enable timing across this Scheme interpreter. |
| `(disable-profiling!)` | Skip timing for subsequent calls. Leave the host connection alone. |
| `(profiling-enabled?)` | Return the Bamboo timing flag. The server connection is independent. |
| `(make-timer name)` | Create a reusable timer from a nonempty full PStats name, such as `"App:Game:Map"`. Colons separate levels. |
| `(with-timer timer body ...)` | Run the body once and return its result. While enabled, stop the collector on exit even when the body raises. While disabled, skip evaluation of the timer expression. |

Create timers outside hot loops. The first enabled use creates the native
collector. Subsequent uses reuse it. Keep names stable across frames. Repeated
names share a PStats collector, including across applications in the same host.

## Built-in collectors

All names below start with `App:Bamboo:`.

| Suffix | Measured work |
| --- | --- |
| `Callbacks` | Dispatch of the current frame's subscriptions, including unnamed callbacks |
| `Callbacks:<name>` | Invocation of a named [update or frame callback](application.md#frames-and-input) |
| `Mesh:Build` | Validation and construction of a Geom |
| `Mesh:Build:Indices` | Triangle construction, index copy and range check |
| `Mesh:Build:Channels` | Copying vertex channels into Panda arrays |
| `Mesh:Attach` | Parent and geometry checks, GeomNode creation and attachment |
| `Scene:Remove` | Removing an individual path |
| `Scene:Dispose` | Running scene cleanups and removing the root |

If the callback time is small compared with the frame, inspect Panda's own
collectors, including draw and state garbage collection. These timers measure
elapsed work on the host. A return from a mesh procedure does not imply GPU
completion.
