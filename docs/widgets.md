# Widgets

Use `(bamboo widgets)` to put buttons, sliders and text fields directly
in a [layout](layout.md). One mount connects a focus group to the
application's action map and paints through `(bamboo ui)`.

## Mount a settings panel

This example takes an open application and a save procedure. Call
`install!` once. If the host already attaches device input, merge the
widget bindings and contexts into its map and reuse that attachment.

```scheme
(import (scheme base) (reactive) (bamboo application)
        (bamboo widgets) (bamboo layout) (bamboo ui)
        (bamboo actions) (bamboo action-input))

(define-reactive volume 60)
(define-reactive muted? #f)

(define (install! app save!)
  (define inputs (make-action-map widget-bindings widget-contexts))
  (define (build w h)
    (column (padding 24) (gap 8)
      (text "Sound")
      (slider 'volume "Volume" (bind-value volume) 0 100 1)
      (checkbox 'mute "Mute" (bind-value muted?))
      (button 'save "Save" (lambda () (save! volume muted?)))))
  (set-active-contexts! inputs '(ui pointer))
  (attach-action-input! app inputs)
  (mount-widgets! app inputs build (lambda () (request-stop! app))))
```

The result is a normal UI view. Use `(close-ui! view)` to remove it early.
Closing the scene also releases it. The application owns the device adapter
and action map. Give one active mount ownership of a map's widget actions
at a time. The back procedure runs when no text session or popup consumes
Back. A fifth argument can supply a zero-argument pointer reader returning
output pixels as `(x y)` or `#f` outside.

## Build and update

The builder receives logical width and height. Return a widget or a layout
tree containing widgets. Each widget needs a unique symbol ID in that mount.
Tab order follows the tree. Reordering widgets keeps focus, slider capture
and active text selection by ID and kind. A rebuild uses the latest
callbacks and bindings. Use a new ID for a different property or document.
Removing a pressed widget cancels its press. When focus disappears, the
first eligible widget receives focus.

Reactive reads during construction and presentation invalidate the view.
For external changes to plain mutable values, call `(invalidate-ui! view)`.
Build conditional children in the builder using its dimensions. Widgets
must be present when the builder returns. A delayed `responsive` branch or
virtual grid item cannot introduce new widgets during measurement.

