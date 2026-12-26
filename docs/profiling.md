# Profiling with PStats

Use the desktop profiler to find expensive callbacks, mesh uploads and scene
cleanup. Bamboo's timers start disabled. You can import `(bamboo profile)`
and create timers without loading Panda3D or opening a window.

## Try a capture

In one terminal, start the text server supplied by the desktop dependency.

```sh
uv run --locked --extra desktop text-stats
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
