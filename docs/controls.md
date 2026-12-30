# Controls and styling

Run `make settings` to try the Ridgepack settings window. Drag either
volume slider to zero, then back up without releasing it. The preview
button disables and re-enables during the drag. Press **P** or click
**Play test sound** to request Panda's built-in GUI click. Audio plays
only on request.

- Use **Tab** or **Up / Down** for focus and **Left / Right** to adjust.
  **Enter** or **Space** activates a control. **Esc** cancels a selection,
  closes a dialog or exits the example.
- The first gamepad connected at launch uses its directional pad, south
  button for accept, east for back and north for audio preview.
- The theme list shows three entries at a time. Use the wheel or arrows
  to reach the fourth. High contrast overrides the palette. Reduce motion
  disables the standard control color transitions.
- Landscape detail changes the banner's texture resolution. Window size
  requests a desktop resize. Changes last for this session only.
- Change shortcut captures the next logical keyboard key for preview.
  Navigation keys remain reserved. Restore defaults opens a separate
  focus group that takes input until you confirm or cancel.

## Bind a value

`(bamboo controls)` handles interaction in Scheme. `(bamboo control-style)`
supplies a default presentation that returns [flow objects](layout.md).
The following procedure installs a slider on an open Bamboo application.

```scheme
(import (scheme base) (reactive) (bamboo application)
        (bamboo layout) (bamboo ui) (bamboo actions) (bamboo action-input)
        (bamboo controls) (bamboo control-style) (bamboo control-input))

(define-reactive level 60)

(define (install! app)
  (define volume (slider 'volume "Volume" (bind-value level) 0 100 1))
  (define view #f)
  (define (redraw!) (invalidate-ui! view))
  (define group (make-controls (list volume) redraw!))
  (define inputs
    (make-action-map (append control-bindings pointer-bindings)
                     (list control-context pointer-context)))
  (set! view (mount-ui! app
    (lambda (w h)
      (column (padding 24) (control-view group volume night-theme)))))
  (set-active-contexts! inputs '(ui pointer))
  (attach-action-input! app inputs)
  (attach-controls! app view group inputs (lambda () (request-stop! app))))
```

Each group needs unique symbol IDs. `bind-value` expands to a reader and
writer for an assignable variable. Use `value-binding` with two procedures
for a custom model. The view tracks reactive reads during presentation.
The group's change callback also covers ordinary mutable state such as
keyboard focus. Multiple invalidations in a frame coalesce.

| Control | Arguments after ID and label |
| --- | --- |
| `button` | Zero-argument callback |
| `toggle`, `checkbox` | Boolean binding |
| `slider` | Numeric binding, minimum, maximum, positive step |
| `radio-group`, `dropdown` | Zero-based index binding and list of strings |
| `scroll-list` | Index binding, strings and number of visible entries |
| `progress-bar` | Read-only procedure returning a fraction from 0 to 1 |

The dropdown expands inline. Reserve room for its choices. Arrow changes
remain pending until confirmation. Cancel keeps the previous value.

## Input and focus

Attach the Panda input adapter once per action map. If you already have
a map, include the control and pointer actions and contexts when creating
it. See [action maps](actions.md) for gamepad readers and rebinding.
`attach-controls!` returns a scene-owned channel. Use
`(set-control-group! channel dialog-group)` to change scope and restore
the previous group when done. Switch application shortcuts separately.
`detach-controls!` removes the channel's handlers early.

