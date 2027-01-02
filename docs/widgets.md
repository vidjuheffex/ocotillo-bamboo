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
    (column (@ (style (padding 24) (gap 8)))
      (text "Sound")
      (slider (@ (key 'volume) (label "Volume") (value (bind-value volume)) (minimum 0) (maximum 100)
                 (step 1)))
      (checkbox (@ (key 'mute) (label "Mute") (value (bind-value muted?))))
      (button (@ (key 'save) (label "Save") (on-click (lambda () (save! volume muted?)))))))
  (set-active-contexts! inputs '(ui pointer))
  (attach-action-input! app inputs)
  (mount-widgets! app inputs build (lambda () (request-stop! app))))
```

For a panel that needs a fixed minimum canvas, bind `widget-minimum-size`
to a list of logical dimensions such as `'(1152 720)` around the mount.
The renderer scales the canvas when the window is smaller.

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

## Interaction feedback

Mounted widgets update hover, press and focus locally. Bamboo retains the
workspace and reuses unaffected widget faces. A press dims the widget unless the
face supplies its own opacity. Lists and radio groups highlight the pressed
option locally. Keyboard activation and a
pointer click completed between draws both show a pressed button before
`on-click` runs. Releasing outside the captured button cancels the click.
If you simulate input, call `(step! app)` before inspecting the callback's
effects. A later frame displays changes made by the callback.

The selected option in a radio group, segmented control or tab strip paints
before Bamboo calls its binding writer. Repeated choices in the same group
before that draw commit only the last one. The tab bar builds the selected
body on the following update. Keep reads of the selection inside the group
when only the group needs to change. Reading the same reactive value in the
workspace builder still subscribes that builder to changes.

### Retaining widget content

Use `retain` inside a `mount-widgets!` builder when switching among a
bounded set of expensive views. Wrap a tab bar to use its existing choices.

```scheme
(define-reactive selected 'shots)

(retain
  (tab-bar (@ (key 'tools) (value (bind-value selected)))
    (tab (@ (key 'shots) (label "Shots") (render shot-browser)))
    (tab (@ (key 'tracks) (label "Tracks") (render track-browser)))))
```

With a separate selector, bind its current value to a local name.
Here `page` is a snapshot of `selected`. Switching pages only invalidates
the selector. Reading `selected` again inside the body would also invalidate
the body. Reading it in the enclosing builder would rebuild the workspace.

```scheme
(retain (@ (key page selected))
  (case page
    ((shots) (shot-browser))
    ((tracks) (track-browser))))
```

When the body needs no local name, use `(retain (@ (key expression)) body)`.
Each occurrence owns its own set of keys. Use stable values that compare
with `equal?`. A new key builds on first use. Returning to an unchanged
key reuses its flow, compatible layout, native draws and scroll position.
Only visible controls participate in input. The mount still reconciles
controls and checks layout on a switch. Keep edits in application bindings
if they must survive a focus change.

Changing a reactive builder dependency while hidden defers reconstruction
until the next visit. A full workspace rebuild, including resize or live
reload, starts a fresh set of retained bodies. Closing the mount releases
them. Avoid unbounded keys such as frame numbers because each visited
key can hold resources until the next rebuild. For whole screens see
[navigation](navigation.md).

### Progress

Use ordinary children for progress. Here `saving?` is reactive, `save!`
starts the operation and `spinner` returns a noninteractive layout node.

```scheme
(button (@ (key 'save) (label "Save") (enabled (not saving?)) (on-click save!))
  (if saving?
      (row (@ (style (gap 6) (align 'center))) (spinner) (text "Saving…"))
      (text "Save")))
```

A tab can likewise return a placeholder from its `render` procedure while
its data loads. No widget-specific scheduling flag is needed. Low-level
behavior groups created with `make-controls` have no presentation boundary
and continue to invoke callbacks synchronously.

## Moving to 0.11

Replace positional widget arguments with one `@` block. Keep the old ID as
`key` so focus and editing can follow the same item. For example, replace
`(button 'save "Save" save!)` with the following expression.

```scheme
(button (@ (key 'save) (label "Save") (on-click save!)))
```

Move visual declarations inside `(style ...)`. A container takes its child
widgets after the block. Replace the controls and control-input imports
with `(bamboo interaction)` for manual input groups. Those constructors
now end in `-behavior`. Replace control-style with `(bamboo theme)`. Rebuild
custom input maps from `widget-bindings` and `widget-contexts` to include
the new `previous` command for Shift-Tab.

## Properties and children

A widget takes one `@` block followed by its content. The names inside the
block are data. Only the values are evaluated. A `style` clause contains
ordinary Scheme declarations, so widget properties and styling can both
use the same word. Binding expressions such as `(bind-value volume)`
still refer to the application's own variables.

```scheme
(define primary
  (@ (variant 'primary)
     (style (radius 4))))

(button
  (@ primary
     (key 'save)
     (enabled ready?)
     (on-click save!)
     (style (background "#00398c") (color "#ffffff")))
  (text "Save"))
```

Use `(rename (bamboo widgets) (@ properties))` in an import if you prefer
to spell the block `properties`. The binding is an ordinary R7RS macro.

Named blocks compose left to right. Later values win and style clauses
accumulate in order. Use `(label "Save")` for the default label or pass
noninteractive layout children for richer content. A button keeps one
hit region and focus stop. Separate interactive siblings belong in a
toolbar or button group. Standalone labels use `(text "Hello")`.
Layouts use the same convention. In
`(row (@ (key 'tools) (style (gap 8) (radius 4))) ...)` the key identifies
the row and the style controls its spacing and appearance. See the
[layout migration guide](layout.md#migrating-from-015).

| Widget | Named properties alongside key and optional label |
| --- | --- |
| button | on-click |
| toggle, checkbox | value |
| slider | value, minimum, maximum, optional step and gesture |
| number-field | value and [numeric properties](#numeric-fields-and-inspectors) |
| radio-group, dropdown | value and choices |
| scroll-list | value, choices and rows |
| text-field, text-area | value, optional placeholder, max-length and validate-text. A text-area requires rows |
| progress-bar | value is a procedure returning a fraction |

All basic widgets support enabled, autofocus, size, variant and style.
A low-level [manual group](controls.md#bind-a-value) uses behavior
constructors with positional arguments.

For custom components, read a value with `(property-ref props 'background #f)`.
Use `property-entries` for the named entries and `property-styles` for
the visual declarations. For example, a boolean named background can
control whether a panel paints a separate decorative layer.

```scheme
(define (header props . content)
  (stack (@ (style (apply style (property-styles props))))
    (and (property-ref props 'background #f)
         (box (@ (style (gradient "#233347" "#335588")))))
    (row content)))

(header (@ (background #t) (style (background "#112244")))
  (text "Inventory"))
```

## Choose a density

Buttons fit their labels with space on both sides. The focus frame adds
another two logical pixels per side. Action buttons use the same insets
on their root. Icon buttons use a square footprint with a centered glyph.

Run `make density` to compare sizes and tune a live inspector. These
dimensions use the default spacing unit of 4 and base font size of 14.

| Size | Scale | Height | Inset per side | Font | Icon | Icon-label gap |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| compact | 0.8 | 28 | 10 | 13 | 14 | 6 |
| normal | 1 | 36 | 14 | 14 | 16 | 8 |
| comfortable (also large) | 1.2 | 44 | 18 | 16 | 20 | 10 |
| touch | 1.4 | 50 | 22 | 17 | 24 | 11 |

Import `(bamboo theme)` for the scale and `(bamboo widgets)` for the
components. Use a named preset such as `(theme-token 'density 'compact)`
or give the theme a numeric scale. All three settings take positive finite
numbers.

```scheme
(define studio
  (theme night-theme (spacing-unit 4) (base-font-size 14) (density-scale 0.85)))

(with-theme studio
  (column (@ (style (padding (spacing 4)) (gap (spacing 2))))
    (button (@ (key 'save) (label "Save") (on-click save!)))))
```

`(spacing 2)` rounds twice the unit times the density to the nearest
logical pixel, here 7. A positive gap stays at least one pixel. Zero
stays zero. Fractional multiples work too. Use `(spacing 1/2 studio)`
outside a theme scope. A literal `(gap 8)` always means 8 logical pixels.
The mount applies display scaling separately.

### Independent axes and named spacing

```scheme
(define edit-theme
  (theme night-theme
    (spacing-unit 4) (spacing-x 6) (spacing-y 3)
    (spacing-name 'panel 3) (spacing-name 'related 1)
    (density-scale 0.85) (type-scale 1)
    (line-height 20) (baseline-grid 4)
    (typography 'heading (font-weight 700) (font-size 22) (line-height 28))
    (typography 'label (font-weight 500))))

(with-theme edit-theme
  (column (@ (style (gap (vertical-spacing 'related))
          (padding (vertical-spacing 'panel) (horizontal-spacing 'panel))))
    (text "Camera" (@ (style (type-style 'heading))))
    (button (@ (key 'save) (label "Save") (on-click save!)))))
```

Names stand for multiples, so the same name can produce different
horizontal and vertical distances. The generic `spacing` uses the common
unit. Axis units override it independently. The example keeps the base
type size while tightening the layout. Without `type-scale`, text follows
half the density change. Use `(type-style 'heading edit-theme)` to look
up a role outside the scope. Widget labels use `label`. Text content,
values and placeholders use `body`. Other role names are application-defined.
Use ordinary part styles for individual exceptions.

For a nonlinear policy, pass `(spacing-function (lambda (n) (* 4 n)))`
to `theme`. It replaces unit multiplication on both axes and receives
the numeric multiple before density and rounding. Zero stays zero.
Use `(height-function (lambda (h) (* 8 (ceiling (/ h 8)))))` to round
computed control heights up to multiples of eight. The height function
runs before minimum size and baseline-grid alignment. Keep these procedures
pure. They can run for many widgets on every rebuild.

`widget-density` defaults to `#f` to inherit the theme. Bind it to a
preset or a positive number for a subtree. An explicit widget size
takes precedence, followed by individual style overrides. Components
capture their settings when built. Wrap already constructed children
in the density scope at construction time.

```scheme
(parameterize ((widget-density 'compact))
  (row (@ (style (gap (spacing 2)) (align 'center)))
    (button (@ (key 'back) (label "Back") (on-click back!)))
    (button (@ (key 'save) (size 'normal) (label "Save") (on-click save!)))))
```

Set `(style (part 'face (padding 0 8)))` on a button to adjust its inset
without moving the focus frame. For an action button use `(style (padding 0 8))`.
Check fixed-width groups against the longest label at the chosen size.
Text fields, numeric fields, toggles, checkboxes and dropdowns share
the single-line height. Type scales at half the rate of density changes.
Multiline fields add the scaled type size plus 8 pixels per extra row.
Single-line height rounds to an even pixel count before enforcing a
minimum of 26 and room for the text and indicator. Focus frames,
hairlines and caret strokes keep fixed logical thicknesses.
Numeric steppers keep narrow internal insets for the editable value.
Centered widget labels split extra line height above and below the font
and move with the widget. To align a label with nearby prose instead,
use `(style (part 'label (text-baseline 'document)))`.

## Customize a widget

Style a button directly with ordinary layout declarations.

```scheme
(button (@ (key 'save) (label "Save") (on-click save!) (style (background "#0000ff") (color "#ff0000"))))
```

See [Themes and custom widgets](themes.md) for states, variants,
part overrides and pointer capture. Use `widget-view` when you want
to draw the whole widget yourself. The renderer receives the group and the underlying
item. Return ordinary layout objects with the item's ID on the interactive
region. Painting and pointer input share that rectangle.

```scheme
(define (save-face group item)
  (box (@ (key (widget-id item)) (style (padding 12)
       (background (if (widget-state? group item 'focus-visible)
                       "#126650" "#243443"))))
       (text (widget-label item) (@ (style (color "#ffffff"))))))

(define (save-widget action)
  (widget-view (button (@ (key 'save) (label "Save") (on-click action))) save-face))
```

For a palette change, import `(bamboo theme)` and construct the
panel inside `(parameterize ((widget-theme paper-theme)) ...)`. Preserve
the part keys used by the default view when customizing a choice widget.

## Icons

Import `(bamboo icons)` alongside `(bamboo layout)`, `(bamboo widgets)`
and `(bamboo theme)`. The list `icon-names` contains 42 bundled Lucide
names. Run `make widgets` and open **Actions → Icons** to preview them.
Choose the sprout for a custom SVG. Change the accent or icon size and
use **Copy code** to copy the current example.

![The gallery showing a custom sprout and the Lucide collection](assets/gallery-icons.png)

```scheme
(icon (@ (name 'search) (size 20) (style (color "#489afa"))))
(icon (@ (source "assets/badge.png") (size 24)))

(button (@ (key 'save) (label "Save") (on-click save!))
  (row (@ (style (align 'center) (gap 8)))
    (icon (@ (name 'save)))
    (text "Save")))

(icon-button (@ (key 'dismiss) (icon 'close) (on-click dismiss!)))
(action-button (@ (key 'export) (icon 'download) (label "Export")
                  (on-click export!) (style (part 'icon (color "#489afa")))))
```

Use exactly one of `name` or `source`. The default size is 18 logical
pixels. Use a square SVG with a viewBox and `currentColor` for tintable
artwork. PNGs and fixed SVG colors multiply by the tint. Set white for
original colors. Use trusted local, self-contained artwork. The desktop
renderer uses resvg with system fonts disabled. Convert lettering to paths.
A UI mounter shares up to 256 cached textures by source and raster size.
Software rendering rounds the texture up to a power of two. Tint changes
reuse the texture. The browser sample does not load desktop icons.

Override roles across a theme, or introduce a new name for your own art.

```scheme
(define studio
  (theme night-theme
    (icon-set (expand 'square-plus) (collapse 'square-minus)
              (close "assets/close.svg") (badge "assets/badge.png"))))
(with-theme studio (icon (@ (name 'badge))))
```

Built-in roles include `expand`, `collapse`, `increment`, `decrement`,
`clear`, `close`, `open-menu`, `hide-menu`, `undo`, `redo`, `dock` and
`undock`. The dropdown exposes its `arrow` part. Style the `icon` part
of either button directly. The `button` part of an icon button also
accepts nested action button rules.

## Run the demos

Run `make widgets` for the [widget gallery](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/widgets.scm).
Browse 44 stories in seven categories. Type a name in Search, then choose a
result. Try the canvas and watch the value below it. The style inspector
sets the accent, radius, font, size, weight and letter spacing for themed
parts in the preview. Select Sans to try 400, 500, 600 and 700.
Reset restores sample values and style settings.
The Night switch changes the gallery between two simple palettes. Use
`make themes` for Studio, Terminal and Fantasy.

![Bamboo gallery with the Button source](assets/gallery-night.png)

**States** compares normal, hovered, focused, pressed and disabled buttons
with an invalid number field. These are reference examples. Use **Source**
to see the active widget expression. **Copy code** includes imports,
bindings and a `build` procedure for `mount-widgets!`. It copies the base
example separately from the gallery's live style settings. On macOS this
uses pbcopy. Linux needs wl-copy and wl-paste or xclip. The button displays
Unavailable if the desktop transfer fails.

![Day palette and interaction states](assets/gallery-day.png)

Tab and Shift-Tab follow document order. Use arrows for spatial focus or
to adjust a value. Enter activates and Escape cancels editing or exits.
Reduce motion settles animation on this mount. Use `make widget-sheets`
to compare several widgets together and try linked numeric editing.

![Day sheet with selected text](assets/widgets-day.png)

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

Run `make widget-sheets` and open Inspector. Drag X, Y or Z horizontally, or
click a value and type. Turn on Link to move all three axes together.

![Numeric fields and linked axes in the widget gallery](assets/widgets-inspector.png)

Import `(bamboo edits)` alongside the widget and Reactive libraries.
Create the document and its cells once, outside the builder.

```scheme
(define document (make-history (history-limit 50)))
(define ui-history (current-history))
(current-history document)
(define-reactive position '(5 10 15))
(current-history ui-history)
(define-reactive joined? #f)
(define-reactive expanded? #t)
(define-reactive page 'position)

(define (geometry)
  (section
    (@ (key 'transform) (label "Transform") (value (bind-value expanded?)))
    (property-row
      (@ (key 'offset) (label "Position"))
      (xyz-field
        (@ (key 'pos) (value (bind-value position)) (minimum -100) (maximum 100) (step 0.5)
           (precision 1) (scrub 4) (linked (bind-value joined?))
           (gesture (edit-history document "Move")))))))

(define (panel w h)
  (property-inspector
    (@ (key 'props))
    (toolbar
      (@ (key 'tools))
      (button (@ (key 'undo) (label "Undo") (on-click (lambda () (undo document)))))
      (button (@ (key 'redo) (label "Redo") (on-click (lambda () (redo document)))))
      (toggle (@ (key 'link) (label "Link") (value (bind-value joined?)))))
    (tab-bar
      (@ (key 'pages) (value (bind-value page)))
      (tab (@ (key 'position) (label "Position") (render geometry)))
      (tab (@ (key 'help) (label "Help") (render (lambda () (text "Drag the axis labels."))))))))
```

A toolbar gives each child equal width. Tabs bind a symbol and build only
the selected page. Use Left and Right while the tab bar has focus. For
a choice without pages, `(segmented (@ (key id) (value binding) (choices labels)))` binds a zero-based
index. A section takes a boolean binding. Collapsing it removes its children
from layout and focus navigation. Keep enough horizontal space for the
three editors or stack separate fields on smaller screens.

XYZ binds a list of three numbers. The example reserves `pos-x`, `pos-y`
and `pos-z`. Linked edits translate each component by the same delta,
stopping when the first reaches a bound. Each update replaces the list
once. A scrub with `edit-history` produces one undo step for the whole drag.

Use a scalar field for a single number.

```scheme
(number-field (@ (key 'radius) (label "Radius") (value (bind-value radius)) (minimum 0) (maximum 500)
                 (step 1) (integer-mode #t) (suffix "px") (scrub 5)
                 (gesture (edit-history document "Resize"))))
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
of available steps and the next action. The Night switch uses a separate UI cell,
so flipping it after Undo preserves Redo.

![Inspector with a live preview and labeled undo and redo steps](assets/inspector.png)

The inspector uses Ocotillo Reactive 0.9.0 or later. Run `make check-edits`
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
        (slider (@ (key 'level) (label "Level") (value (bind-value level)) (minimum 0) (maximum 100)
                   (step 1) (gesture (edit-history document "Adjust level"))))
        (button (@ (key 'undo) (label "Undo") (on-click (lambda () (undo document)))))
        (button (@ (key 'redo) (label "Redo") (on-click (lambda () (redo document)))))))))
```

Call `make-panel` once and pass the returned builder to `mount-widgets!`.
The history must own the cells the binding writes. The optional command
label defaults to the slider title. Preview writes are live. Pointer release
commits one changed step. Escape, capture loss, focus navigation, disabling,
removal and panel close cancel the edit. Undo during a drag cancels the drag
and consumes the command. A late release cannot reinstate the preview.
Keyboard and wheel adjustments outside a drag commit individually.

Reactive 0.9 makes undo opt-in. Use `define-reactive` for both document and
interface state. Cells capture the current history when created. Create
interface cells outside the document history because every assignment on
that history during a gesture joins the edit.

Outside an active edit, ordinary writes and `batch` preserve undo and redo.
Wrap discrete document changes in `undoable`, for example
`(undoable (set! position '(0 0 0)))`. Use `(undoable (batch ...))` to
defer watchers too. Keep selection and panel updates outside that block.
Use `call-with-edit` for named commands with rollback. Replace mutable
values instead of changing them in place.

## Atlas workbench prototype

Run `make workbench` from the checkout. Narrowing the sidebar stacks the
type filters vertically. Atlas is a desktop demo with 360
synthetic materials. Start around 1280 × 820. The inspector scrolls on
shorter displays. The sample data resets on exit.

![Atlas with material filters, sortable table and docked inspector](assets/workbench.png)

Choose **Day** or **Night** in the upper-right corner to switch palettes.
The [day view](assets/workbench-day.png) keeps the same inspector and
selection. See the [Atlas benchmark](benchmarks.md#atlas-scrolling)
for scrolling and panel update timings.

### Try these interactions

1. Click a row or card. Up and Down move one row, Left and Right move
   one item, and Tab leaves the list. Page Up and Page Down move a screen
   at a time. Home and End jump to the first and last items. Hold Shift while moving to extend
   or shrink a range. Ctrl-click to toggle individual
   items. Change Favorite, scrub Finish or edit the hex color. Changes apply
   to the entire selection. Use the arrows in the top bar for Undo and Redo.
2. Open Cards to see the same selection as thumbnails. Drag the tab to
   reorder it. Close it with **x** and restore it through **View**.
3. Click a column heading twice to reverse its order. Drag the divider
   after Material to resize it. Choose **Manual order** to drag rows.
4. Pick a library branch, toggle type filters and drag either end of the
   Finish interval. Search matches names. **Reset filters** clears the
   search, branch, type filters and range. Selections survive filtering.
5. Right-click a material for its edit menu. Try removing it and undoing.
   Press Ctrl+K outside a text editor to search commands. Menu letters
   use Ctrl or Meta where the host delivers that modifier.
6. Drag the library divider. Choose **float** and drag the inspector by
   its title. Escape cancels a drag. Use **left** or **right** to dock it again. **Save layout**
   writes pane and column sizes, dock and float position, tabs, theme and
   density into `dist/workbench.layout`. **File** offers a workspace reset.
   Save again to keep the reset. The offscreen check uses a separate file.

### Reusable parts

These experimental constructors live in `(bamboo widgets)`. See
[the workbench source](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/workbench.scm)
for composition and input routing.

- `command` takes an ID, title, shortcut letter and callback. Merge
  `command-bindings` into your action map and include those IDs in an
  active context. `connect-commands!` returns an unsubscribe procedure.
  `command-menu` and `command-palette` use the same command list.
- `action-button`, `icon-button`, `split-button` and `button-group`
  use text labels or icons. With an `icon` property, `icon-button` keeps
  `label` as its logical name. Use `action-button` to display both. Parameterize `widget-density` with
  `compact`, `normal` or `large` to [choose a density](#choose-a-density). Construct widgets
  under `(widget-enabled? #f)` to disable interaction. Wrap a field in
  `autofocus` to start typing on entry.
- `search-field` and `combo-box` bind strings. Add `(autofocus #t)` to
  the search field to start editing on entry. The editable combo shows
  matching suggestions. `multi-select` binds a list of choice strings.
  `tri-state` reads a boolean or `mixed` and writes booleans.
- `range-slider` binds an ordered pair of values as a two-element list.
  Tab between the handles to adjust them separately. `color-picker` binds
  three integer RGB channels. Both accept an optional `gesture` property containing an `edit-history` policy.
- `select-items` and `move-item` operate on stable IDs. `data-view`
  virtualizes a list or thumbnail grid. Its renderer receives an item,
  selection membership and hover state and returns ordinary layout nodes.
  Set viewport dimensions with `(style (height 156) (item-height 36))`.
  Add `(auto-tracks 120)` inside the style for tiles. These replace
  the old `height`, `row-height` and `tile` properties.
  `data-table` adds a fixed header. Size its scrolling body with
  `(style (part 'body (height 156) (item-height 36)))`.
  Both accept lists or vectors in
  `(items ...)`. For large collections, supply a stable vector and replace
  it when the ordering changes. This avoids copying every item on repaint.
  Keyboard navigation can still scan for the selected item. For either widget, put
  `(item-version version-of)` in `@` to reuse rows while scrolling.
  The procedure takes one item. The `data-item-version` parameter
  supplies a shared default. Use `(item-version #f)` to opt out locally.
  Return an immutable snapshot of every display dependency. The view
  adds item identity, selection and hover. Reuse the same renderer and
  style rules across rebuilds so unchanged rows can stay mounted. Keep clipping on the viewport
  so the buffered rows can move together. `tree-view` takes nested lists of
  the form `(id title child ...)` and a binding for expanded IDs.
- `splitter`, `tooltip-label`, `notice` and `dialog-panel` provide
  presentation. Parameterize `widget-pointer-filter` around the mount
  with a callback receiving event, tree and logical x and y. Return true
  to consume an event. Atlas owns drag capture, menu placement, modal
  state, sorting, persistence and tab management.

For an unanimated top-level panel, `(ui-preview-offset! view key dx dy)`
in `(bamboo ui)` moves the retained parent, hit regions and internal
clips together. Use logical offsets from the original layout. One panel
can preview movement per mount. Reset the offset to zero on cancellation
or before committing the final position to the model.

### Pickers and editable tables

Run `make widget-sheets` and open **Pickers**. Each picker writes a complete
integer list through its binding. Dates use the Gregorian calendar with
years 1 through 9999. Changing month or year clamps the day to the last
valid day. Times use local 24-hour values without a timezone.

```scheme
(define-reactive date '(2028 1 31))
(define-reactive start '(9 30))
(define (appointment)
  (column (@ (style (gap 12)))
    (date-picker (@ (key 'day) (value (bind-value date))))
    (time-picker (@ (key 'start) (value (bind-value start))))))
```

![Pickers and autocomplete](assets/widgets-pickers.png)

In Atlas, press F2 or right-click a row and choose **Edit name**.
`(editable-cell (@ (key id) (value binding)))` focuses a text editor on mount. Bind it to
a draft and apply the result to the original row ID on confirmation.
Atlas keeps the editor in a dialog so filtering cannot unmount the draft.
Drag the divider next to Material to preview a new column width.
Release to commit or press Escape to cancel.

The optional `selection` property of `tree-view` is a list of selected IDs.
Ctrl or Meta toggles a folder and Shift selects a range. Drag a selected
folder to reorder siblings. `(move-items ids selection target)` moves
the block in source order. Dropping on a selected ID leaves it in place.

### Dock panels

Use `(dock-tabs (@ (key 'tools) (value (bind-value active)) (panels '(Inspector Notes))))` with
a symbol binding. Render the active panel below the tabs. Drag the tabs
to reorder them in Atlas. Drag the **MATERIAL** grip near the left or
right edge to dock the group or release in the middle to float it.
`(dock-target x width)` returns `left`, `right` or `float` in logical units.
Escape cancels the gesture. The Notes tab edits the selected materials together.

**Save layout** stores pane and column widths, panel placement, floating
position, tab order and selections, tree order, expanded sections, density
and theme in `dist/workbench.layout`. Older nine-field layouts load with
defaults for the new fields. Sample material changes last for the session.

### Detach the inspector

Select **window** in the inspector to open a [native tool window](application.md#tool-windows).
You can also use **View → Toggle inspector window** or Ctrl+I outside a text
field to detach or recover it. Move the window with the system title bar,
including to another display. Select a
material in the main window and change its finish or pigment in the tool.
Undo from either window. The two views share one document. Use **left**,
**right** or **float** to bring it back. Closing the tool window returns
the inspector to the right side. Save layout remembers the window mode.
The operating system chooses where the native window opens.

![Detached Atlas inspector](assets/workbench-window.png)

Each separate `make workbench` launch has independent sample data. Launches
share the saved workspace file, so the most recent layout save wins.
Arbitrary dock trees, spreadsheet
cell navigation and viewport widgets remain outside the prototype.

## Standard application commands

Use `(standard-command 'undo undo!)` and `(standard-command 'redo redo!)`
with the existing `command-bindings` and `connect-commands!` procedures.
Include their IDs in an active context. Add both to the same context so
Shift plus the shortcut modifier and Z selects redo. Focused text editors
get first refusal. The application chooses the history and callbacks.
The other IDs are `new`, `open`, `save` and `save-as`. Use
`(command-shortcut-label cmd)` for the host label or pass `'mac` or
`'desktop` as a second argument for previews.

## Resize handles

Import `(bamboo resize)`. Given a layout rectangle (x y width height),
`(resize-handles rect)` returns eight (direction x y) entries. Draw them
in the overlay and call `(resize-hit rect x y tolerance)` on pointer down.
It returns a compass direction such as `'nw` or #f. Edges can be grabbed
between handles. Use `'move` explicitly to translate.

During drag, use `(resize-rect original handle dx dy min-w min-h centered?)`
with total travel since press in the same units as the rectangle. True keeps
the center fixed. False keeps the opposite edge fixed. Preview the returned
rectangle, discard it on cancel and commit it once on release.

## Cascading menus

Import `(bamboo menus)` alongside widgets, layout and application. Mount
one menu per workspace. Give its trigger a layout key such as
`(box (@ (key 'project) (style (width 80) (height 30))) (text "Project"))`.
The trigger can be part of a large static toolbar.

```scheme
(define commands
  (list (submenu "Recent" (list (menu-item "Last project" open-last!)))
        (menu-item "Save" save!)))
(define popup (mount-menu! app 208 28))
(define project-input (menu-trigger popup 'project commands))
(define workspace
  (parameterize ((widget-pointer-filter project-input)
                 (widget-command-filter (lambda (id) (menu-command! popup id))))
    (mount-widgets! app inputs build back!)))
```

The numbers specify panel width and row height in logical units. Use the
same minimum canvas dimensions as the workspace. Optional trailing
arguments are minimum width, minimum height and sort order (defaults
0, 0, 90). Long labels are shortened to fit. Keep the number of rows within the
available height. Menus do not scroll. Resizing dismisses an open menu.

Filters are captured when mounting. If you already route pointer input,
try `(project-input event tree x y)` first and forward unconsumed events.
For custom triggers, call `(open-menu! popup commands rect)` after the
first layout with a logical (x y width height) list and route
`(menu-pointer! popup event x y)` before your other handlers. Hover opens
children beside their parent, flipping left near the right edge. Press
and release on a leaf to invoke its zero-argument action. An outside
click dismisses the menu and consumes the release.

Up and Down select rows, Right opens a branch, Left returns one level,
Enter activates and Back dismisses. The command filter handles navigation
commands. Route any independent application shortcuts separately.
`menu-depth` returns zero when closed. Use `dismiss-menu!` to hide the
menu and `close-menu!` when removing the workspace. The application
also closes it on shutdown.

The menu owns its UI layers. Keep its selection out of the workspace
builder so hovering only invalidates the popup. Run
`uv run --locked --group native ocotillo tests/test_cascades.scm`
to check rendered placement, input and builder counts on a 216-bar
workspace. Timing includes three offscreen steps and excludes readback.

### Styling a menu

Import `(bamboo theme)`. A mount captures `widget-theme`. To change
only the selected text, use a single rule. Other parts keep their defaults.

```scheme
(define popup
  (parameterize ((widget-theme
                   (theme (widget-theme)
                     (widget-defaults 'menu
                       (part 'label (when-state 'selected (color "#ffd280")))))))
    (mount-menu! app 208 28 0 0 90)))
```

Replace a theme on a live popup with `(set-menu-theme! popup new-theme)`.
This recomputes geometry for open levels without invalidating the workspace.
Under `bamboo dev`, using a named theme here also tracks its binding across
successful library reloads. No application reload hook is needed. Passing
a computed expression instead applies its result once and replaces any
previous binding. Closing the menu releases the binding. See
[mounted components](repl.md#mounted-components).

A menu-item or submenu can take an optional association list. Keep it
immutable. Use strings for shortcut and secondary text. The application
owns key bindings, translations and the action.

```scheme
(define commands
  (list (menu-header "Documents")
        (submenu "Open recent"
          (list (menu-item "Very long project filename.json" open-last!)))
        (submenu "Sample clips" (list (menu-item "Train" train!)))
        (menu-separator)
        (menu-item "Save" save! '((id . save) (shortcut . "Cmd+S")))
        (menu-item "Save as" save-as!
          '((id . save-as) (shortcut . "Shift+Cmd+S") (disabled . #t)))
        (menu-item "Preview" preview!
          '((checked . #t) (leading . "X") (secondary . "Local")))))
```

`menu-item-label` returns the plain title. `menu-item-id` returns the
optional identifier or #f. A checked item without a leading string uses
a check mark. Choose a font with the required glyphs or supply a part
view. Headers, separators and disabled items cannot be activated.

| Part | Rules and defaults |
| --- | --- |
| panel | Background, border, shadow, radius, clip, padding, min-width. Gap on the child panel separates levels. The default fill is #22272e. |
| row | Height defaults to the mount argument. Horizontal padding defaults to 8 and gap to 6. Background, radius and border style the surface. Selected fill defaults to #35688a. |
| row-inset | Padding insets the surface and hit area inside each row. |
| indicator | Give it a width and background to show a selected accent. Use padding to inset it. |
| leading, secondary, shortcut, branch | Shared column widths are measured per panel. Set width to reserve a fixed column or min-width to reserve a minimum. Unused columns otherwise collapse. Branch content is < or > according to the opening direction. |
| label | Receives the remaining space. Defaults to size 14 and #f2f4f6. Long strings use measured ellipsis. |
| header, separator | Set height, padding and color for group titles or rules. Default separator height is 9 with 4 units of vertical padding. |
| focus | Border and padding control a separate keyboard ring, one unit thick by default. |

Use font-file, font-size, font-weight, text-baseline, letter-spacing, color
and justify on text parts. Shortcut text aligns at the end. Slots clip
custom content at the allocated bounds. Keep geometry rules on the part
or its `root` and `child` states. Use interaction states for appearance so
columns and targets remain steady while navigating. A row has `normal` or
`selected`. Selected rows have `hover`, `focus` or `expanded`. A parent
retains `expanded` while a child is active. Additional flags include
`pressed`, `checked` and `disabled`.

For example, an application can combine a studio palette with a custom
directional icon. Here `chevron` is a host function returning a layout flow.

```scheme
(define studio
  (theme night-theme
    (widget-defaults 'menu
      (part 'panel (background "#222428") (border 1 "#191b1e")
            (radius 4) (padding 3) (clip #t) (gap 3))
      (part 'row (padding 0 7) (gap 5) (radius 3)
            (when-state 'selected (background "#393b40")))
      (part 'label (font-size 13) (color "#eef0f2")
            (when-state 'selected (color "#ffbd54")))
      (part 'shortcut (font-size 12) (color "#a5a9ae"))
      (part 'branch (width 16) (font-size 16) (color "#a5a9ae"))
      (part 'focus (border 1 "#ffbd54") (padding 1))
      (part-view 'branch
        (lambda (states rect value face)
          (chevron (if (string=? value "<") 'left 'right) rect face))))))
(set-menu-theme! popup studio)
```

A part view receives state symbols, local logical bounds (x y width height),
content and resolved style. Return a flow in the slot. Text slots receive
the full string, row surfaces receive the command ID, and decoration
builders receive #f. The panel and row builders supply their surface
behind the independently drawn contents. Use pure builders. Bamboo
retains the neutral root between visits and reuses unchanged rows during
navigation. Reopening installs the current actions even when presentation
is unchanged. Use `set-menu-theme!` to refresh external appearance changes.
