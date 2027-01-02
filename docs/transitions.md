# Scene transitions

Choose **Explore Bell Island** in `make menu`. The title stays available
while a worker prepares the island. Press **Esc** or **B** to cancel.
After a successful crossing, return to the title from Pause and enter
again. Each visit owns a new scene. The navigator, save data and mixer
live on the application scene across visits.

![Crossing the bay with a progress bar and a Cancel crossing button](assets/menu-loading.png)

## One director per independent scene slot

Import `(bamboo transitions)` alongside `(bamboo application)`,
`(bamboo scene)` and `(bamboo mesh)`. Given an open application named
`app`, this example prepares a triangle and attaches it under a new root.

```scheme
(define director (make-scene-director app))

(define shore
  (scene-definition 'shore
    (lambda (report! cancelled?)
      ;; This runs on a desktop worker. Return plain data.
      (let ((positions (f32vector -1. 0. 0.  1. 0. 0.  0. 0. 1.)))
        (report! .5)
        (unless (cancelled?)
          (cons positions (u32vector 0 1 2)))))
    (lambda (scene data)
      ;; This runs on the scene thread. The candidate root is hidden.
      (attach-geometry! (scene-root scene) "Shore"
        (make-geometry (car data) (cdr data))))))

(transition-to! director shore)
```

Import `(scheme vector f32)` and `(scheme vector u32)` for the vector
constructors. Run the normal application loop. Loading continues while
simulation updates are paused. Once the director has settled, it removes
its frame callback.

When a destination becomes likely, call `(preload-scene! director shore)`.
Use the same definition object in `transition-to!` to reuse the in-flight
or completed preparation. A preload stops at `ready` without allocating
Panda objects. A different request replaces the pending one. Each director
holds up to one pending destination and one active scene.

## Presenting the crossing

The director publishes reactive values on the scene thread. Read them in
a [UI builder](layout.md) or use `bind!` on the application scene. The
director leaves input, pausing and presentation to the game.

| Read | Meaning |
| --- | --- |
| `(active-scene director)` | Current scene or `#f` before the first switch and after leaving |
| `(transition-state director)` | `idle`, `preloading`, `ready`, `loading`, `covering`, `revealing`, `failed` or `closed` |
| `(transition-progress director)` | Preparation fraction from 0 to 1, coalesced by percentage point |
| `(transition-opacity director)` | Cover opacity from 0 to 1 and back |
| `(transition-error director)` | Preparation, entry or retirement error, otherwise `#f` |

The optional third argument to `transition-to!` is the total fade duration
in seconds. Half covers the old scene after preparation, then half reveals
the new one. Zero skips both halves. Mount one cover above the game's
screens using `(bamboo ui)` and `(bamboo layout)`.

```scheme
(define cover
  (mount-ui-sync! app
    (lambda (w h)
      (box (@ (style (background "#081222") (opacity (transition-opacity director))))))
    1080 720 52))

(transition-to! director shore .36)
```

Bell Island hides the cover when transparent, skips the fade for reduced
motion and switches input when the active scene changes. See
[the demo walkthrough](menu.md#bell-island).

## Cancellation and cleanup

- Call `(cancel-transition! director)` to discard a preload or an
  unfinished crossing. Before the switch the old scene stays active.
  After the switch cancellation finishes the reveal immediately.
- Call `(leave-scene! director)` to discard pending work and dispose the
  active scene. Closing the application also closes the director.
- Register each acquired resource with `on-dispose!` during entry.
  Preparation and entry errors leave the old scene active. Bamboo removes
  a failed candidate and reports `failed`. Request the destination again
  to retry. If old-scene cleanup fails after the switch, the new scene
  stays active and `transition-error` records the failure.
- Scope callbacks to the candidate. Hiding a root only affects drawing.
  Restore any borrowed resources explicitly. For a shared camera, apply
  the new pose after the old scene has released it.

## Using a game's existing workers

For CPU-heavy work use `scene-jobs` as the preparation argument. Supply
a nonempty list and a procedure that submits one item to the game's
pool. Bell Island splits the shore into four slices and builds the props
in one final job. The worker library `(bell mesh)` lives in
`demos/bell_mesh.sld` and has no Panda imports.

```scheme
;; With (ocotillo workers), (bell mesh) and the demo's setup-island!
(define crew (make-worker-pool 1 0))
(on-dispose! (application-scene app) (lambda () (worker-shutdown! crew)))
(define (submit! batch)
  (worker-submit! crew '(bell mesh) 'build-batch (list batch) 0))
(define island
  (scene-definition 'bell-island (scene-jobs island-jobs submit!) setup-island!))
```

Bamboo calls `submit!` on the scene thread. Return an Ocotillo future
or `#f` to retry on the next frame. Pass a zero timeout to keep admission
nonblocking. There is at most one outstanding job per request. When it
finishes, the director collects its result and submits the next input.
Progress counts completed jobs. Entry receives a list in input order,
including when there is only one job.

Cancellation stops further submissions and discards late replies. A job
already dispatched can still run. Bamboo leaves the pool and its other
clients alone. Register pool cleanup before constructing the director
so the director closes first. Worker state can survive a scene change,
so pass the full recipe for each job and keep native resources on the
scene thread. The [Walk West integration check](migration.md) demonstrates
this with a real terrain packet.

## Choosing a loader

For a preparation procedure that needs to close over local values, a bounded
[Ocotillo executor](https://github.com/vidjuheffex/ocotillo/blob/main/docs/fetch-futures.md)
runs one preparation at a time on desktop. The worker shares memory with
the scene thread. Keep Panda objects and reactive writes on the scene
thread and transfer ownership of the result when preparation returns.
CPU-heavy work can still compete with rendering. Upload and entry run
in a single frame, so measure that frame separately.

Check `cancelled?` between batches. Cancellation drops the request
immediately and ignores late results. A running procedure must return
before the next procedure on that executor can start. Shutdown signals
cancellation without joining the worker. Both preparation paths have been
exercised on desktop only.

For file-backed assets, Panda's
[Loader.loadModel](https://docs.panda3d.org/1.10/python/_modules/direct/showbase/Loader)
has its own callback API. A callback can run before the call returns.
The director currently handles Scheme preparation. It does not wrap
Panda loader requests or transfer native objects between interpreters.
