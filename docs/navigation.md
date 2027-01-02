# Screen navigation and world labels

A navigator owns the active [control group](controls.md), pause flag and
one [overlay layer](controls.md#overlays-and-focus-scopes) for a stack of
screens. Use a screen for a place you can return to, such as Inventory.
Use a dialog for a short decision within that screen.

## Mount a navigator

The following example assumes an open application named `app`. The
first screen is the root. Each factory receives a redraw callback and
returns controls for that visit. The builder receives logical width and
height, just like `mount-ui-sync!`.

```scheme
(import (scheme base) (bamboo actions) (bamboo action-input)
        (bamboo interaction) (bamboo layout)
        (bamboo navigation))

(define commands
  (make-action-map (append control-bindings pointer-bindings)
                   (list control-context pointer-context)))
(set-active-contexts! commands '(ui pointer))
(attach-action-input! app commands (navigation-gamepad))

(define (one-button id label action)
  (lambda (redraw!)
    (make-controls (list (button-behavior id label action)) redraw!)))

(define (caption id label)
  (lambda (w h)
    (stack (@ (style (align 'center)))
      (row (@ (key id) (style (padding 20) (background "#183047")))
           (text label (@ (style (color "#ffffff"))))))))

(define nav
  (make-navigator
    (screen 'play
      (one-button 'open "Inventory" (lambda () (push-screen! nav 'inventory)))
      (caption 'open "Inventory"))
    (retain
      (screen 'inventory
        (one-button 'close "Back" (lambda () (pop-screen! nav)))
        (caption 'close "Back")
        (pause-world #t)))))

(mount-navigator! app nav commands (lambda () (pop-screen! nav)) 640 480 50)
```

Press Enter to switch screens. Esc invokes the back procedure when a
dialog, popup or text editor has not already handled it. The last three
numbers are minimum canvas width, minimum height and display order.
Overlays draw one order higher. An optional final procedure supplies
pointer coordinates in output pixels or `#f` outside the window.

Mount once per navigator. The mount attaches the control input listener.
The application owns the [action map and device adapter](actions.md).
Use one authority for application pause. A screen with `(pause-world #t)`
stops `on-update!` while frame callbacks keep running. The default is
`#f`, including when a new screen covers an already paused screen.

## History and lifetime

| Call | Effect |
| --- | --- |
| `(push-screen! nav 'inventory)` | Cover the active screen and preserve its controls and focus. |
| `(pop-screen! nav)` | Restore the previous screen. At the root return `#f` and leave it active. |
| `(replace-screen! nav 'inventory)` | Replace the top entry. Replacing it with its own name creates fresh controls. |
| `(reset-screens! nav 'play)` | Drop the stack and make the destination the only entry. |
| `(current-screen nav)` | Read the active name. |
| `(navigator-controls nav)` | Read the active group for rendering focus and control state. |
| `(navigator-view nav)` | Access the active UI mount. |
| `(screen-view nav 'inventory)` | Access a named mount, including one that is hidden. |
| `(navigator-overlays nav)` | Access the shared root for dialogs, popovers and tooltips. |
| `(set-navigator-motion! nav #f)` | Disable motion on every screen and the overlay layer. |

Each name can appear once in the stack. Dismiss overlays before switching
screens. Switching disconnects the previous group and cancels held
navigation repeats. A failed control factory leaves the existing group
in charge. Layout and painting happen on the next frame.

Each screen has one display layer. The navigator shares font measurements,
decorative textures and surface geometry between them. Covered screens
keep their layout. Popping a screen normally releases its controls,
reactive subscriptions and drawn content. Wrap the screen declaration in
`(retain (screen ...))` to keep those between visits. The screen name
identifies the retained content. This trades memory for faster returns.
See [retaining widget content](widgets.md#retaining-widget-content) for
the same choice inside a layout.

A hidden screen tracks invalidations and defers building until visible.
For ordinary Scheme data, mark a changed screen with
`(invalidate-ui! (screen-view nav 'inventory))`. Unchanged screens
replay keyed `transition-enter` effects on their existing nodes.

Use `(on-screen-close (lambda (group) ...))` to release resources owned by
a group. This runs when that group is discarded, including replacement
with fresh controls or scene disposal. Simply covering a screen keeps
its group alive. Scene disposal also detaches input and closes all layers.

For independent UI layers, `(make-ui-mounter app)` returns a procedure
that takes a builder and the same options as `mount-ui-sync!`. Calls to
that procedure share renderer resources. `set-ui-visible!` suspends or
resumes a mount and `ui-visible?` reports its state. A suspended view
ignores hit tests. Use `discard-ui-content!` on a hidden view to free
its layout and draws. The next visit rebuilds them.

## Prepare a screen during loading

By default the first visit builds the controls, layout and native nodes.
To do that work during loading, use the retained Inventory from the
example above. After mounting the navigator and before starting play, call

```scheme
(prepare-screen! nav 'inventory)
```

Preparation runs synchronously on the scene thread. The screen must
be declared with `retain` and be outside the stack. The active screen
keeps its input, focus, overlay layer and pause policy. The player sees
the entrance animation on first opening. The call does not draw a frame
or advance the simulation.

Inside the builder, use `(screen-controls nav 'inventory)` for that
screen's controls. `(navigator-controls nav)` still identifies the
visible group. A named screen without a group yet returns `#f`.

Preparing an unchanged screen again skips the build. If reactive data
or window dimensions change, the next preparation or visible frame
refreshes the screen. For a standalone hidden UI mount, use
`(prepare-ui! view)`. Layout and paint observers also run during
preparation, so keep gameplay side effects in input and update handlers.

## Place a world label

On [Bell Island](menu.md#bell-island), the treasure label tracks a point
above the chest as the camera moves. Its appearance changes only when
the keeper enters or leaves interaction range.

```scheme
(import (scheme base) (bamboo layout) (bamboo ui) (bamboo world-ui))

;; chest is a native NodePath in a Z-up game.
(define target (world-anchor chest 0 0 1.6))
(define hud
  (mount-ui-sync! app
    (lambda (w h)
      (stack
        (row (@ (key 'hint) (style (width 160) (height 40) (background "#14283e")
             (justify 'center) (align 'center))) (text "Open chest"))))))

(define (place-hint!) (place-world-anchor! app hud 'hint target))
(on-ui-paint! hud place-hint!)
```

The coordinates are local to the target. Call `place-hint!` after moving
the target or camera, changing the lens, or repainting the HUD. It moves
the label's bottom center and returns its logical point. It hides the
label outside the camera frustum or when the target path is empty.
Projection does not test occlusion against the scene.

Use a dedicated, unanimated key in a full-window HUD. Native movement
leaves the layout and hit rectangles in place, so keep interactive
controls separate. For another camera or a custom layout, call
`(project-anchor target camera lens width height)` with the lens's camera
path and logical viewport dimensions. It returns `(x y)` from the top
left, or `#f` outside the frustum.
