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
| `text-field` | String binding and optional field settings |
| `text-area` | String binding, positive number of visible lines and optional field settings |
| `progress-bar` | Read-only procedure returning a fraction from 0 to 1 |

The dropdown expands inline. Reserve room for its choices. Arrow changes
remain pending until confirmation. Cancel keeps the previous value.

## Editing text

Run `make compendium`, press **/** and type **bow**. Try **Shift+Left**
to select a character, then type over it. **Down** returns to the results.
The game keeps the selection when it still matches.

![A search for bow highlights the matching letters on each card](assets/compendium-search.png)

Use the same `make-controls`, `control-view` and `attach-controls!` setup as
the volume example. Give each field its own string binding.

```scheme
(define-reactive query "")
(define-reactive notes "")
(define search
  (text-field 'search "Search" (bind-value query)
    (placeholder "Search by name") (max-length 64)))
(define journal
  (text-area 'journal "Journal" (bind-value notes) 4
    (max-length 512) (validate-text (lambda (s) (not (string=? s "reserved"))))))
```

Click to place the caret, drag to select, or focus a field and press
Enter to edit. Arrows move by grapheme or line. Shift extends selection.
Home and End move within a line. Use Ctrl or Command with A, X, C, V, Z
or Shift+Z for select all, cut, copy, paste, undo or redo. History holds
up to 64 edits in the active session. Enter submits a field or inserts a
line break in an area. Ctrl+Enter or Command+Enter submits either.
Multiline fields follow explicit line breaks and scroll to the caret.

Every accepted edit writes through the binding. Escape first dismisses
composition, then cancels the edit and restores its starting value.
Moving focus keeps accepted changes. An external replacement starts a new
history. A limit counts Unicode grapheme clusters. A validator receives
the proposed **whole string** and can reject it by returning `#f`.
Make sure it allows intermediate values such as an empty field.
Single-line paste converts line breaks to spaces.

Desktop controls use `pbcopy` and `pbpaste` on macOS and try `wl-copy`
and `wl-paste` or `xclip` on Linux. A local clipboard is available when
the system tools are unavailable. To supply a host clipboard, call
`(set-control-clipboard! group read-string write-string!)`. The reader
takes no arguments. Only explicit clipboard commands access it.

### Platform keyboards

A game can supply a platform keyboard when a controller activates a
field. The host owns the keyboard UI. Bamboo owns the edit session.
Here `show-keyboard!` stands for the host's adapter.

```scheme
(set-control-keyboard! group
  (lambda (field initial finish!)
    (show-keyboard! (control-label field) initial
                    (control-limit field)
                    (eq? (control-kind field) 'text-area)
                    finish!)))
```

Install the provider on a group that should use it for **accept**, whether
triggered by a controller or another binding. A pointer click or
`(begin-text! group 'search)` starts inline editing directly.
The provider returns a zero-argument dismissal procedure for a pending
keyboard or `#f` for inline fallback. Call `(finish! "Pip")` to submit or
`(finish! #f)` to cancel, on the scene thread. Synchronous completion
also works. The same length and validation rules apply. Invalid results
leave the inline editor available. Set the provider to `#f` to remove it.

Losing window focus preserves a pending keyboard. Switching groups,
disabling the field or closing its scope retires the request before
calling the dismissal procedure. Duplicate or late results are ignored.
`control-keyboard-active?` reports a pending request. Bamboo ships the
provider interface. Each platform needs its own implementation.

### Custom editing hosts

Call `control-text!` with committed strings and `control-compose!` with
temporary composition text. Pass the empty string to clear the preview.
`control-editing` returns the active ID or `#f`. `control-preedit` returns
the preview. `control-cursor` and `control-selection` report a Scheme
string index and an ordered pair of indices as a two-element list.
The selection end is exclusive. Both return `#f` outside editing.

`(control-edit! group 'left #t)` extends the selection. Other commands
include `right`, `up`, `down`, `home`, `end`, `select-all`, `backspace`,
`delete`, `copy`, `cut`, `paste`, `undo`, `redo`, `enter`, `submit` and
`cancel`. Pass `(ui-text-metrics view)` as the optional last argument of
`control-pointer!` for proportional fonts. See [text events](actions.md#text-events)
for custom action maps and composition support.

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
