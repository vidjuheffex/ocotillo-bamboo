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
system and must leave window settings to the owner, except fields explicitly
delegated under the [pointer coordinator contract](#native-relative-pointer-coordinator).
Drive it with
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

## Explicit browser page driver

The application API still does not choose page policy or start a browser loop.
The opt-in ES module `tools/browser-driver.mjs` exports
`startBrowserDriver({requestFrame, cancelFrame, document, step, resetClock, close, resize})`.
The optional asynchronous `resize` callback runs before stepping; returning exactly
`false` skips that step and requests a clock reset before the next attempt.
It is a checkout page adapter, not an implicitly installed Scheme service or a
browser host bundled in the wheel. The page explicitly supplies its document,
scheduler and retained application closures; startup schedules and returns
immediately. For example, after obtaining Scheme procedures from an Ocotillo
embedding session:

```javascript
const driver = startBrowserDriver({
  document,
  requestFrame: fn => requestAnimationFrame(fn),
  cancelFrame: id => cancelAnimationFrame(id),
  step: () => callScheme(stepApp),       // Scheme: (lambda () (step! app))
  resetClock: () => callScheme(resetApp), // (lambda () (reset-elapsed-time! app))
  close: () => callScheme(closeApp),     // (lambda () (close-application! app))
});
// On page teardown (outside a frame callback):
await driver.dispose();
```

Use the runtime's cooperative `callScheme` entry, not a raw Python callback
registered with RAF. The page must retain the driver and procedure proxies until
`driver.finished` settles, then destroy its proxies/session. Starting transfers
cleanup responsibility to `close`; the driver calls it once, including after a
frame/reset failure. Do not independently step/reset/close the same app or start
a second driver for its task manager. Use an open, owned application, not a
borrowed host; do not call native `run!` concurrently.

At most one RAF is pending and one asynchronous dispatch is in flight. The next
RAF is requested only after dispatch settles. Hidden documents suspend scheduling;
`driver.suspend()` and `driver.resume()` offer explicit page hooks (resume cannot
override a hidden document). Repeated resume does not duplicate frames. Each active
delivery steps once; stale/canceled deliveries and a delivery interrupted during
clock reset do not step. Suspension is separate from gameplay `set-paused!`.

`(reset-elapsed-time! app)` is an explicit host operation, rejecting borrowed,
closed and currently dispatching/stepping apps. It mirrors Panda TaskManager's
resume logic: set the actual task clock's real-time baseline to its frame time
and send `resetClock` with the time delta through the host messenger. The driver
calls this before the first step and the first resumed step, rather than hiding
an inactive gap by clamping callback seconds. Normal frame time remains uncapped.
Native `step!` and `run!` semantics are unchanged.

`dispose()` immediately invalidates deliveries, cancels any pending RAF and
removes its visibility listener. It returns the same promise on repeated calls;
close waits for an in-flight callback to settle. Inside a callback request disposal
without awaiting it (awaiting would deadlock on that callback). `finished` resolves
after cleanup, or rejects with frame/cleanup errors; cleanup is still attempted.
No callback may remain indefinitely pending if shutdown is expected to finish.
The adapter does not destroy page-owned procedure proxies or session objects.

The [browser probe](showcase.md#browser-smoke-test) verifies retained startup,
three delivered animation frames with WebGL2 pixels, actual Panda clock reset on
resume, CSS/native framebuffer resizing, zero-size recovery and cleanup. Fullscreen,
pointer lock, browser audio activation, gamepads, workers and assets remain
page/future-adapter work.

### Explicit canvas resizing

`createCanvasResize({canvas, devicePixelRatio, resize})` returns an asynchronous
measurement callback with an idempotent `.dispose()`. Pass it as the driver's
`resize` callback. Supply `devicePixelRatio: () => window.devicePixelRatio` (also
the default). Use a borderless, padding-free, untransformed canvas with an explicit
CSS width/height independent of its backing attributes. Measurements use
`getBoundingClientRect()`, not the window size. Fractional sizes are floored;
zero/subpixel sizes return `false` without native work. Negative, nonfinite or
out-of-native-signed-integer-range dimensions and invalid DPR raise errors.

The callback receives `{cssWidth, cssHeight, width, height, devicePixelRatio,
pixelRatio, aspect}`. The current explicit policy is **pixelRatio 1**: one backing
pixel per whole CSS pixel, even when device DPR is 2. This matches the tested
Panda 1.11.0 WebGL wheel's CSS observer: changing CSS from 64×64 to 96×48 updates
both canvas backing dimensions and actual Panda output/screenshot dimensions to
96×48 at DPR 1 and 2. This is not high-DPI rendering. Setting only canvas attributes
or multiplying them by DPR is not a supported native-output synchronization path.
Other wheels/backends must be verified independently.

The page's `resize(size)` must acknowledge **actual native output dimensions**,
returning `false` until they match. Do not spin, step the application, or await a
future driver step inside that callback. Return promptly and retry on a later RAF;
the browser observer can run between deliveries. For example, retain a Scheme
closure that compares `(call-method (application-output app) 'get-x-size)` and
`get-y-size` with the requested dimensions, then calls `(set-aspect! lens width
height)` only when they match. The page must explicitly select and have authority
over that lens. `set-aspect!` in `(bamboo camera)` validates positive exact native
pixel dimensions before changing the supplied lens; it discovers no host/lenses.
No application-wide camera enumeration or borrowed-lens mutation is performed by
the JS adapter. ShowBase's own host window-event behavior remains host policy.

Successful identical measurements are suppressed, including lens callbacks;
DPR/layout changes are reported even when whole-pixel dimensions are unchanged.
Unready or rejected callbacks are not committed and can be retried when used
standalone (a driver callback error remains terminal). A zero-size interval clears
the committed size, so restoration rechecks native readiness. The driver serializes
resize, Scheme calls and stepping, resets elapsed time on recovery and waits for
in-flight resize before closing. It polls once per active RAF while unready, not in
a busy loop. Disposal stops future deliveries; explicitly call `resize.dispose()`
after `await driver.dispose()` to retire a separately retained adapter. An in-flight
native call cannot be canceled; do not destroy its proxies before it settles.

Render targets remain **fixed-size, owner-managed resources**. Resizing never
recreates scene targets: the owner creates replacements, rebinds consumers and
retires old targets. Fullscreen and browser pointer lock remain out of scope.

## Native audio voices

`(bamboo audio)` supplies a small scene-owned, non-positional voice wrapper.
Importing it leaves Panda and ShowBase unloaded, including in headless worker
interpreters. Load and control voices on the scene thread with an explicit
borrowed native audio manager; no global host is discovered or created.

```scheme
(import (ocotillo python) (bamboo audio))
;; app is already open; the host owns and advances this manager.
(define manager
  (item-ref (attribute-ref (application-host app) 'sfxManagerList) 0))
(define wind (make-voice (application-scene app) manager "assets/wind.ogg"))
(set-voice-loop! wind #t)
(set-voice-gain! wind 0.25)
(play! wind)
(stop! wind)                 ; reusable
(play! wind)
(close-voice! wind)          ; permanent, also done by scene disposal
```

| Procedure | Contract |
| --- | --- |
| `(make-voice scene manager path)` | Load through the borrowed manager with positional audio disabled; return a stopped voice with loop `#f` and gain `1.0`. Path is a nonempty OS-path string without NUL. |
| `(voice? value)` | Recognize a voice record. |
| `(voice-closed? voice)` | Observe whether its control lifetime has ended, not whether playback has finished. |
| `(play! voice)` / `(stop! voice)` | Delegate playback/stop to the native sound; stop leaves it reusable. Native playback/restart behavior applies. |
| `(set-voice-loop! voice boolean)` | Set native looping; non-booleans raise before changing the sound. |
| `(set-voice-gain! voice gain)` | Set native per-voice gain, including during playback. Require a finite real from zero through one, inclusive; invalid values do not mutate the sound. |
| `(close-voice! voice)` | Invalidate, release Bamboo's sound reference and stop once; repeated close is harmless. All other controls reject closed voices. |

The scene owns the loaded voice's control lifetime, not the manager or its
cache. Choose the host SFX, music or custom manager explicitly. The manager
must outlive the scene; its owner remains responsible for advancing it.
Scene disposal closes voices in reverse registration order and continues
through cleanup errors. If construction fails after loading, Bamboo attempts
to stop the acquired sound before propagating the original failure. A stop
failure still invalidates the wrapper and is reported; it cannot guarantee
that a failing native backend actually stopped playback.

Bamboo never shuts down, clears, mutes or changes gain on the manager, so
host and sibling voices remain independent. Mixing, mute/group policy,
automatic pause, spatial audio, streaming controls, browser audio activation
and asset caching stay outside this API. Native loading errors propagate;
Panda may instead supply a silent fallback, which is not proof of successful
decoding. No synthetic playing flag is maintained. The null-audio regression
suite verifies native integration without a device; recording protocol doubles
check delegation, live gain, looping, rollback and cleanup because Panda's
null sounds ignore setters and playback.

The separate opt-in `make check-audio` probe requires a valid native
`OpenALAudioManager` and decoded `OpenALAudioSound`, rejecting null fallbacks.
It loads a one-second generated PCM-silence WAV from a temporary RAM mount,
sets voice gain to zero before every play, and checks native loop/gain,
play/stop, explicit and scene cleanup, sibling isolation and borrowed-manager
reuse. It owns and shuts down its manager in a separate process, without
creating a window or changing system audio settings. Backend unavailability
prints `SKIP / NOT VALIDATED` and exits 77 (Make reports a nonzero result),
not a successful lifecycle test. Other loading or lifecycle failures fail.

On macOS with Panda 1.10.16, this probe passed 18 assertions using a valid
`OpenALAudioManager` and one-second `OpenALAudioSound` resources. Panda logged
OpenAL Soft 1.24.3, selection of the default device, and enumerated
`MacBook Pro Speakers` as default; its public manager API does not expose
the active physical device name. This establishes only the silent native
lifecycle, not speaker output. Audible output and browser playback remain

## Native relative pointer coordinator

`(bamboo pointer)` is a bounded desktop adapter, not a controller or browser
pointer-lock implementation. Imports do not load Panda or create a host.
Run every operation on the scene/window thread.

```scheme
(import (bamboo pointer))
;; Explicit host agreement: absolute mode, visible cursor; settled baseline.
(define pointer
  (make-pointer (application-scene app) app (application-output app) 'absolute #f))
(capture-pointer! pointer)           ; explicit user/menu policy, asynchronous
(pointer-requested? pointer)         ; intent, NOT confirmation
(pointer-state pointer)              ; pending until observed and queue drained
(pointer-motion! pointer)            ; vector #(dx dy), consuming this surface's sample
(release-pointer! pointer)           ; reusable, queues compensating baseline
(close-pointer! pointer)             ; permanent; also on scene/app disposal
```

**Single coordinator contract:** while this authority is active, Bamboo is the
sole writer of **mouse-mode and cursor-hidden** for the participating window.
The host, game, menu and other adapters must request capture/release through
this same object, not call native setters independently. There is one caller
intent, not nested leases or multi-client arbitration. A library-local registry
rejects a second Bamboo coordinator for an equal native window, including
borrowed sibling applications. This is cooperative exclusivity, **not protection
against arbitrary native writes**, other interpreters or independently reloaded
library instances. Observing properties never proves ownership.

`make-pointer` requires a live explicit scene, an open application, its exact
output and the agreed baseline (`'absolute`, boolean cursor-hidden). The scene
and application both bound the lifetime. The host must settle the baseline and
have no pending mouse-mode/cursor-hidden fields before handing over authority.
Both actual fields must be explicitly specified: native `WindowProperties`
getters return absolute/visible defaults even when the fields are unspecified;
those defaults are not confirmation. Even pending fields agreeing with the
baseline prevent transfer until drained. Rejection reports actual and pending
properties and never writes a baseline on the caller's behalf.
Offscreen/non-pointer outputs and invalid baselines are rejected before writes.
There is no portable preflight test for native relative-mode support.
Other window fields are never requested or restored: title, size, fullscreen,
foreground, etc. remain untouched. A baseline-hidden `#t` deliberately restores
a hidden cursor; choose this only by explicit host agreement.

| Procedure / state | Meaning |
| --- | --- |
| `pointer?` | Recognize a coordinator. |
| `pointer-requested?` | Latest live capture intent; clears on release, loss, timeout, failure or close. |
| `pointer-observed-properties` | Last native `get-properties` result, refreshed on window events, frames and motion reads. Not a requested/desired projection. |
| `released` / `releasing` | Baseline observed with controlled queue drained / restoration queued. |
| `pending` / `captured` | Capture queued / relative mode plus hidden cursor observed, foreground/open/not minimized, pointer present, and controlled queue drained. This confirms properties, not OS confinement or raw input quality. |
| `lost` | Focus, pointer presence or observed capture lost. Input is suppressed; explicit capture is required again. |
| `unconfirmed` | Capture was not confirmed within one accumulated application-frame second, or request raised. This bounded policy cannot distinguish denial, unsupported backend, slow acknowledgement or a stalled window thread. |
| `closed` | Callbacks detached and baseline request attempted; close is idempotent, not a synchronous OS-restoration guarantee. |

Panda 1.10.16 `request_properties` merges asynchronous window-wide pending
fields; there is no owner token, cancellation or per-request completion event.
Bamboo checks actual properties and pending controlled fields on every frame
(including paused frames), not only `window-event`. Borrowed hosts must process
Panda events then call `advance!` with elapsed time. Release before acknowledgement,
loss, timeout and cleanup write the baseline **after** the capture request under
the same cooperative authority. This latest-intent ordering compensates pending
requests rather than pretending to cancel them. It cannot prevent a transient
capture already being processed by the OS. Keep host cooperation through the
restoration drain, even after close; a replacement coordinator rejects pending
controlled properties or an unsettled baseline. Cleanup does not step Panda or
wait for the OS. Request/cleanup exceptions propagate after local invalidation
and best-effort rollback; on native failure the host must reconcile the baseline.
Do not destroy a borrowed window before its owning scenes close.

Movement is **successive differences of cumulative native pointer coordinates**,
not a sum of frame-local deltas and not `MouseWatcher` normalized positions.
The first read after confirmed capture establishes a baseline and returns zero.
Transitions, focus/pointer loss and missing confirmation discard that baseline;
no stale movement is replayed and focus recovery never automatically recaptures.
Read once per consumer tick; repeated reads without motion return zero. Coordinates
are native pointer units/signs, with no sensitivity, normalization, recentering,
raw/unaccelerated guarantee or camera policy. Backend sampling/coalescing and
focus changes wholly between observations cannot be recovered. Keyboard bindings
and unrelated native listeners are unchanged; menus needing keyboard reset must
explicitly call `release-keys!` on their own keyboard. No subscriptions belonging
to the host or siblings are released.

Version-pinned [X11](https://github.com/panda3d/panda3d/blob/v1.10.16/panda/src/x11display/x11GraphicsWindow.cxx)
and [Cocoa](https://github.com/panda3d/panda3d/blob/v1.10.16/panda/src/cocoadisplay/cocoaGraphicsWindow.mm)
backends accumulate relative motion into persistent pointer positions.
Panda's [mouse support manual](https://docs.panda3d.org/1.10/python/programming/hardware-support/mouse-support)
and `WindowProperties` documentation limit relative-mode support (OS X/Unix X11,
Xxf86dga on X11; Windows is documented as having no effect). No confined/warp
fallback or browser support is supplied. Property confirmation alone does not
establish working relative motion on any particular OS/backend.

SRFI 64 tests use recording protocol doubles for asynchronous acknowledgement,
denial/timeout, focus loss, stale samples, ordered compensation, duplicate
coordinators, borrowed host/listener survival, rollback and cleanup. These are
**not real-window validation**. The opt-in `make check-pointer` manual probe is
excluded from `make check`; see [development](development.md) for remaining checks.
unverified.
