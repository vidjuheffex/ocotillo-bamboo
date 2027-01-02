# Actions and rebinding

Use `(bamboo actions)` when an application needs configurable controls.
It runs without Panda3D. Each application supplies its own names, default
controls, active contexts and storage. The simpler [keyboard API](application.md#frames-and-input)
remains available independently.

## Route a press

This viewer accepts two controls for opening a selection. Its confirmation
dialog reuses Enter. Only the first matching context receives each press.

```scheme
(import (scheme base) (scheme write) (bamboo actions))

(define controls
  (make-action-map
    '((inspect (key enter) (gamepad-button south))
      (outline (chord (key control) (key enter)))
      (accept (key enter))
      (zoom-in (wheel up))
      (pan-left (gamepad-axis horizontal -)))
    '((viewer inspect outline zoom-in pan-left)
      (dialog accept))))

(set-active-contexts! controls '(viewer))
(define unsubscribe
  (on-action! controls 'inspect
    (lambda (phase value) (write (list phase value)) (newline))))
(send-input! controls '(key enter) #t)
(send-input! controls '(key enter) #f)
(set-active-contexts! controls '((modal dialog) viewer))
```

`(make-action-map)` creates an empty map. With arguments, give one list
of action rows and one of context rows. Both start each row with a unique
symbol. An action can have zero or more alternatives. A context references
actions in declaration order. All contexts start inactive.

An optional third argument lists pairs of contexts allowed to coexist.
For example, `'((viewer tools) (drawing tools))` makes viewer and drawing
mutually exclusive. Omitting it allows all combinations. Pass active
contexts in priority order. A modal entry blocks every context below it,
even when the modal has no binding for the input. Covering or removing
a context cancels its contributions. A held source keeps its original
route until released or canceled and cannot activate a newly exposed page.

## Controls and transitions

| Device | Binding | Input to `send-input!` |
| --- | --- | --- |
| `keyboard` | `(key a)` | Layout key and a boolean |
| `keyboard` | `(physical-key q)` | Physical position and a boolean |
| `pointer` | `(pointer-button mouse1)` | Button and a boolean |
| `pointer` | `(wheel up)` | Send `#t` per step for up, down, left or right |
| `gamepad` | `(gamepad-button south)` | Button and a boolean |
| `gamepad` | `(gamepad-axis horizontal -)` | Send `(gamepad-axis horizontal)` with a number from −1 to 1 |

Use `+` and `-` to bind each axis direction separately. Zero releases both.
Apply a dead zone before feeding noisy readings. Wheel steps produce a press
and release together. Text input and character repeat use the host's own
[text events](#text-events).

A chord lists distinct buttons on one device with its trigger last.
Hold the modifiers first. The longest matching chord in a context wins,
then declaration order breaks ties. Releasing a modifier ends the chord.
Exact duplicate gestures within a context are invalid.

`(action-down? controls 'inspect)` reports whether the action is held.
`(action-value controls 'inspect)` returns the strongest magnitude across
its inputs, between 0 and 1. A button contributes 1. Two alternatives
give one press and releasing one leaves the other active.

`on-action!` delivers `press`, `change`, `release` or `cancel` and the new
value synchronously. A tap between frames delivers both edges. Repeated
down events do nothing. If a handler switches contexts, other listeners receive
the press before its cancellation. Call the returned procedure to unsubscribe.

Call `(release-input! controls)` on focus loss. Previously held sources
need an up or neutral event. `(disconnect-input! controls 'gamepad)`
forgets that device's inputs and cancels its pending capture. Other device
families retain their state.

## Hold to repeat

In `make compendium`, hold Down to move through the catalog. The initial
press moves one row immediately. After a 350 ms pause the next step fires,
then the interval shrinks from 120 ms to 40 ms over 1.5 seconds.

```scheme
(define directions '(up down left right))
(define stop-repeat
  (action-repeat! inputs directions
    (repeat-delay .35) (repeat-interval .12) (accelerate-to .04 1.5)))

(on-action! inputs 'down
  (lambda (phase value)
    (when (memq phase '(press repeat)) (move! 'down))))
```

Use an action map with the four named actions. All times are positive
seconds. The delay and interval above are the defaults. Omit `accelerate-to`
for a steady pace. A repeat delivers the current magnitude and leaves
`action-down?` unchanged. Other actions keep their usual phases.

Each call creates one group. The most recent press takes over and releasing
it stops the clock, even if an older direction is still down. Register
independent groups separately. `(action-repeat? inputs 'down)` checks for
an existing policy. Call `(stop-repeat)` to remove the policy, or
`(cancel-action-repeats! inputs directions)` to stop current repeats
until a fresh press. Losing focus or canceling an action stops its repeats.

`attach-action-input!` advances the clock automatically. A custom host
calls `(advance-actions! inputs elapsed-seconds)` once per frame instead.
A slow frame emits at most one repeat per group, so resuming after a
stall cannot skip through an entire menu.

## Text events

`attach-controls!` routes the map's text input to the active focus scope.
For a custom handler like the Compendium's search field, register a
receiver with `on-text-input!`. Return true to consume an event and
suppress the corresponding shortcut on that map. Newest receivers run
first. Call the returned procedure to disconnect.

```scheme
(define stop-text
  (on-text-input! inputs
    (lambda (event data) (control-text-event! group event data))))
(begin-text! group 'search)
(send-text! inputs 'preedit "に")
(send-text! inputs 'text "日")
```

Use `desktop-text-event!` from `(bamboo interaction)` for desktop clipboard
access. A custom host forwards key edges through `send-input!` as usual.
The receiver gets `key` or `repeat-key` with `(name shift? shortcut?)`,
`raw` with a physical key name, `blur` with `#f`, and `text` or `preedit`
with a string. Forward host command repeats with
`(send-text! inputs 'repeat-key 'backspace)`.

The desktop adapter listens for [Panda button thrower](https://docs.panda3d.org/1.10/python/reference/panda3d.core.ButtonThrower)
keystrokes and candidate strings. IME availability depends on the host
and its input backend. The editor draws the composition preview.
The host provides candidate selection and the font determines glyph coverage.

## Capture, edit and save

```scheme
(define candidate #f)
(define cancel
  (capture-binding! controls 'keyboard
    (lambda (binding) (set! candidate binding))))
(send-input! controls '(key i) #t)
(send-input! controls '(key i) #f)
(binding-conflicts controls 'inspect candidate)
(replace-bindings! controls (list (list 'inspect 'keyboard candidate)))
(action-bindings controls 'inspect 'keyboard)
```

Capture delivers one new gesture without applying it. Call `(cancel)` to
stop listening. Only one capture can run per map. Held inputs must return
to neutral. Use `key` or `physical-key` as the selector to choose one report
from a keyboard. The other keyboard stream is suppressed through the captured
press. The optional fourth argument sets the axis threshold in (0, 1],
default 0.5. A fifth argument supplies required chord modifiers, for example
`'((key control))`. Press them before the trigger. Check
`(binding-capture? controls)` while listening. Losing focus or
disconnecting the target device ends capture without a candidate.

`binding-conflicts` lists other actions with the same gesture in contexts
that can coexist, including inactive ones. Priority can intentionally
resolve overlaps across contexts. Applications decide whether to keep
those overlaps, cancel, replace, or swap. A batch is validated against
the final assignment before changing held actions or publishing events.

```scheme
;; After the player confirms, exchange only the two selected gestures.
(swap-bindings! controls 'inspect '(key i)
                         'outline '(chord (key control) (key enter)))
(default-action-bindings controls 'inspect 'keyboard) ; ((key enter))
(replace-bindings! controls '((zoom-in pointer)))
(define saved (binding-overrides controls))
(reset-bindings! controls 'zoom-in 'pointer) ; inherit the original wheel
(reset-bindings! controls)                  ; inherit every default
(load-binding-overrides! controls saved)
```

`swap-bindings!` requires two distinct actions and two current gestures
on the same device. Other alternatives keep their positions. A stale
selection or ambiguous result raises an error and leaves both assignments
untouched. Swapping back to the declared defaults drops those overrides.
Use `default-action-bindings` to preview an individual reset. If another
action has taken that gesture, offer a swap before resetting.

The [Controls screen](menu.md#remap-controls) in The Last Beacon shows
how to keep menu navigation available and save changes automatically.

Store the result of `binding-overrides` with Scheme `write` and recover
it with `read`. The format is `(bamboo-bindings 1 (action device binding ...) ...)`.
A missing row inherits the defaults. An empty row explicitly unbinds that
device. Loading replaces the complete set of overrides. Unsupported versions,
unknown actions, duplicate rows and malformed gestures raise an error
without changing the map. The loader never evaluates the data.

## Connect a Panda application

Import `(bamboo action-input)` alongside `(bamboo actions)`. After opening
an application, call `(define detach (attach-action-input! app controls))`.
One private button thrower handles logical keys, raw keyboard positions,
mouse buttons and wheel events on the host's first watcher. Raw events
depend on platform support. There is no thrower on an offscreen host.
The adapter handles focus loss and releases its subscriptions when the
scene closes. Call `(detach)` for early removal. A map can have one adapter
at a time.

### Menu navigation

Pass `(navigation-gamepad)` as the third argument to include a controller.
This example uses the standard bindings from `(bamboo interaction)`. The
[controls channel](controls.md#input-and-focus) handles directional repeat
for you. On a custom map, register [repeat](#hold-to-repeat) yourself.

```scheme
(define inputs (make-action-map control-bindings (list control-context)))
(set-active-contexts! inputs '(ui))
(define detach (attach-action-input! app inputs (navigation-gamepad)))
```

Bamboo checks [Panda's device manager](https://docs.panda3d.org/1.10/python/reference/panda3d.core.InputDeviceManager)
on the first frame and listens for connections. The first available pad
stays active until it disconnects. Losing it cancels its holds and repeats
before another pad takes over. Pass a zero-argument procedure to
`navigation-gamepad` to choose a connected Panda device yourself. Return
`#f` when none is available.

Use these names with `gamepad-button` in your own bindings.

| Control | Names |
| --- | --- |
| Left stick | `stick-up`, `stick-down`, `stick-left`, `stick-right` |
| D-pad | `up`, `down`, `left`, `right` |
| Face buttons by position | `south`, `east`, `north`, `west` |
| Shoulders and Start | `lshoulder`, `rshoulder`, `start` |

On macOS, Bamboo recognizes the Xbox Wireless Controller Bluetooth layout
with 20 button slots and no reported right X axis. It reads the physical
face buttons, bumpers, Menu and D-pad from that layout. Other layouts
continue to use Panda's button names.

For example, `(up (key arrow_up) (gamepad-button up) (gamepad-button stick-up))`
lets any of three inputs hold the same action. Releasing one leaves the
others down.

Custom hosts can feed both left-stick axes together. Each axis runs from
−1 to 1, with positive values pointing right and up. After connection or
focus loss, center the stick to arm it.

```scheme
(set-stick-thresholds! inputs .55 .35 .15)  ; defaults
(send-stick! inputs 0 0)
(send-stick! inputs .8 .2)                 ; right
(send-stick! inputs .7 .75)                ; still right near the diagonal
(send-stick! inputs .3 .9)                 ; release right, press up
(send-stick! inputs 0 0)                   ; release up
```

The strongest axis engages at 0.55. An exact tie at engagement favors
vertical movement. The current direction stays active above 0.35 until
another direction reaches the engage threshold and leads by more than
0.15. This keeps small movements near a diagonal from restarting repeat.

### Adaptive prompts

Import `(bamboo prompts)` and build the hints inside a mounted UI. Try
`make compendium` and switch between the arrow keys and left stick. The
bright dot marks the face button's position. In `make settings`, change
the sound preview shortcut and watch its keycap update.

![Compendium with controller prompts for actions, filtering, sorting and back](assets/compendium-gamepad.png)

```scheme
(define (footer w h)
  (row (@ (style (gap 18)))
    (action-prompt inputs 'accept "Equip")
    (action-prompt inputs 'back "Back")))
```

`action-prompt` accepts an optional fourth argument, a control theme.
It defaults to `night-theme`. Use `action-label` for plain text or
`prompt-binding` for the binding data to draw your own icons. Both take
the map and action ID. Use `binding-label` to format a specific binding.
Use `(binding-prompt '(gamepad-button south) "Equip")` to draw an
explicit binding with the same visual style. It accepts an optional
theme and returns `#f` for a missing binding. This lets a
[prepared screen](navigation.md#prepare-a-screen-during-loading) build
keyboard and gamepad hints before the player picks a device.

`(action-device inputs)` starts at `keyboard`. Bound presses, capture and
handled text input switch the prompts. Raw gamepad axes must reach 0.5
in magnitude to count. Repeats and releases leave the device unchanged.
Disconnecting the active device restores keyboard hints.

The first binding for the device wins. Keyboard and pointer can fall back
to each other. A missing binding returns `#f`, which layouts omit. The
view chooses which actions to show in each context. Reading prompts also
tracks binding edits, including resets. Device and override state use
Reactive cells created outside document history. A batch updates watchers with the final
prompt and leaves the application's undo and redo steps intact.

### Custom readers

For one connected Panda gamepad, supply a reader as the optional third
argument. Each row pairs the symbol used by the map with a native button
handle or axis enum. The last argument to `panda-gamepad-reader` is a
dead zone from zero up to but excluding one.

```scheme
(define sample
  (panda-gamepad-reader pad
    (list (list 'south south-button))
    (list (list 'horizontal left-stick-x)) .15))
(define detach-with-pad (attach-action-input! app controls sample))
```

A custom reader can return a full list of `(source value)` samples each
frame, or `#f` on disconnect. Keep a stable source list while connected.
The initial reading establishes neutral state, so holding a button while
connecting cannot issue a command. The application chooses the device,
how it is discovered and how to name its controls. Browser hosts can feed
the same map directly and retain control of trusted click and focus events.
