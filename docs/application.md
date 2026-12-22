# Application, camera and keyboard

A Bamboo application owns a scene. It can open its own Panda3D window or
borrow an existing ShowBase. Importing these three libraries and building
a configuration leaves Panda unloaded. Open, step and close on the scene
thread. Install the desktop extra for native use.

## Open and close

The following program opens an offscreen output, advances two frames and
closes it. Run with `uv run --locked --extra desktop ocotillo example.scm`.
For an interactive example try the [riverbank showcase](showcase.md).

```scheme
(import (scheme base) (scheme write) (bamboo application)
        (bamboo camera) (bamboo input))

(define app (make-application (title "Orbit") (size 960 600)
                              (output-mode 'offscreen)))
(define (start!)
  (define keys (make-keyboard app))
  (define angle 0.0)
  (set-perspective! (application-lens app) 60.0 0.1 250.0)
  (bind-key! keys "a")
  (bind-key! keys "d")
  (bind-key! keys "escape" (lambda (down?) (when down? (request-stop! app))))
  (on-update! app
    (lambda (dt)
      (set! angle (+ angle (* 60.0 dt (key-axis keys "a" "d"))))
      (orbit-camera! (application-camera app) 0 0 0 angle 25.0 10.0))))

(dynamic-wind
  (lambda () (open-application! app))
  (lambda ()
    (start!)
    (step! app)
    (step! app))
  (lambda () (close-application! app)))
```

For a desktop loop choose `(output-mode 'onscreen)` and replace both
steps with `(run! app)`. The default configuration is a window titled
Bamboo, 800 × 600, with Panda's Z-up axes. Choose
`(coordinate-system 'y-up-left)` for Walk West. Create axis-sensitive
objects such as a directional light after opening the application.
A light's initial forward direction depends on the current convention.

Only one ShowBase can own the process at a time. An application opens once.
Closing it removes the frame task, releases the [scene](geometry.md),
destroys the owned host and unloads the session's window settings.
Cleanup continues after a failing scene callback and reports errors to
the caller. Repeated close is safe. Make a new application to start again.

## Share an existing host

```scheme
(define overlay (make-application (borrow-host host)))
(open-application! overlay)
;; In the host's update callback, pass elapsed seconds.
(advance! overlay 0.016)
(close-application! overlay)
```

A borrower gets its own child scene under the host's render root.
The host supplies the output, camera and lens. Changes to these shared
objects are visible to the host. A borrower can assert the coordinate
system and must leave window settings to the owner. Drive it with
`advance!`, which only invokes callbacks. Close borrowed contexts before
destroying the host.

| Procedure | Result while open |
| --- | --- |
| `(application-scene app)` | Scene owned by the application. Attach models under its `scene-root`. |
| `(application-host app)` | Native ShowBase for direct interop |
| `(application-output app)` | Main Panda graphics output |
| `(application-camera app)` | Native camera rig NodePath |
| `(application-lens app)` | Current lens of the main camera |

## Frames and input

- `(step! app)` steps the owned Panda task manager once. Bamboo schedules
  its callbacks after input events and before Panda's normal draw task.
  `(run! app)` repeats until the window closes or `(request-stop! app)`
  is called. During a frame, request a stop and let the outer scope close
  the application. Recursive steps and recursive dispatch raise errors.
- `(on-update! app proc)` and `(on-frame! app proc)` return cancellation
  procedures. Both receive elapsed seconds in registration order.
  `(set-paused! app #t)` suspends updates while frame callbacks and keyboard
  events continue. Pass `#f` to resume. The app chooses its own time cap.
- Canceling twice is harmless. Cancellation takes effect before the next
  invocation, including during dispatch. New callbacks start next frame.
  An exception ends the dispatch and reaches the caller. In an owned step,
  Panda finishes the step before Bamboo raises the error. Cancel the failing
  callback before retrying.
- `(make-keyboard app)` gives the scene an independent Panda event listener.
  `(bind-key! keys "a")` tracks press and release. An optional third argument
  receives `#t` on press and `#f` on release. Repeated down events are ignored.
  Each binding returns a cancellation procedure. Cancel before rebinding.
- `(key-down? keys "a")` reports held state. `(key-axis keys "a" "d")` returns
  −1, 0 or 1. Opposing keys cancel each other. Losing window focus releases
  held keys. Call `(release-keys! keys)` when transferring input to a menu.
  Scene disposal unregisters listeners without invoking game callbacks.

## Camera

`(set-perspective! lens fov near far)` sets a horizontal field of view in
degrees and positive, increasing clipping distances. Use `(look-at! camera x y z)`
to aim in parent coordinates. `(orbit-camera! camera x y z azimuth elevation radius)`
positions and aims the camera around that point. Angles are degrees.
At zero azimuth the eye faces +Y for Z-up and +Z for Y-up-left. Increasing
azimuth moves the eye toward +X. Elevation must be strictly between −90
and 90 degrees and the radius must be positive. The showcase chooses a
smaller range to keep the camera near the river.

The [browser probe](showcase.md#browser-smoke-test) exercises explicit
steps on a WebGL2 canvas. Browser animation scheduling, pointer capture,
gamepads and fullscreen transitions remain outside this API.
