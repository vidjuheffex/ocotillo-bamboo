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
