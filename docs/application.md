# Application, camera and keyboard

A Bamboo application owns a scene. It can open its own Panda3D window or
borrow an existing ShowBase. Importing these three libraries and building
a configuration leaves Panda unloaded. Open, step and close on the scene
thread. Install the desktop extra for native use.

## Open and close

The following program opens an offscreen output, advances two frames and
closes it. Run with `uv run --locked --group native ocotillo example.scm`.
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

On macOS, Bamboo routes Command-Q and the close button through the owned
window’s close request. If accepted, the draw task stops and `run!` returns. Keep
`close-application!` in the cleanup path so scene resources are released
before the host destroys the window. Borrowed hosts retain their own policy.

### Protect unsaved work

After opening the application, use `before-stop!` to register a synchronous
check for ordinary stop requests, native quit requests routed through Bamboo
and development restarts. The application can save a draft while
the scene and its resources are still open.

```scheme
(define cancel-check
  (before-stop! app
    (lambda ()
      (if (dirty?) (save-draft!) #t))))
```

Checks run in registration order on the scene thread. Return `#f` or raise
to cancel the request and keep the application running. An exception is
reported on the error port. A later attempt runs the checks again, so make
checkpoint writes safe to repeat. Call `(cancel-check)` to unregister.

`(application-has-stop-checks? app)` reports whether any checks remain.
Under `bamboo dev`, a registered check lets Bamboo request a
[restart on a startup edit](repl.md#automatic-refresh). Set
`BAMBOO_DEV_RESTART=0` to keep manual confirmation.

`(request-stop! app)` returns `#t` on acceptance and `#f` on veto.
An optional zero-argument final action runs after approval and before
dispatch stops. If that action raises, the error propagates and the app
remains running. Repeating an accepted request skips both checks and action.
Direct `close-application!` always performs teardown. Keep it in the cleanup
path and use `request-stop!` for user-facing quit commands.

Only one ShowBase can own the process at a time. An application opens once.
Closing it removes the frame task, releases the [scene](geometry.md),
destroys the owned host and unloads the session's window settings.
Cleanup continues after a failing scene callback and reports errors to
the caller. Repeated close is safe. Make a new application to start again.

## Tool windows

Use `open-tool-window!` for another native window within one desktop
application. Each tool has an independent scene, output and frame callbacks.
The owner steps all of them on the same ShowBase. The tool inherits the
owner's output mode and startup display scale. A headless owner creates
another offscreen buffer. A tool has no default 3D camera or lens.

Import `(bamboo widgets)`, `(bamboo layout)`, `(bamboo actions)` and
`(bamboo action-input)` alongside `(bamboo application)`. Call the following
procedure after opening the main application. Pass a binding shared with
the main editor to display the same document in both windows.

```scheme
(define (open-inspector! owner radius)
  (define tool (open-tool-window! owner (title "Inspector") (size 360 240)))
  (define inputs (make-action-map widget-bindings widget-contexts))
  (define (close!) (request-stop! tool))
  (set-active-contexts! inputs '(ui pointer))
  (attach-action-input! tool inputs)
  (mount-widgets! tool inputs
    (lambda (w h)
      (property-inspector
        (@ (key 'shape))
        (number-field (@ (key 'radius) (label "Radius") (value radius) (minimum 0) (scrub 4)))
        (button (@ (key 'close) (label "Close") (on-click close!)))))
    close!)
  tool)
```

Give each window its own action map. Bamboo routes keyboard and pointer
events through the window's own Panda input graph. Use `request-stop!`
from callbacks. The owner closes a stopped tool during its frame loop.
Outside callbacks, `close-application!` closes a tool immediately.
Closing the owner disposes all remaining tools first. You can open several
tools from one owner. A tool cannot create another tool.

The [Atlas demo](widgets.md#atlas-workbench-prototype) uses this API to
move its inspector between a native window and the main layout. Its
selection, undo history and theme are shared.

## Retina windows

Bamboo enables `dpi-aware` for windows it opens on macOS with Panda 1.11.
The requested `size` and mounted UI dimensions use logical units. For example,
`(size 960 600)` on a 2× display opens a 1920 × 1200 framebuffer with a
960 × 600 layout. The window keeps the same apparent size.

`(application-display-scale app)` returns the startup scale. Multiply a
logical window size by this value before requesting new dimensions through
Panda's `WindowProperties`. Pass Panda pointer coordinates directly to
`ui-hit` and `ui-point`. They account for display scale and canvas fitting.
The scale is fixed for the session. Reopen the window to pick up a different
display density.

An explicit `dpi-aware false` configuration before opening preserves
system scaling. Borrowed hosts, offscreen outputs and the stable 1.10.16
desktop extra keep their existing pixel dimensions and report 1×.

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

`(after-paint! app thunk)` queues a zero-argument procedure on the application
thread. Bamboo runs the batch in registration order after Panda draws and
synchronizes the frame and flips the buffers. A thunk queued by another
thunk waits for the next draw. Closing the application discards pending work.
Tool windows share the owner's draw. A borrowed application schedules a
one-shot task after the host's normal draw task during `advance!`. When
driving an owned application manually with `advance!` outside `step!`,
Bamboo draws a frame itself if callbacks are waiting.

This boundary lets a user see feedback before work begins. A blocking thunk
still delays later input and animation. Use a worker for long-running work
that must leave the interface responsive.

- `(step! app)` steps the owned Panda task manager once. Bamboo schedules
  its callbacks after input events and before Panda's normal draw task.
  `(run! app)` repeats until the window closes or `(request-stop! app)`
  is called. During a frame, request a stop and let the outer scope close
  the application. Recursive steps and recursive dispatch raise errors.
- `(on-update! app proc [name])` and `(on-frame! app proc [name])` return
  cancellation procedures. Both callbacks receive elapsed seconds in registration
  order. The optional name is a nonempty string. For example,
  `(on-update! app move! "Movement")` records time under
  `App:Bamboo:Callbacks:Movement` when [profiling](profiling.md) is enabled.
  `(set-paused! app #t)` suspends updates while frame callbacks and keyboard
  events continue. Pass `#f` to resume. The app chooses its own time cap.
- `(on-frame-sync! app proc [name])` runs a frame callback directly,
  without installing a cooperative scheduler. Use it when the entire
  call chain completes synchronously. It follows the same pause,
  profiling and cancellation rules as `on-frame!`. Keep `on-frame!` for
  callbacks that can call `await`, including through helpers.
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

### Waiting for work on desktop

Import `(srfi 290)` in the module defining a callback. At registration,
`on-update!` and `on-frame!` ask Ocotillo's `scheduler-required?` once.
Compiler-proven call-free callbacks run directly. Others, including calls
through helpers, bind a scheduler from `(ocotillo scheduler)` during dispatch.
For example, to load one region on the next update, register a callback
that cancels itself after delivery.

```scheme
(define (load-once! app region)
  (letrec ((cancel
            (on-update! app
              (lambda (dt)
                (let ((data (await (async (generate-terrain region)))))
                  (cancel)
                  (install-terrain! data))))))
    cancel))
```

Here `generate-terrain` runs on a worker. Desktop `async` can reuse idle
threads across calls. It does not guarantee the same thread every time
or limit concurrent requests. Keep scene changes such as
`install-terrain!` **outside** `async`. The callback resumes on the thread
driving Panda, in its normal registration slot. A ready future returns
immediately. While waiting, the subscription skips new invocations and
retains its original `dt`. Other subscriptions keep running. The next
invocation can start on the frame after completion.

A borrowed host drives delivery with `advance!`. Pausing defers update
resumptions, while frame callbacks continue. Timeouts use elapsed wall
time measured by a monotonic clock and are checked on eligible turns.
Cancellation and close unwind pending waits. Work already running may
still finish. Browser callbacks keep their existing JSPI path.

## Camera

`(set-perspective! lens fov near far)` sets a horizontal field of view in
degrees and positive, increasing clipping distances. Use `(look-at! camera x y z)`
to aim in parent coordinates. `(orbit-camera! camera x y z azimuth elevation radius)`
positions and aims the camera around that point. Angles are degrees.
At zero azimuth the eye faces +Y for Z-up and +Z for Y-up-left. Increasing
azimuth moves the eye toward +X. Elevation must be strictly between −90
and 90 degrees and the radius must be positive. The showcase chooses a
smaller range to keep the camera near the river.

## Screen layers

Import `(bamboo screen)` to draw a HUD or an inset on an open application.
Each layer owns an orthographic camera and a display region. Its root
stays outside the 3D scene. The host can keep its own UI camera active or
turn it off.

With `(ocotillo python)` imported, attach a node to a corner and move it
inward by two percent of the viewport height.

```scheme
(define hud (make-screen-layer app 30))
(define corner (screen-anchor hud 'top-right))
(define label (call-method corner 'attach-new-node "label"))
(call-method label 'set-pos (screen-position hud -.02 -.02))
```

The second argument to `make-screen-layer` is an integer display sort.
Higher values draw later. Optional bounds are a list of output fractions
`(left right bottom top)`, defaulting to `(0 1 0 1)`. By default the layer
preserves the colour underneath. Supply a fourth argument with four RGBA
values between zero and one to clear just that region before drawing.

```scheme
(define inset (make-screen-layer app 40 '(.5 1 0 .5) '(0 0 0 1)))
```

Attach content to `(screen-layer-root hud)` for a centred origin. One
unit spans the viewport height. X increases to the right and Y increases
upward. `screen-position` returns a Panda point in the application's axes.
The shared anchors `top-left`, `top-right`, `bottom-left` and `bottom-right`
follow the corners. Set offsets on their children.

Pass pixel coordinates measured from the upper left of the whole output to
`(screen-point inset x y)`. It returns a two-element list in centred layer
coordinates, or `#f` outside. Drawing and hit testing share pixel boundaries.
The top and left edges belong to the layer. The bottom and right edges
belong to the next layer.

Use `(screen-layer-region hud)` to change the native sort or bounds. After
a resize or a call to `set-dimensions`, the next `advance!` updates the lens,
anchors and hit area even when simulation is paused. Scene disposal releases
the layer. Call `(close-screen-layer! hud)` to release it early. Repeated
calls are safe and leave the host and sibling layers alone.

## Explicit browser page driver

The application API still does not choose page policy or start a browser loop.
The opt-in ES module `tools/browser-driver.mjs` exports
`startBrowserDriver({requestFrame, cancelFrame, document, step, resetClock, close, resize})`.
The optional asynchronous `resize` callback runs before stepping; returning exactly
`false` skips that step and requests a clock reset before the next attempt.
It is an explicit page adapter (also shipped as static JS assets), not an implicitly installed Scheme service or a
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
resume, CSS/native framebuffer resizing, zero-size recovery and cleanup. The
separate [pointer-lock adapter](#explicit-browser-pointer-lock) has deterministic
coverage only. Fullscreen and browser audio have separate opt-in page adapters below;
gamepads, workers and assets remain page/future-adapter work.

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
retires old targets. Fullscreen remains out of scope; pointer lock is a separate
opt-in page adapter below.

### Explicit browser pointer lock

`tools/browser-pointer.mjs` exports `createBrowserPointer({document, canvas})`.
This standalone ES module imports no runtime and discovers no host at
import. It adds no Scheme service or game integration; native `(bamboo pointer)`
semantics are unchanged. The page explicitly supplies the canvas's owner document
and agrees to **one cooperative writer for pointer lock across that document**.
Construction rejects an existing lock (even on that canvas) and another live or
draining adapter. Host/sibling code must not independently request/exit lock while
this authority exists. The module-local WeakMap cannot protect against arbitrary
host writes, separately loaded module copies or different realms. Observing a lock
is not ownership proof. A foreign canvas lock is never overridden or exited.

```javascript
const pointer = createBrowserPointer({ document, canvas });
canvas.addEventListener('click', event => pointer.capture(event));
// Explicit page release/menu policy:
releaseButton.addEventListener('click', () => pointer.release());
// From the page's existing update callback, if wanted:
const [dx, dy] = pointer.consumeMotion();
// Teardown: invalidate now; retain document/canvas until compensation drains.
const finished = pointer.dispose();
await finished;
```

`capture(event)` invokes the browser request **synchronously** and returns whether
it was submitted, not whether capture succeeded. Call only inside a trusted click,
pointer/mouse down/up or keydown listener whose `currentTarget` is exactly the
canvas. A live `navigator.userActivation.isActive === false`, hidden/unfocused
document, disconnected canvas, unsupported request or any occupied/pending lock
rejects submission (`false`). The event checks discourage accidental timer-driven
capture, not malicious code: only the browser enforces real activation. The page
must not synthesize input or call capture from update/resume logic. No listeners
request capture automatically, including after Escape, focus recovery or denial.

| Surface | Meaning |
| --- | --- |
| `requested` | Live intent, cleared by release, denial, loss, blur, hiding or disposal. |
| `captured` | Live intent **and actual** `document.pointerLockElement === canvas`, not request resolution. |
| `pending` | An outstanding request still draining event and, if present, Promise channels; may remain true after capture/loss. |
| `state` | `released`, `pending`, `captured`, `releasing`, `lost`, `denied` or terminal `disposed`; descriptive local lifecycle, not a browser permission diagnosis. |
| `error` | Last request/error-event/exit exception; cleared on new submission. |
| `consumeMotion()` | Consume `[dx, dy]` summed from finite `mousemove.movementX/Y` pairs while actually captured; repeated reads return zero. |
| `release()` | Clear intent and samples immediately, compensate current/late own lock, never release a foreign element. |
| `dispose()` / `finished` | Same completion Promise on repeated calls; invalidate immediately, release owner only after request and actual lock drain. |

Movement starts at zero on acquisition; transitions/loss discard buffered motion.
Reads recheck actual lock, focus and connectivity, including before queued browser
events arrive. Browser movement units/acceleration/coalescing apply: no sensitivity,
normalization, warp, raw/unadjusted option or controller policy is supplied.

Both legacy void and Promise `requestPointerLock()` implementations are supported.
Resolution alone is **never confirmation**. Requests do not overlap: a Promise
request reserves authority until both its outcome event and Promise settle, so a
queued old `pointerlockerror` cannot deny a newer request. Rejections are consumed
immediately (no unhandled rejection); synchronous exceptions report `false` and
`denied`. An error does not revoke a lock already observed in the actual document.
The browser's generic error event carries no request ID or denial reason.

**There is no cancellation API.** Release/disposal while pending retains the
change/error observers and document ownership, exits only this canvas if it later
locks, then waits for actual loss. Motion/visibility/blur listeners detach at once
on disposal; compensation observers detach only when drained. Exit exceptions are
recorded and a subsequent release/dispose/read can retry. No timeout pretends to
cancel a request. If a browser never emits the outcome, a Promise never settles,
exit fails indefinitely, or acquisition and loss both occur between observations,
`finished` may remain pending and the owner stays reserved. A null/foreign change
cannot safely prove that an uncancellable request finished. Keep the document alive
through drain; destroying/navigating the page first prevents a restoration guarantee.
Transient late capture cannot be prevented, only compensated. Under noncooperating
host writes events cannot be attributed safely.

Browser activation, active-document, sandbox (`allow-pointer-lock` in a sandboxed
frame), Escape cooldown and platform restrictions still apply; no portable
permission preflight is assumed. See [MDN requestPointerLock](https://developer.mozilla.org/en-US/docs/Web/API/Element/requestPointerLock),
[void/Promise compatibility](https://developer.mozilla.org/en-US/docs/Web/API/Pointer_Lock_API#handling_promise_and_non-promise_versions_of_requestpointerlock)
and the [Pointer Lock draft](https://www.w3.org/TR/pointerlock-2/).
The opt-in [manual probe](development.md#manual-browser-pointer-lock) performs no
automated activation. **Manual browser pointer lock NOT VALIDATED** by doubles or
WebGL smoke tests. Fullscreen, audio and native/game integration are excluded.

### Explicit browser fullscreen

`tools/browser-fullscreen.mjs` exports
`createBrowserFullscreen({document, element, gestureTarget})`. This explicit,
headless-import-safe JS adapter has no runtime/native dependencies. The page supplies
one connected **light-DOM** element and the explicit control receiving its gesture;
`element.getRootNode()` must be the supplied owner document. Shadow-root targets
are excluded because document fullscreen identity is retargeted. No host discovery,
Scheme service, automatic entry/reentry, pointer-lock calls or focus policy is added.

```javascript
const fullscreen = createBrowserFullscreen({ document, element: surface, gestureTarget: button });
button.addEventListener('click', event => fullscreen.request(event));
releaseButton.addEventListener('click', () => fullscreen.release());
// Teardown outside the gesture handler, keeping the document alive:
await fullscreen.dispose();
```

Construction rejects an already-fullscreen document and another live/draining owner
from this module. The page agrees to **one cooperative fullscreen writer per document**,
including descendant frames and stacked/nested elements affected by exit. Other code
must not request/exit fullscreen while this authority exists. The WeakMap cannot enforce
this across module copies, realms or noncooperating writers. In particular, the API has
no way to enumerate hidden fullscreen flags or exit a particular hidden stack entry.
Do not treat equality of `fullscreenElement` as proof of exclusive authority.

`request(event)` calls `element.requestFullscreen()` synchronously, returning `true`
for submitted standard Promise requests, **not success**. Call only during the currently
executing trusted click, pointer/mouse down/up or keydown handler on `gestureTarget`.
The adapter rejects false/untrusted/mismatched events, a known inactive user activation,
hidden document, disconnected controls/element, unsupported API, occupied fullscreen
or outstanding operation/residual stack (`false`). Retaining an old trusted event is
not allowed by this contract; event checks are not a security boundary. The browser
alone enforces transient activation, active-document and embedding/Permissions Policy
requirements (`allowfullscreen`/`allow="fullscreen"` as applicable).

| Surface | Meaning |
| --- | --- |
| `supported` | Unprefixed request/exit methods and `document.fullscreenEnabled === true`; not a permission or activation guarantee. |
| `requested` | Current intent, cleared by release/dispose, denial, unconfirmed completion or observed actual loss. |
| `active` | Actual topmost `document.fullscreenElement === element`, **even after release/dispose** while exiting; neither intent nor exclusive ownership proof. |
| `pending` | Outstanding entry or exit operation, including a non-Promise entry's unresolved guard; not an indication of active state or hidden stack ownership. |
| `state` | `released`, `pending`, `active`, `lost`, `denied`, `unconfirmed`, terminal `disposed`; descriptive intent lifecycle, not browser permission. |
| `error` | Last request/exit exception or unsupported return error, cleared by a new submission. |
| `release()` | Clear intent immediately; exit only if this exact element is currently topmost; explicit retries after failed exit. |
| `dispose()` / `finished` | Idempotent same completion Promise; invalidate now, retain minimal compensation observation and authority until safe drain. |

The standard mutates fullscreen state and queues notifications before settling the
request Promise; delivery occurs separately in rendering steps. Success may need no
new change event. Failure can reject **without any fullscreenerror**, and a queued
error can arrive after a newer request. Consequently this adapter uses the native
Promise for operation completion and reads actual state for confirmation; it never
waits for or attaches a `fullscreenerror` listener. Element-originated error events
bubble/composed to the document (detached/adopted elements fall back to document),
but carry no request ID. Host diagnostics may observe them without driving adapter
state. Rejections/throws are consumed and recorded, not unhandled. An already observed
actual acquisition wins an inconsistent stale rejection. No overlapping entry/exit
requests are submitted; observers never submit entry.

**Cancellation is unavailable.** Pending release/dispose keeps only one document
`fullscreenchange` observer, compensates late own acquisition, and waits for entry/exit
Promises and actual loss. Promise fulfillment alone cannot declare entry or exit.
If a foreign top obscures an observed own acquisition (or a fulfilled request is first
observed under a foreign top), the guard remains: it never exits that foreign element.
It compensates if our element resurfaces, and requires a null document snapshot before
forgetting a potentially hidden own entry. This can conservatively retain authority
forever even if a foreign transition actually cleared our entry. `exitFullscreen()`
can pop a stack or affect ancestor/descendant documents; safe restoration requires the
cooperative contract, not just the last topmost snapshot. Foreign state is never
adopted, overridden or deliberately exited.

There is no timeout pretending to cancel. A never-settling Promise, rejected/throwing
exit (retry with explicit release/dispose), legacy void request without an observed
acquisition, or permanently obscured stack can leave `finished` pending. Non-Promise
entry reports `false`/`unconfirmed` and retains a late-acquisition guard, not supported
legacy compatibility. Standard rejection drains without an error event. Once drained,
disposal removes its sole listener and reservation; ordinary failures are in `error`,
not rejected `finished`. Keep the document alive until completion: page navigation or
nonconforming browser outcomes after Promise settlement cannot be repaired reliably.
Transient late fullscreen cannot be prevented, only compensated. No unrelated focus,
visibility, input or error listeners are retained.

Fullscreen changes CSS layout only here. The existing canvas resize/driver measures
that layout and serializes native readiness; this adapter never changes canvas buffers,
lenses or fixed-size render targets. Pointer lock remains entirely independent.
See the [Fullscreen standard](https://fullscreen.spec.whatwg.org/) and
[manual probe](development.md#manual-browser-fullscreen).
**Actual fullscreen manual behavior NOT VALIDATED** by deterministic doubles.

## Native audio voices

See the [audio mixer](audio.md) for bus gain, fades, overlapping voices,
streaming and spatial playback.

`(bamboo audio)` supplies scene-owned voices and a desktop mixer.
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
| `(make-voice scene output path [options ...])` | Load through a borrowed manager or mixer bus. The stopped voice starts with loop `#f` and local gain `1.0`. Pass a nonempty OS path without NUL. Optional `(positional #t)` enables spatial sound and `(streaming #t)` requests streaming. |
| `(voice? value)` | Recognize a voice record. |
| `(voice-closed? voice)` | Observe whether its control lifetime has ended, not whether playback has finished. |
| `(play! voice)` / `(stop! voice)` | Delegate playback and stop to the native sound. Stop clears any voice fade and leaves the voice reusable. Native playback and restart behavior applies. |
| `(voice-playing? voice)` | Read native playback status. Null sounds return false. |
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
host and sibling voices remain independent. The game chooses pause policy
and the host controls asset caching. Native loading errors propagate.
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
**NOT VALIDATED**.

### Browser audio activation: backend prerequisite

The initial investigation established a boundary that still applies to native voices. The local Panda
WebAssembly build used by the browser probe has no registered audio backend:
`runtime/panda3d/build.sh` selects `--nothing` and enables Python,
zlib, FreeType, PNG, Direct and GLES2, but no audio backend; its side-module
link contains no audio plugin. `runtime/panda3d/p3dweb.c` registers image types and
WebGL only. Bamboo's `tests/browser.scm` also explicitly selects
`audio-library-name null`. A successful null sound operation is not playback
or activation evidence. These are checked-in build/source findings, not runtime
attestation of every prebuilt Panda wheel.

Walk West's established browser sound path is different: `world_assets.sld`
selects `web-sound`, and `world_web.sld` owns a private, lazily created
`AudioContext`, master output and `browser-clip` objects. Those clips decode and
play on that same context; they do not come from Panda's audio manager.
The game installs its own document-wide wake listeners. Neither the context nor
a manager bridge is supplied to Bamboo or by `web/runtime.js`. Bamboo's browser
probe loads the runtime and Panda, not the game's sound implementation.

Resuming an unrelated context still cannot activate `(bamboo audio)` voices.
With explicit owner approval for the expanded backend scope, Bamboo now offers
its **own actual Web Audio playback path**, not an unlock shim for Panda or the
game. No Walk West changes or private context discovery are involved.

### Owned browser Web Audio backend

`tools/browser-audio.mjs` forwards to the distributed static module exporting
`createBrowserAudio({AudioContext, document, gestureTarget})`. It imports no
runtime and has no import-time side effects. Construction creates only an inert
wrapper: `context` is `null`, state is `uninitialized`, and no device/context or
nodes are allocated. Only an accepted explicit trusted activation gesture calls
`new AudioContext()`, connects a muted owned output and synchronously requests
resume on that same context. Activation never plays. The injected constructor must
create a fresh exclusively owned context, not return a borrowed/game context. The
backend closes it on teardown. A module-local WeakSet rejects observed reuse, not arbitrary
sharing. The five production JS adapters ship as static namespace assets (see
[distribution](development.md#browser-assets-and-small-example)); diagnostic tools
remain checkout-only. The small `(bamboo browser-audio)` ownership bridge below
is a public R7RS library included in the wheel.

```javascript
const audio = createBrowserAudio({ AudioContext, document, gestureTarget: activateButton });
// If using Scheme, transfer ownership before enabling playback controls (below).
activateButton.addEventListener('click', event => audio.activate(event));
let wind;
// Separate explicit controls; production handlers must display/catch errors.
loadButton.addEventListener('click', async () => {
  try {
    if (!audio.active) throw new Error('Activate first; actual state must be running');
    const buffer = await audio.load(async () => {
      const response = await fetch(explicitAssetURL); // explicit URL/auth/abort policy
      if (!response.ok) throw new Error(`Asset HTTP ${response.status}`);
      return response.arrayBuffer();
    });
    wind?.dispose();
    wind = audio.createVoice(buffer, { gain: 0.2, loop: true }); // stopped
  } catch (error) { console.error(error); }
});
playButton.addEventListener('click', () => { // no automatic play after load/resume
  try { wind?.play(); } catch (error) { console.error(error); }
});
stopButton.addEventListener('click', () => wind?.stop());
// After disposing the real Scheme scene (or explicitly on a standalone page):
await audio.dispose(); // same Promise as audio.finished
```

For actual Bamboo scene ownership, explicitly transfer the whole backend with
`(own-browser-audio! scene backend)` from `(bamboo browser-audio)`. It validates a
callable `dispose`, registers a **Scheme lambda** with real `on-dispose!`, and returns
the exact backend. Registration failure attempts disposal and preserves the original
error. No Panda imports or device work occur on bridge import. One backend should
belong to one scene; use separate backends for independently disposable scenes.

```scheme
(import (bamboo browser-audio))
;; scene is a real make-scene/application-scene result, retained by this session.
(define (bind-audio! backend)
  (own-browser-audio! scene backend)
  #t)
```

The page passes `audio` to its retained `session.get('bind-audio!')` procedure using
the embedding runtime's established `callScheme`/`callPromising` path, awaits the
`#t` acknowledgement, and only then enables controls. On bridge invocation failure,
`await audio.dispose()` before releasing proxies. The registered Scheme lambda uses
Ocotillo `call-method` on the foreign backend's `dispose`. Scene disposal synchronously
invalidates voices and disconnects the graph **before removing the real root**; it
does not await JavaScript Promises. After disposing the scene, the page must separately
await `audio.finished` before releasing procedure/session proxies. Async close errors
reject `finished` and appear on `error`, not in Scheme's synchronous cleanup report.
The headless SRFI 64 suite verifies real scene registration, rollback and sibling
isolation using foreign Python methods. Separately, `make check-browser-audio`
validates actual JS → Pyodide JsProxy → Ocotillo → Scheme scene transport in
headless Chromium with the production backend and an injected recording audio
protocol fake. It checks stop/disconnect before close, cleanup before root removal,
late decode/activation, repeated cleanup and unrelated sibling/host survival.
It never creates a real AudioContext, dispatches input or uses an audio device.
`procedure?` already duck-checks Python callability in this Ocotillo runtime;
`call-method` correctly invokes the JsProxy method without an extra receiver.
Native `get_sound` remains separate; there is no Panda manager bridge.

| Operation / observation | Contract |
| --- | --- |
| `activate(event)` | Synchronously call this playback context's `resume()` inside a trusted click/pointer/mouse down/up or keydown listener on exactly `gestureTarget`. Refuse hidden/disconnected controls, inactive user activation, overlap or closed/disposed backend. Return submission boolean, not success. Browser enforcement is authoritative; the checks are not a security boundary. |
| `active`, `state`, `pending`, `error`, `disposed`, `context` | Active requires explicit authorization AND actual `running`. Promise fulfillment alone is insufficient. State is `uninitialized`, native state or `disposed`; pending is resume in flight. `context` is null until the accepted gesture acquires it, then exposes exact ownership identity for diagnostics/generated buffers, not permission for other writers. |
| `createVoice(audioBuffer, {gain=1, loop=false})` | Require an already acquired live context (otherwise reject with explicit activation required), validate buffer/settings and construct a stopped reusable voice. Does not require current running/authorized state. Buffer is borrowed; native source assignment makes the final brand check on play. |
| `decode(encodedArrayBuffer)` | Decode nonempty bytes on this exact context, resolving an AudioBuffer, never a playing voice. Native decode may detach input: supply bytes you can relinquish. Reject late completion after closure/disposal. |
| `load(loadBytes)` | Await explicit caller callback returning encoded ArrayBuffer, then decode. Caller supplies fetch/asset/auth/abort policy; no arbitrary URL fetch, cache or retry. Late fetch/decode cannot resurrect disposed resources. |
| `voice.play()` / `voice.stop()` | Play requires active authorization and actual running state; restart from zero with a fresh source. Graph: source → per-voice gain → owned mute gate → exact context destination. No overlap within one voice. Stop is reusable and idempotent, including after disposal. Natural end affects only its own source generation. |
| `voice.setLoop(boolean)` / `voice.setGain(number)` | Validate before mutation, finite gain in [0,1]; update live source/gain and replay settings. |
| `voice.playing`, `disposed`, `loop`, `gain` | Source lifetime and control/settings observations, not proof of audibility. |
| `voice.dispose()` | Permanent invalidation, stop/disconnect and release references; idempotent even after failure. Play/setters reject disposed voices. |
| `dispose()`, `finished` | Immediately mute, invalidate, dispose voices in reverse order, disconnect graph/remove listener before closing owned context. Return the same `finished` Promise on every call. Reject cleanup/close failures, including fulfillment without actual closed state. Never wait for uncancellable resume/decode/fetch. |

There are no visibility listeners, automatic resumes, autoplay, global wake/input
listeners, pointer/fullscreen/resize changes or automatic backend replacement.
Observed suspension/interruption retires playing sources, mutes and revokes
authorization. Later running-state recovery never reactivates or replays them;
retry requires another explicit gesture. External closure disposes voices.
Lazy graph acquisition failure rolls back nodes/context and permanently invalidates
the partial backend, preserving the original failure on `error`. Constructor failure
before acquiring a context permits another explicit gesture retry. `createVoice`,
`decode` and `load` reject before context acquisition; `load` never invokes its
callback in that case. Disposing a never-activated wrapper succeeds without creating
or closing a context. Accepted retries reuse the acquired context, never replace it.
Await/catch `decode` and `load` errors explicitly. `finished` is internally observed
for synchronous Scheme cleanup safety but still rejects for awaiters; inspect
`error` too. A failed native stop/close cannot guarantee device silence, though
invalidation and other cleanup continue. Disposal never waits on pending fetch,
decode or resume; those operations may remain browser-pending. No mixing, ramps,
spatial/group policy or browser lifecycle composition is provided.

The opt-in `tools/browser-audio.html` uses **this same backend**, defaulting to a
separate explicit Play request for generated PCM silence at gain zero. An unchecked
optional audible-mode control lets the user request a short generated tone instead.
Activation alone does not play. Status reports actual running state and source
lifetime, not proof of speaker output. See the [manual checklist](development.md#manual-browser-audio).
The user manually tested the standalone JS audio probe and reported **“all good”**.
Browser/version, OS and an audible-specific checklist were not supplied for that
standalone report. After the integrated real-context scene checklist, the user
subsequently reports **“no errors”** and authorizes 0.2.0; no OS/browser/version,
audible-output or individual race/denial matrix was supplied for that run either.
For that opt-in mode run `make serve-browser-audio`, open the printed `?scene=1`
URL yourself and Construct; controls remain inert until the real scene acknowledges
ownership. Dispose calls real Scheme scene disposal and then awaits backend close.
The server requires an explicit local `BAMBOO_BROWSER_RUNTIME`, reads it only,
never opens a browser and does not start the game. Its JS fallback disposal also runs after Scheme
cleanup, so the positive manual report alone cannot isolate the Scheme cleanup
path; the separate injected-fake transport probe above does. Speaker output
remains **NOT VALIDATED**. No autonomous device activation, playback, input
simulation, focus, pointer or fullscreen operations were performed.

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

## Combined browser lifecycle probe

This approved checkout-only slice composes the independent adapters around **one
persistent owned Bamboo application and its actual scene**. It is not a game,
Walk West integration, release, or permission-platform acceptance. The production
composition now also ships among the static JS assets; the diagnostic fixture does not.
`tests/browser-lifecycle.scm` retains the app/output and explicitly selected lens;
it renders a triangle and verifies actual screenshot dimensions and RGB each step.
The Panda host deliberately uses null audio; the explicitly scene-owned Web Audio
backend is independent and does not replace a Panda AudioManager.

`tools/browser-lifecycle.mjs` exports `startBrowserLifecycle` with explicit
`scene`, document/canvas, already-constructed pointer/fullscreen/audio adapters,
RAF/cancel/DPR functions and optional `onFrame`/`onResize` diagnostics. The scene
transport calls retained Scheme procedures through runtime `callScheme`. Ownership
is acknowledged by `probe-own-audio!` / real `own-browser-audio!` **before** frames
start. Reset, native sizing, step, status and close share one Promise queue, so no
Scheme entries overlap. Pointer motion is consumed once per step into Scheme
counters, not a gameplay controller. `capture(event)`, `fullscreen(event)` and
`activate(event)` are synchronous, independent gesture submissions, not success
claims. No constructor, resume/visibility hook or status request captures, enters
fullscreen, activates audio or plays. Audio state restoration revokes prior
permission and does not replay; visibility alone is not an AudioContext loss signal.

`dispose()` immediately disables gesture submission, invalidates resize/RAF work,
and starts pointer/fullscreen compensation; the driver drains current callbacks
before closing the real app. Scene cleanup invalidates audio before removing its
root and destroying the host. The page awaits audio close and permission drains
before releasing procedure/session proxies. `bridgeCleanup` records whether
Scheme actually invalidated audio; fallback disposal on failed cleanup is not
bridge evidence. Cleanup attempts continue after failures and reject explicitly.
**Never await dispose from a lifecycle callback.** Pending browser requests cannot
be canceled and may keep cleanup pending indefinitely; there is no fake successful
timeout. `pagehide` initiates best-effort cleanup, not guaranteed browser unload
completion. Manual Start may still be loading when a page leaves; completion
immediately closes rather than enabling controls.

The CSS contract is borderless, padding-free, untransformed canvas sizing independent
of backing attributes. Actual native readiness is checked before updating only the
selected lens or stepping. Device DPR is reported, but framebuffer policy remains
**pixelRatio 1**. Zero CSS size suspends stepping; recovery and visibility resume
reset Panda's actual clock. No fixed-size render target is recreated, and no
borrowed lens or native pointer behavior is changed.

Run `UV_OFFLINE=1 make check-browser-lifecycle` for the real retained application,
Pyodide/Ocotillo/Panda WebGL2 transport with isolated protocol doubles for all
permission/audio operations. No fake trusted event is dispatched to real DOM and
no real pointer/fullscreen request or AudioContext is made. The **same Scheme
application and composition module** back `UV_OFFLINE=1 make serve-browser-lifecycle`:
it prints a local URL, never opens a window. Open it yourself and follow the exact
[manual checklist](development.md#combined-browser-lifecycle-checklist).

### Standalone example host boundary

The page adapters above remain the five canonical wheel assets. The sdist example
now includes a portable Node server and Bamboo-owned generic Pyodide bootstrap;
it requires `BAMBOO_BROWSER_RUNTIME` with the exact supported manifest, and explicit
installed `BAMBOO_BROWSER_ASSETS`/compiled `BAMBOO_BROWSER_BUILD` when run outside a
checkout. No game root/runtime.js/installGame, arbitrary wheel scan, npm install or
runtime download is implied. It loads only Panda/Pillow and an Ocotillo dependency
archive, uses `/bamboo` rather than a game virtual root, and retains/destroys
procedure/session proxies under the same lifecycle ownership. Runtime features do
not imply actual pointer/fullscreen/audio permission or device support.
See [exact versions, offline assembly and outside-checkout commands](development.md#explicit-offline-browser-runtime-contract).
The custom browser Panda 1.11.0 build is independent of the desktop wheels. Automated checks remain passive
framebuffer assertions and isolated protocol fakes. The user reports the standalone
setup “yep works great”; OS/browser/version, audible-output specifics and individual
denial/race coverage were not supplied. This is not exhaustive device validation.

## Bind a scene property to reactive state

Bamboo installs Ocotillo Reactive without Qt. Import `(bamboo bindings)`
where you need subscriptions. Audio and other low-level libraries work
independently. For a voice owned by the same scene, create the voice
first, then bind its gain.

```scheme
(import (scheme base) (reactive) (bamboo bindings) (bamboo audio))

(define-reactive master-volume 0.8)
(define-reactive music-volume 0.5)
(define-reactive muted? #f)

(define (bind-music! scene voice)
  (bind! scene (if muted? 0.0 (* master-volume music-volume))
    (lambda (gain) (set-voice-gain! voice gain))))
```

`(bind-music! scene voice)` immediately sets gain to 0.4. Running
`(set! muted? #t)` sets it to zero. Keep both volumes between zero and one.
The returned zero-argument procedure stops the binding early. Call it
before closing a voice independently. Scene disposal stops delivery
automatically, including during other cleanup callbacks.

Create bindings and change their inputs on the scene thread. Delivery
is synchronous. A callback on another thread raises an error. Bring
worker results back to the scene thread before assigning reactive state.