Hold an arrow or D-pad direction to repeat after 350 ms, then every
120 ms. Tab, accept and back fire once. To customize the timing, register
[action repeat](actions.md#hold-to-repeat) on the four direction actions
before connecting the controls. Changing groups or opening or closing an
interactive overlay stops the current repeat.

With a [scroll view](layout.md#scrolling-and-virtual-grids), the channel
routes wheel input and scrollbar drags to the viewport. Keyboard and
controller focus changes bring the focused control into view. For a
programmatic focus change, call `(ui-reveal! view (control-focus group))`
after `focus-control!`.

For a custom host, send commands through `control-command!` and logical
coordinates through `(control-pointer! group tree event x y)`. Events are
`move`, `down`, `up`, `cancel`, `wheel-up` and `wheel-down`. A slider
captures drags outside its track. Releasing a button over a different
target cancels activation. Register `(on-control-drop! group handler)`
to receive source and destination keys on such a drop. The application
decides what to move. Use `set-control-enabled!` to exclude a control
from input. `focus-control!` selects an enabled control by ID.

## Spatial navigation

The default `(navigation 'linear)` follows the order passed to
`make-controls`. For a grid or a responsive panel, let arrows follow
the rectangles in the current layout, as in `make embertrail`.

```scheme
(define gear
  (make-controls (list sword shield potion helmet) redraw!
    (navigation 'spatial) (wrap-focus 'horizontal)))
```

Give each control's outer flow its control ID as a key. Bamboo skips
disabled controls, progress bars and unrelated keys. It favors nearby
targets with little sideways travel. Arrows stop at an edge by default.
`wrap-focus` accepts `'horizontal`, `'vertical`, `'both` or `'none`.
Wrapping selects the opposite end of the closest row or column.
Tab still follows declaration order. Left and right adjust sliders,
radio groups and scroll lists. Open dropdowns receive arrows first.

`attach-controls!` supplies the layout automatically. With a custom host,
use `(control-command! gear 'right tree)` with the latest placement tree.
Spatial arrows wait for a tree. For a virtual grid, use
[`grid-next-index`](layout.md#scrolling-and-virtual-grids) to reach
unmounted items, as in the Compendium.

## Overlays and focus scopes

Run `make compendium`, select a card and press **Enter** twice. The
confirmation starts on **Cancel**. Press **Esc** to get back to the
same menu button, then **Esc** again to return to the grid.

![The Compendium item menu opens beside the selected Reed Bow](assets/compendium-actions.png)

Create one overlay root for an open source view. Panels render on a
separate screen layer, so a popover anchored to a card can extend past
the grid's scissor rectangle. The example uses the same `app`, `view`,
`group` and action map as the volume example above. Pass the root as
the second argument to the **one** `attach-controls!` call.

```scheme
(import (bamboo overlays))

(define panels (overlay-root app view))
(define (close-panel!) (pop-overlay! panels))

(define (show-confirmation!)
  (let ((cancel (button 'cancel "Cancel" close-panel!))
        (reset (button 'reset "Reset volume"
                 (lambda () (set! level 60) (close-panel!) (close-panel!)))))
    (push-overlay! panels
      (dialog 'confirm (dismiss-on 'escape 'outside)
        (focus-scope cancel reset)
        (lambda (g)
          (column (width 300) (padding 16) (gap 10) (background "#182b3e")
            (text "Reset volume to 60?" (color "#fff2d7"))
            (control-view g cancel night-theme)
            (control-view g reset night-theme)))))))

(define (show-menu!)
  (let ((defaults (button 'defaults "Restore defaults" show-confirmation!)))
    (push-overlay! panels
      (popover 'volume-menu (anchor 'volume)
        (placement 'right) (fallback '(left bottom top))
        (focus-scope defaults)
        (lambda (g)
          (column (width 216) (padding 8) (background "#182b3e")
            (control-view g defaults night-theme)))))))

(attach-controls! app panels group inputs (lambda () (request-stop! app)))
```

Call `show-menu!` from an action or a button. Pass each panel a unique
key, its options and either a flow object or a synchronous procedure
returning one. A procedure receives the panel's control group, or
`#f` for a tooltip. Reactive reads in the procedure refresh the layer.

| Panel | Placement | Input |
| --- | --- | --- |
| `(tooltip 'hint (anchor 'volume) (text "Master volume"))` | Beside the visible part of the anchor | Passes through to the source |
| `popover` | Beside a required source key | Takes focus. Escape and an outside press dismiss by default |
| `dialog` | Centered over a dimmed backdrop | Takes focus. Only Escape dismisses by default |

The preferred side defaults to `right`. Bamboo tries the fallback sides
in order, slides along the edge and clamps oversized panels inside a
10-unit canvas margin. It follows scrolling and animated anchors. A
fully clipped or retired anchor closes its panel and any scopes above
it. `push-overlay!` returns the panel key or `#f` for an unavailable
anchor after layout. For offscreen items, reveal the item and retry
after the source publishes its layout.

Opening a panel replaces a tooltip. Keep tooltips outside interactive
scopes. A new focus scope cancels held controls underneath and keeps
their focus for return. Tab and up/down cycle enabled controls in
`focus-scope` order by default. For spatial arrows, put the options
first, as in `(focus-scope (navigation 'spatial) cancel reset)`.
Only the active panel supplies target rectangles.
`dismiss-on` accepts `'escape`, `'outside`, both
or neither. Back closes a pending dropdown first. An outside press that
closes a panel also consumes the matching release.

For a custom action map, send commands to `(overlay-command! panels command)`
and pointer events to `(overlay-pointer! panels event x y)` in output pixels
before dispatching to the source. Both return true for consumed input.
Send unrelated shortcuts through the same gate. Use `on-overlay-open!`
to cancel application-specific drags. To stop custom repeat clocks when
entering or leaving a panel, register `(on-overlay-scope! panels handler)`.
The handler receives `'open` or `'close` for interactive panels. Both
subscriptions return a disconnect procedure.
See `command!` and `point!` in `demos/compendium.scm`.

`overlay-top` and `overlay-focus` return the top panel and focused control
keys, or `#f`. `overlay-source` and `overlay-view` expose the source and
portal views. For multiple screen layers, pass minimum canvas dimensions
and a display order above the other views, as in
`(overlay-root app view 980 730 54)`. The default order is 100.
Closing the scene or source releases the entire stack. Use
`close-overlay-root!` to release it earlier.

## Presentation

Use `night-theme`, `paper-theme` or pass eight colors to `control-theme`
in the order base, panel, well, hover, ink, muted, accent and on-accent.
The standard widgets read `control-motion?` when building the view.

A custom presenter can read `control-label`, `control-value` and
`control-state?`. Use the ID as the actionable box's key, or a list of
ID and option index for a choice. Later matching state styles win.

```scheme
(define (custom-button group c)
  (row (key (control-id c)) (padding 12 18) (radius 8)
    (transition-color .12)
    (state-style group c (background "#204440")
      (list 'hover (background "#35645c"))
      (list 'pressed (background "#123333"))
      (list 'disabled (opacity .45)))
    (text (control-label c))))
```

Styles also support `focused` and `open`. A surface can use
`(gradient top bottom)`, `(border thickness color)` and a solid offset
`(shadow x y color)`. These paint effects do not reserve space. Use
padding to keep content inside the border. Radius rounds the painted
background and leaves hit testing rectangular. On a radial layout,
radius controls the ring instead. Opacity multiplies down the subtree.
`(nine-slice texture .25 12)` takes the outer quarter of the source on
each edge and preserves 12 logical units for each destination edge.
The middle stretches as the box changes size.