The constructors `button`, `toggle`, `checkbox`, `slider`, `progress-bar`,
`radio-group`, `dropdown`, `scroll-list`, `text-field` and `text-area`
take the [existing arguments](controls.md#bind-a-value). The library also
exports `bind-value`, `value-binding`, `placeholder`, `max-length` and
`validate-text`. Widget constructors return layout slots. Use
`mount-widgets!` to resolve them before measurement. Code that manually
creates a focus group can keep importing `(bamboo controls)` instead.

## Customize a widget

The default presentation uses `night-theme`. Add
`(prefix (bamboo controls) c:)` to the imports above to inspect interaction
state in a custom view. The renderer receives the group and the underlying
item. Return ordinary layout objects with the item's ID on the interactive
region. Painting and pointer input share that rectangle.

```scheme
(define (save-face group item)
  (box (key (c:control-id item)) (padding 12)
       (background (if (c:control-state? group item 'focused)
                       "#126650" "#243443"))
       (text (c:control-label item) (color "#ffffff"))))

(define (save-widget action)
  (widget-view (button 'save "Save" action) save-face))
```

For a palette change, import `(bamboo control-style)` and construct the
panel inside `(parameterize ((widget-theme paper-theme)) ...)`. Preserve
the part keys used by the default view when customizing a choice widget.

## Run the demos

Run `make widgets` for the [widget gallery](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/widgets.scm).
The Night switch changes both pages between Night and Paper. Drag Level to update its
progress bar, choose an export format, scroll through the collection or
type in either field. Reset all restores the sample values and keeps the current theme. Tab moves
between widgets, Enter activates and Escape backs out.

![Night theme with the basic widgets](assets/widgets.png)

![Day theme with selected text](assets/widgets-day.png)

Run `make weather` for [Cirrus](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/weather.scm).
Every city, unit and chart column is a button with a custom presentation.
Select an hour to inspect the temperature, humidity and wind. Resize the
window to see the hours wrap into two rows. All forecasts are simulated.
Use the Night or Day button to switch palettes without changing the
forecast. The demo prepares both coastlines at startup and works offline.

![Cirrus showing an illustrated coastal forecast and interactive hourly chart](assets/weather.png)

![Cirrus night theme with a crescent moon](assets/weather-night.png)

Run `make check-widgets check-weather` for offscreen interaction checks
and screenshots in `dist/`.

## Numeric fields and inspectors

Run `make widgets` and open Inspector. Drag X, Y or Z horizontally, or
click a value and type. Turn on Link to move all three axes together.

![Numeric fields and linked axes in the widget gallery](assets/widgets-inspector.png)

Import `(bamboo edits)` alongside the widget and Reactive libraries.
Create the document and its cells once, outside the builder.

```scheme
(define document (make-history (history-limit 50)))
(current-history document)
(define-reactive position '(5 10 15))
(define-transient joined? #f)
(define-transient expanded? #t)
(define-transient page 'position)

(define (geometry)
  (section 'transform "Transform" (bind-value expanded?)
    (property-row 'offset "Position"
      (xyz-field 'pos (bind-value position)
        (minimum -100) (maximum 100) (step 0.5) (precision 1)
        (scrub 4) (linked (bind-value joined?))
        (edit-history document "Move")))))

(define (panel w h)
  (property-inspector 'props
    (toolbar 'tools
      (button 'undo "Undo" (lambda () (undo document)))
      (button 'redo "Redo" (lambda () (redo document)))
      (toggle 'link "Link" (bind-value joined?)))
    (tab-bar 'pages (bind-value page)
      (tab 'position "Position" geometry)
      (tab 'help "Help" (lambda () (text "Drag the axis labels."))))))
```

A toolbar gives each child equal width. Tabs bind a symbol and build only
the selected page. Use Left and Right while the tab bar has focus. For
a choice without pages, `(segmented id binding labels)` binds a zero-based
index. A section takes a boolean binding. Collapsing it removes its children
from layout and focus navigation. Keep enough horizontal space for the
three editors or stack separate fields on smaller screens.

XYZ binds a list of three numbers. The example reserves `pos-x`, `pos-y`
and `pos-z`. Linked edits translate each component by the same delta,
stopping when the first reaches a bound. Each update replaces the list
once. A scrub with `edit-history` produces one undo step for the whole drag.

Use a scalar field for a single number.

```scheme
(number-field 'radius "Radius" (bind-value radius)
  (minimum 0) (maximum 500) (step 1) (integer-mode #t)
  (suffix "px") (scrub 5) (edit-history document "Resize"))
```

- Typing edits a local draft. Enter commits, Escape discards and blur
  commits valid input or discards invalid input. Invalid text stays focused
  on Enter. Text undo affects only the draft.
- Up and Down while editing, or the minus and plus buttons, combine a
  valid draft and one step into a single edit. The default step is one.
  `scrub` gives the number of logical pixels per step on a label.
- `precision` sets display decimals from 0 to 15. `rounding` takes a
  procedure applied before clamping. Integer mode rejects fractions.
  `(select-all-on-focus #f)` starts with the caret at the end.
- `parse-number` takes a string reader returning a finite number or
  `#f`. `format-number` takes a number writer returning editable text.
  `on-delta` takes a procedure that receives a signed step amount and
  owns the relative model update, including bounds. Typed values still
  go through the binding writer.

## Cancellable slider edits

Run `make inspector` to move and resize a shape. Drag a slider, press
Escape before releasing, then try Reset shape followed by Undo. Reset
restores position, size, roundness and fill in a single step. The buttons show the number
of available steps and the next action. The Night switch is transient,
so flipping it after Undo preserves Redo.

![Inspector with a live preview and labeled undo and redo steps](assets/inspector.png)

The inspector uses Ocotillo Reactive 0.8.0 or later. Run `make check-edits`
to exercise the slider gestures and capture the inspector offscreen.

Add `(bamboo edits)` and `(reactive)` to the widget imports. Keep the
history with the document, outside the panel builder and reload batch.

```scheme
(define document (make-history (history-limit 50)))
(define (make-panel)
  (parameterize ((current-history document))
    (define-reactive level 50)
    (lambda (w h)
      (column
        (slider 'level "Level" (bind-value level) 0 100 1
                (edit-history document "Adjust level"))
        (button 'undo "Undo" (lambda () (undo document)))
        (button 'redo "Redo" (lambda () (redo document)))))))
```

Call `make-panel` once and pass the returned builder to `mount-widgets!`.
The history must own the cells the binding writes. The optional command
label defaults to the slider title. Preview writes are live. Pointer release
commits one changed step. Escape, capture loss, focus navigation, disabling,
removal and panel close cancel the edit. Undo during a drag cancels the drag
and consumes the command. A late release cannot reinstate the preview.
Keyboard and wheel adjustments outside a drag commit individually.

All assignments on that history during a gesture join the edit. Use
`define-transient` for interface state. Use `call-with-edit` for grouped
commands such as resetting multiple properties. The history restores cell
values, so replace mutable values instead of changing them in place.
