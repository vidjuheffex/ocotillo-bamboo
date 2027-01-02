# Layout and presentation

Run **`make ridgepack`** from a checkout. Pack three items to meet the
warmth, water and food targets for each crossing. Switch views with **V**
while the pack is partly full. The locker, wheel and pack all present
the same Scheme data. Press **F1** to see the rectangles Bamboo computed.
Orange outlines mark keyed objects and turquoise outlines mark the rest.
Move the pointer between tiles and watch the counters. Changing focus
updates colors with zero measurements and zero arrangements. Press **V**
to see the six icons travel to their new positions.

![Ridgepack showing a field kit and three resource meters](assets/ridgepack.png)

| Control | Action |
| --- | --- |
| Click an item or press 1 through 6 | Add or remove gear |
| Click a packed item | Remove it |
| Tab or arrows, then Space | Move focus and activate |
| V | Cycle between grid, list and wheel |
| R | Empty the pack |
| Enter | Try the next crossing or restart after the final one |
| F1 | Toggle layout outlines and update counters |
| Esc | Close the demo |

Run `make check-ridgepack` for a headless playthrough with keyboard events,
hit tests, a restart and five PNGs in `dist/`. The capture
`ridge-transition.png` shows the halfway point between grid and list.
The desktop equivalent is
`uv run --locked --group native ocotillo demos/ridgepack.scm --smoke`
after creating `dist/`. The playable example and its original pixel art
are in `demos/ridgepack.scm` and `demos/ridge-art.scm`.

## Embertrail

Run **`make embertrail`** to help Pip cross Frostline Pass. Choose a
weapon, mantle and charm that meet all three targets. The white marks
on the meters show the required values. Hover over an item to compare
it with your current gear. The signed values preview the change.

![Pip's character sheet with three equipped items and an inventory of six relics](assets/embertrail.png)

Click to equip or remove gear, or drag a card to the highlighted slot.
Use Tab for document order, hold arrows for [spatial navigation](controls.md#spatial-navigation) and use Enter or
Space to activate. Select **Cross the pass** when ready. Try **Day theme**
and resize the window to see the cards change at their local breakpoint.
F1 toggles layout outlines and Esc closes the window.

Start at `screen` in `demos/embertrail.scm`. The inventory stylesheet
creates the cards. `ember-gear.scm` supplies the SXML catalog and stat
calculations. `ember-art.scm` draws the portrait and relics at startup.
Run `make check-embertrail` for a scripted playthrough and two captures.

## Text rendering

Run **`make typography`** on desktop OpenGL 3.2 or later. Watch the small
numbers and the curves in “Embertrail” as you press **Space** to swap the
first two rows. **F** shifts the requested origins by half a pixel, **T**
switches contrast and **Esc** closes the window. The bottom rows show
single-channel and multichannel signed distance fields for comparison.
Both are experiments in `demos/typography.scm`.

![Lexend Deca at six sizes with classic, filtered, SDF and MSDF rendering](assets/typography.png)

Existing calls to `mount-ui!` use `auto`. On compatible desktop OpenGL
contexts Bamboo keeps an 80-pixel-per-unit glyph atlas for each view.
The shader averages 16 samples across each output pixel to smooth edges.
The browser, software rendering and contexts without a working shader use
Panda's bitmap font. Both paths align each run's origin and baseline to
framebuffer pixels. Fractional layout coordinates and hit targets stay
intact. The available resolution still depends on the window's framebuffer.

Set `ui-text-mode` around a mount to choose a different method for one view.

```scheme
(define view
  (parameterize ((ui-text-mode 'bitmap))
    (mount-ui! app screen 1080 716)))
(ui-text-method view)  ; => bitmap
```

| Mode at mount | Result from `ui-text-method` |
| --- | --- |
| `'auto` | `'coverage` when the shader is available, otherwise `'bitmap` |
| `'bitmap` | `'bitmap` for pixel-aligned stock glyphs |
| `'classic` | `'classic` for the original stock glyphs with fractional positions |

## Present a document

Ridgepack uses Ocotillo's WAK SXML tools. The game builds a locker document
when the pack changes. Each item has attributes under `@` and a name as
its text. The locker grid highlights packed items, and a second presentation
draws just those items in the player's pack. Both use the same XPath.

```scheme
(import (scheme base) (sxml sxpath) (sxml sxml-tools)
        (bamboo layout) (bamboo stylesheet))

(define kit
  (prepare-document
    '(locker (item (@ (id "mug") (packed "yes")) "Mug")
             (item (@ (id "rope")) "Rope"))))

;; Compile selectors once. WAK accepts Scheme paths and XPath strings.
(define items (sxpath '(item)))
(define packed (sxpath "item[@packed='yes']"))

(define (card n ink)
  (text (sxml:text n) (@ (key (sxml:attr n 'id)) (style (color ink)))))

(define slots
  (stylesheet
    (template 'item (n)
      (text (sxml:text n) (@ (key (list 'slot (sxml:attr n 'id))) (style (width 'fill)))))))

(define guide
  (stylesheet
    (template 'locker (n)
      (column (@ (style (gap 8)))
        (grid (@ (style (auto-tracks 120) (height 'fill)))
          (apply-templates (items n)))
        (row (@ (style (height 32)))
          (apply-templates (packed n) slots))))
    ;; STX takes the first matching rule. Put the specific rule first.
    (template packed (n) (card n "#89e3bd"))
    (template 'item (n) (card n "#ffffff"))))

(define tree (layout (present kit guide) 300 100))
(hit-test tree 12 12)  ;; "mug"
(hit-test tree 12 80)  ;; (slot "mug")
```

`present` accepts a single SXML element or a `*TOP*` document containing
one element. It starts with that element and expects one layout root.
`prepare-document` adds the document root and parent links that WAK needs
for path matching. Call it once for reusable data. `present` also does
this automatically for fresh data. Treat a prepared tree as immutable.
Documents parsed with `(ssax:multi-parser 'parent)` already have links.

`template` takes a quoted tag or a compiled selector. Within a template,
`apply-templates` processes a node or node set with the current stylesheet.
Pass another stylesheet as the second argument to switch presentations
for that selection. Choose a different sheet at the root with
`(present kit other-sheet)`. Ridgepack uses this for Grid, List and Wheel.

Ordinary `stylesheet` rules let STX descend through unmatched elements.
Text nodes become Bamboo text objects. Use `strict-stylesheet` to report a
missing rule instead. Use `(sxml:content n)` for child elements and text,
`(sxml:text n)` for direct text, and `sxml:attr` or `sxml:num-attr` for
attributes.

The resulting stylesheets work directly with `(sxml stx-engine)`.
The full form `(template 'item (node rules root env) ...)` exposes the
four STX arguments. The environment comes from `(present kit guide env)`
and defaults to `#f`. Nested selections preserve it and the document root.

## Layout contract

`(bamboo layout)` operates on plain Scheme values. Place one optional
`@` block after the required arguments. Put identity and behavior in
`@` and all geometry, typography and paint inside its `style` clause.
The remaining arguments are content. Children can be nested lists or
conditional expressions returning `#f`. Omit the block for plain content.

```scheme
(define-style panel (padding 12) (gap 8) (background "#152638"))
(column (@ (key 'details) (style panel (width 240)))
  (text "Details" (@ (style (font-weight 'bold))))
  (row (text "Ready")))
```

### Migrating from 0.15

Move direct declarations and top-level sizing or spacing properties into
`style`. Use normal Scheme calls there, including `(padding 4 8)`,
`(tracks 120 'fill)` and `(offset 0 12)`. Pass a shared style as in
`(style panel)`. Combine a computed list with `(apply style declarations)`.
The builder rejects style objects in content, including inside child lists.

Keep `key`, `scroll-direction`, `scroll-position`, `scrollbar`, `overscan`
and `item-version` directly in `@`. These names no longer export standalone
declaration procedures. A wrapper that previously supplied two arguments
to `item-version` now uses `(item-version version)` and `(renderer-id render)`.
See [data widgets](widgets.md) for the corresponding table and grid changes.

Later properties override earlier ones. Text color, font size and emphasis
inherit from the nearest ancestor that sets them. An explicit value on
the child wins. Backgrounds, dimensions and padding stay local. Reusing
a flow under two themes leaves the original flow unchanged.

`(layout root width height [measure-text])` allocates the root the entire
viewport. Children use top-left coordinates with positive Y down. Each
`placement-rect` is an absolute list of x, y, width and height. Use
`placement-object`, `placement-children`, `walk-layout` or
`find-placement` to inspect a result.

- Sizes include padding. Use one length, vertical and horizontal lengths,
  or top, right, bottom and left. Lengths are nonnegative logical units.
- A number requests a fixed extent. `'fit` asks for measured content.
  `(percent 50)` resolves against half the parent's inner dimension.
  `'fill` is shorthand for `(fill 1)`.
- Rows and columns reserve gaps and fixed, percentage and fitted sizes
  first. Remaining space is divided by positive fill weights. When a
  minimum or maximum binds, remaining shares are recomputed. If fixed
  requirements exceed the budget they overflow. Use `(clip #t)` to crop
  descendants or `(scroll-offset x y)` to crop and shift them.
- Main-axis size defaults to fit. `justify` accepts `start`, `center`,
  `end`, `between`, `around` or `evenly`. Cross-axis alignment defaults to
  stretch. Use `align` on a parent or `align-self` on a child for
  `start`, `center`, `end` or `stretch`.
- `stack` and `canvas` layer children in order. Use `offset` for local
  displacement. `radial` places children clockwise from the top. Use
  `radius` and `start-angle` in degrees measured clockwise from the right.
- `grid` defaults to equal-height rows in source order. Set horizontal tracks
  with `(tracks 120 'fill (fill 2))` or `(auto-tracks 120)` for as many
  equal columns as fit. Each child occupies its whole cell. Wrap a child
  in a stack to constrain it inside its cell. `(row-tracks 40 'fit 'fill)`
  gives the first row 40 units and fits the second to its content. Any
  unspecified rows share the remaining space with the fill tracks.
- In either axis, `(minmax 80 160)` takes one share clamped to 80–160.
  `(minmax 80 (fill 2))` takes two shares with an 80-unit minimum.
- `(aspect-ratio 3/2)` sets width divided by height. In a row, column
  or stack, leave one dimension fitted to derive it from the other.
  Explicit dimensions take precedence.
- `wrap` breaks a row between objects. `flow` also splits styled text at
  ASCII spaces. For ordinary paragraphs, a single `text` lets Panda wrap
  a run with its own font metrics. Headless measurement estimates 0.6 em
  per character and 1.2 em per line. Supply a procedure of string, font
  size and available width returning a list of two dimensions to replace it.

For example, the first panel below takes 240 units, the second reaches
its maximum of 500 and the last gets 300 after two gaps.

```scheme
(layout
  (row (@ (style (gap 16)))
    (box (@ (style (width 240))))
    (box (@ (style (width (fill 3)) (max-width 500))))
    (space))
  1072 100)
```

For custom layouts, supply a procedure of children, available width,
available height and a measurement function. Call `(measure child width)`
to get its preferred width and height. Return one local rectangle per
child in source order. The parent handles padding and scrolling.

```scheme
(custom-layout
  (lambda (kids w h measure)
    (map (lambda (child)
           (let ((size (measure child w)))
             (list (- w (car size)) 0 (car size) (cadr size))))
         kids))
  (text "Top right"))
```

## Scrolling and virtual grids

Run **`make compendium`** and watch the mounted card count as you drag
the thumb. Press **End** to jump to entry 10,000, then **S** to sort by
power while keeping that item selected. **Tab** cycles categories.
Hold an arrow, D-pad direction or left stick to accelerate through rows
or cards. The [footer prompts](actions.md#adaptive-prompts) change as
you switch devices.
Use **Page Up** and **Page Down** to move a
page, and **Esc** to close. On a gamepad the south button changes category,
the north button sorts and the east button steps back or closes the demo.

Click [Search](controls.md#editing-text), press **/** or **F3**, or use
gamepad **Start** to open the [on-screen keyboard](controls.md#on-screen-keyboard).
Press **Start** again to accept or **B** to cancel. Try **Reed Bow** or
**#00002**. **Down** or **Enter** returns to the matches. **Esc** during
editing restores the previous query. In the grid it clears an active
filter before exiting. Recalling a pin clears a query that hides it.

Hover over a card or press **I** for a tooltip. Right-click or press
**Enter** for [item actions](controls.md#overlays-and-focus-scopes).
Choose **Pin to journal**, move down from **Cancel** to **Pin find**
and confirm. Press **P** or click the bookmark to recall the item
from any category. The pin lasts until you close the demo.
On Xbox, **X** opens actions, **Y** sorts, **RB** toggles a quick info
card and **LB** recalls the pin. **Menu** starts search.
Inside a panel, the D-pad or stick moves focus,
south or west activates and east steps back.

Press **V** or choose **Inspect** from item actions (**X**, **Down**, **A**
on Xbox). Watch the selected artwork [move into the panel](#shared-elements).
Close it with **Esc** or **B** while it's still moving. Open it again,
move up to **Reduce motion** and toggle it to compare.

![The compendium shows four columns of gear and field notes for the Ash Blade](assets/compendium.png)

For a short list with varying heights, put a single child inside a keyed
viewport. A scroll view fills its assigned rectangle by default and
measures the child at the available width.

```scheme
(scroll-view (@ (key 'journal) (scrollbar 'auto) (style (height 150) (padding 8)))
  (column (@ (style (gap 12)))
    (text "Day one")
    (paragraph "We found the old ford beneath the glacier.")
    (box (@ (key 'map) (style (height 120) (background "#344558"))))))
```

Place one `@` block first, after any required positional arguments.
For example, `scroll-view` takes it before its child and `virtual-grid`
takes it after the renderer. Both viewports
default to filling the available space and always clip their contents.

Use `(scroll-direction 'horizontal)` for a wide child. The default
`(scrollbar 'auto)` reserves 14 logical units so the content width stays
stable when the thumb disappears. Use `(scrollbar 'hidden)` to reclaim
that space. `(scroll-position 80)` sets the initial offset. A mounted UI
remembers it by viewport key, clamps it to the content and drops the
state when the viewport leaves the layout. Give each viewport a distinct
key. Use `(ui-scroll! view 'journal 0)` to return to the start.

For large collections, supply a vector and two procedures that take one
item each. The first returns a stable key, the second builds its card.
The grid assigns that key to the card root. Give each item a unique key
independent of its position in the vector.
Alternatively, pass a nonnegative integer count to `virtual-grid`. The
procedures receive zero-based indices for the visible window and overscan.
Use this form when the data already has an indexed accessor.

```scheme
(define gear '#("Ash Blade" "Reed Bow" "Sun Cowl" "Mist Jade"))
(define (gear-grid)
  (virtual-grid gear values
    (lambda (name) (column (@ (style (padding 12))) (text name)))
    (@ (key 'gear) (overscan 1) (style (auto-tracks 172) (item-height 130) (gap 10)))))
```

Virtual grids scroll vertically. Each row has the same positive
`item-height`. With no `auto-tracks` the grid is a single-column list.
The default buffer is one extra row on each side. Bamboo moves the
buffered content together while it covers the viewport. It arranges new
rows as needed. Only mounted items participate in `find-placement`,
`ui-node` and hit testing. Store selection and edits in the application.

```scheme
(define (move-selection! view current-index direction)
  (let* ((grid (find-placement (ui-layout view) 'gear))
         (next (grid-next-index grid current-index direction)))
    (when next (ui-reveal! view 'gear next))
    next))
```

`grid-next-index` accepts `left`, `right`, `up`, `down`, `home`, `end`,
`page-up` and `page-down`. It returns a zero-based index or `#f` for an
empty vector. The indexed form of `ui-reveal!` keeps that index visible
through resizes until the user scrolls. After sorting, pass the selected
item's new index. When you replace a plain Scheme vector in the builder,
call `(invalidate-ui! view)` too. Scrolling and revealing can reuse the
existing flow. The two-argument form, `(ui-reveal! view 'map)`, reveals
an existing keyed placement inside its enclosing scroll views.

### Retaining cards between updates

When a card is expensive to build, add `item-version`. Bamboo checks the
version of each mounted item whenever it lays out the grid. For example,
the compendium derives everything except the highlight from the item ID.
Its version can be a boolean.

```scheme
(define-reactive selected 0)
(define (selected-item? id) (= id selected))
(define (card id)
  (column (@ (style (padding 8) (background (if (selected-item? id) "#403538" "#1b2a3b"))))
    (text (number->string id))))
(define (catalog rows)
  (virtual-grid rows values card (@ (key 'catalog) (item-version selected-item?) (style (auto-tracks 172) (item-height 130)))))
```

Read **every changing input** that affects the card in the version
procedure. Return an immutable value comparable with `equal?`, such as
`(list (item-revision item) theme (selected-item? (item-id item)))`.
Use the same renderer procedure between builds. A change to the key,
version, renderer, inherited typography or card size rebuilds that card.
Without a version, the renderer runs for every mounted card on each
grid layout. Both modes can slide within the buffer without a layout.
For versioned fixed-height grids with positive overscan and complete
rows, Bamboo can keep a fixed pool of cards. It translates the common parent and
arranges and paints just the rows entering the window. Moving back
reuses the same pool. A large jump binds at most one window. Use
unique item keys and keep the card contents inside their row. The
viewport supplies the clip. Nested clips or keys, an insufficient
buffer and changes to geometry can require a regular layout pass.
Other versioned grids with positive overscan start replenishing when
less than half a row remains ahead of the viewport.

Only the current window has mounted cards. When a card leaves, its
keyed parent retires immediately. Another card can reuse its anonymous
surfaces and text nodes, even when the icon changes. A return to the
same item creates a fresh keyed parent. Keep application state on the
item.

For versioned grids, Bamboo also keeps the simple card layouts from
the preceding layout pass. Jumping back can reuse those rectangles
after checking the current key, version, renderer, typography and size.
The saved layouts can reference the card's textures. They have no
scene nodes, hit targets or reactive subscriptions of their own.
Scrolling within the buffer leaves this history alone. Once a card
has left both windows, the grid releases its saved layout and version.
If you keep a snapshot from `ui-layout`, that snapshot still owns
its placements and history.
Cards with nested keys, clips, custom or responsive layouts, color
transitions, entry or exit effects, or shared elements use ordinary
rendering. Compendium gives only the selected card's artwork a nested
key so the rest of the grid can still recycle its draws.

### Building new cards

For a grid of labels and icons, declare the shared styles outside the
renderer. Pass the style to `text`, or put it before the changing
`texture` in a `box`. This lets Bamboo reuse sizing and alignment work
even when the next row contains items it has never seen.

```scheme
(define-style portrait (width 48) (height 48) (offset 0 -12))
(define-style caption (font-size 16) (color "#fff2d4") (offset 0 28))

(define (relic-card item)
  (stack (@ (style (align 'center) (background "#1b2a3b") (radius 8)))
    (box (@ (style portrait (texture (relic-icon item)))))
    (text (relic-name item) (@ (style caption)))))
```

This optimization applies to versioned stacks of plain text and
textured boxes. Children can set width, height, offset, alignment,
font size and color. A different structure or more involved styling
uses the ordinary layout procedures. The shared sizing work lasts one
grid layout. Consecutive labels in the same child position can share a
measurement when the text, style and available width match, even if an
adjacent icon changes size. Keep custom text measurers consistent within
a layout pass.

When a new card takes an equally sized cell with the same clip and
draw order, Bamboo can reuse the decoration and update just the labels
and icons. The new keyed parent moves them together if the viewport
offset changed. On a partial reorder, Bamboo matches available draws
by paint order so one moved card needn't disturb the rest of the row.
Share the stack style as well as the child styles to enable this.
If a left-aligned label has a
known height, giving it `(width 'fill)` lets layout skip measuring it.
See the serial numbers in `demos/compendium.scm`.

### Routing scroll input

`attach-controls!` handles scrolling for [control groups](controls.md).
For custom input, pass `down`, `move`, `up`, `cancel`, `wheel-up` or
`wheel-down` to `(ui-scroll-pointer! view event x y)` before handling a
click yourself. It returns true when consumed. Panda wheel pulses move
64 logical units each. Hosts with continuous input can use
`(ui-scroll-by! view x y delta)` for signed fractional distances. Both
calls take pointer coordinates in output pixels. The innermost viewport
takes what it can and passes any remaining distance to its ancestors.

In `demos/compendium.scm`, `diagnostics` reads the grid's `scroll-start`
and exclusive `scroll-end` indices. It sums the `nodes` counts from
`ui-stats` across the book, toolbar, field notes and grid. The book
arranges the static captions, meter tracks and tab positions.
`remember-slots!` records their rectangles after each successful paint,
including after a resize. The later mounts use `in-slots` to place the
changing values in those rectangles. A sort can update the entry number
while leaving the selected item's description and meters alone.

The demo prepares both sort orders for each tab at startup. This trades
some memory for quick switching in a collection that never changes. Run
`make check-compendium` for the scripted tour or
[`make benchmark-compendium`](benchmarks.md#compendium) to time it.

## Responsive content and rich text

`responsive` binds the width assigned to the container. Its clauses work
like Scheme's `cond` and yield one child. Include an `else` for the widest
case. Keep each branch pure because measuring and placing may request
different widths. `preferred-size` returns the preferred width and height
at a given available width and accepts the same optional text measurer as
`layout`.

```scheme
(define-style prose (font-size 18) (color "#fff1d9"))
(define caption
  (responsive (w)
    ((< w 200) (text "Frostline"))
    (else
      (paragraph (@ (style prose (gap 4)))
        "Reach " (strong "Frostline Pass") " with "
        (span (@ (style (color "#89e3bd"))) "9 agility") "."))))
(preferred-size caption 320)
```

A `paragraph` accepts strings, nested `span` and `strong` runs, and
`(inline-image texture size)` for a square icon. Runs align to a common
baseline. Adjacent spaces and tabs collapse to a single 0.3 em space.
Newlines force breaks. A change of style inside a word keeps the word
together. Long unbroken words can overflow. `gap` adds space between lines.
`strong` selects bold. A custom text measurer receives width zero for
unwrapped runs.

## Typefaces and spacing

`font-file`, `font-size`, `font-weight`, `letter-spacing`, `line-height`, `baseline-grid`, `text-baseline` and `color`
inherit through the layout tree. Use a local font filename or `#f` for
the bundled face. Each mount caches the faces it loads. Text measurement
and painting use the same face. A custom three-argument measurer can read
`(current-text-run)` to inspect the current layout object.

Bundled Lexend Deca supports 400 (Regular), 500 (Medium), 600 (SemiBold)
and 700 (Bold). Use `(font-weight 600)` for a section heading. The aliases
`'normal` and `'bold` select 400 and 700. A custom file selects one face.
Bold adds a second impression to that face. For a dedicated custom bold
file, set its weight to 400 to avoid extra emphasis.

Letter spacing is a nonnegative distance in logical pixels.
Zero preserves Panda's shaping and uses native wrapping by default. Positive spacing paints
individual grapheme clusters and can wrap between them. Reserve it for
short display labels. Keep zero spacing for connected scripts and body text.
The renderer snaps baselines and origins to framebuffer pixels after scaling.

Use `(line-height 20)` for a fixed line advance and `(baseline-grid 4)`
to align text baselines to multiples of four logical pixels. Line boxes
round up to whole grid steps. For example, a 21-pixel line on an 8-pixel
grid advances by 24. Choose enough height for the face's ascenders and
descenders. A grid aligns text without moving the widget's hit rectangle.
For these custom line boxes, untracked text wraps at spaces and explicit
newlines while each line retains shaping. Long unbroken words can exceed
the available width. See [theme typography](widgets.md#independent-axes-and-named-spacing)
to apply the settings across widgets.

Document text follows the baseline grid by default. Use
`(text-baseline 'center)` for a label in a vertically centered row.
Its line box keeps the grid height, while its natural font height sits
in the middle of that box. The baseline moves with the row, even when
the row sits between grid lines. This keeps the baseline stable when
the label changes from a word with descenders to one without them.
Use `(text-baseline 'document)` to restore grid alignment.

## Mount and update

```scheme
(import (scheme base) (bamboo application) (bamboo layout)
        (bamboo ui) (reactive))

(define-reactive count 0)

(define (install! app)
  (define view
    (mount-ui! app
      (lambda (w h)
        (column (@ (style (padding 16)))
          (text (number->string count) (@ (style (font-size 24) (color "#89e3bd"))))))
      640 360))
  view)
```

Mount on an open application. The initial ratio of pixels to logical units
comes from the [display scale](application.md#retina-windows).
Optional minimum width and height scale the canvas down
uniformly when necessary. An optional final display order defaults to 50.
Use the builder's logical dimensions to select a presentation. Colors are
`#rrggbb`. The `texture` property borrows a Panda texture.

`mount-ui!` tracks reactive reads in the builder separately from reads
during layout. Changing a value read only by a responsive selector or
item version runs layout again using the existing flow. A builder input
or a resize runs both passes. Each pass refreshes its own dependencies.
Assign reactive state on the application thread. Use `invalidate-ui!`
for changes to ordinary variables and mutable controls. Closing the
view stops tracking.

`mount-ui-sync!` takes the same arguments and uses
[`on-frame-sync!`](application.md#waiting-for-work-on-desktop) to avoid
scheduler overhead. Use it when every builder, renderer, layout procedure
and observer completes synchronously. Keep `mount-ui!` if any of them
can call `await`.

### Row hover

Moving between rows in the same versioned data view checks the mounted
item versions and repaints changed cards in place. The keyed parent stays
mounted. A local repaint emits a paint notification without a workspace
build. Changes to focus, pressed state, geometry or the surrounding
controls can still require a layout pass.

### Fixed-size reactive text

Read the reactive value in the `text` expression itself and give the
label numeric dimensions. For example, a frame counter can change
without rerunning the workspace builder or arranging the row.

```scheme
(define-reactive frame-number 0)
(define (counter)
  (text (number->string frame-number)
    (@ (key 'frame-counter)
       (style (width 112) (height 24) (justify 'end) (clip #t)))))
```

Use `(justify 'center)` to center the value. The default starts at the
left edge. Bamboo updates the retained text runs on the next frame,
including emphasis, and skips unchanged strings. Removing or replacing
the label releases its subscription, even if the new label reuses its
key. In a virtual row, the row key is sufficient.

Reading the value before calling `text` still subscribes the caller.
Text with intrinsic dimensions, nonzero letter spacing or a call
through `apply` uses ordinary reactive layout.

### Watching a view

Use `(on-ui-build! view refresh!)` when resources depend on a successful
workspace build. This includes the first paint, resizing and explicit
invalidation. A widget patch, a fixed-size text update or a grid refill
does not run this callback. The callback takes no arguments. Like
`on-ui-paint!`, `on-ui-build!` returns a disconnect procedure.

Use `on-ui-paint!` to update a second view after the first commits its
layout and native paths. Mount the second view later in registration
order to refresh it in the same frame.

```scheme
(define disconnect
  (on-ui-paint! catalog-view (lambda () (invalidate-ui! counters))))
```

The observer receives no arguments. Idle frames, translations within
the buffer, animation steps and failed paints skip it. Call `(disconnect)`
to stop early. Closing the source view disconnects all observers.

Use `(on-ui-layout! view proc)` to follow a moving anchor. The callback
receives one symbol, `paint`, `scroll` for a translation or local row refill,
`motion` for a layout animation step, or `close` after the layout is
released. A paint takes precedence when events coincide. Idle frames
and failed paints stay silent. The result is an early disconnect.

An invalidated view calls its builder once on the next frame. The builder
still describes the whole view. Bamboo compares the description with the
previous tree, reuses matching rectangles and updates individual native
paths. Changing a color alone skips measurement and arrangement in the
built-in layouts without responsive branches. Responsive selectors and
custom arrangers run on each invalidation because they
can read external state. Each view caches up to 512 layout measurements
in font units. A second cache holds up to 512 natural sizes found when
checking fixed labels for wrapping during paint. This keeps a stream of
unique serial numbers from evicting measurements for common titles.
A string that fits on one line can reuse its measurement
at another size or width. Wrapped text also depends on the line width
in font units. Changing a label updates its text, scale and wrapping in
place. Treat descriptions, keys and their strings as immutable between builds.

A view also keeps up to 32 untextured surface prototypes. Equal corner
cuts and dimensions share geometry. Each path keeps its own transform,
texture and tint.

On a failed build or paint, the last successful tree stays available and
the view retries on the next advance. Closing the scene releases the view.
For manual teardown use `close-ui!` and stop any separate bindings.

## Stable keys and transitions

Choose a key that identifies an object across presentations. For example,
move this square by changing `x` and invalidating the view.

```scheme
(define (marker x)
  (stack
    (box (@ (key 'marker) (style (transition-layout .28)
         (offset x 24) (width 48) (height 48)
         (background "#89e3bd"))))))
```

`transition-layout` takes seconds and defaults to zero. A keyed object
that changes rectangles moves and scales with smooth acceleration and
deceleration. Changing its destination mid-flight starts a fresh transition
from the visible rectangle. Repainting without changing the destination
keeps the existing clock. Animation advances on frames without calling
the builder. Initial placement, viewport resizes and objects inside clips
snap to their target. An animated container scales its entire subtree,
so use a keyed leaf for artwork that changes position beside fixed text.
Ridgepack's `locker-icon` shows this pattern.

`(ui-node view key [occurrence])` returns the borrowed Panda parent or
`#f`. Repeated keys match by zero-based traversal order. Keep the order
stable or choose distinct keys when the instances need separate identities.
Ridgepack uses the first occurrence for the tile and the second for its
icon. Unkeyed draws match by child position under the nearest key.
Keep the parent under Bamboo's control. Removal or teardown retires it.

Use `ui-hit` for output pixels and `hit-test` for logical coordinates.
Left and top edges are inclusive. Right and bottom edges are exclusive.
Clipping applies to descendants. The last drawn keyed child wins.
`ui-layout` reports current animated rectangles. Moving leaves temporarily
draw above siblings and `ui-hit` gives them matching priority.
`next-key` cycles distinct keys in document order. `direction-key` uses
rectangle centers and penalizes lateral movement. Repeated keys share an
action, and the first placement serves as the focus origin. In
`(direction-key tree current direction project wrap?)` the optional
projection maps each key to its focus ID or `#f` to skip it. Pass `#t`
as the final argument to wrap at the edge.

### Timing and interruptions

The transition declarations in `(bamboo layout)` accept seconds or a
timing value. A plain duration gives smooth movement and linear color
changes. Use `tween` to choose a curve or `spring` to carry velocity
through a change of direction.

```scheme
(box (@ (key 'power) (style (width power-width) (height 8)
     (background power-color)
     (transition-layout (spring .36 .86))
     (transition-color (tween .12 'ease-out)))))
```

- `(tween seconds [curve])` accepts `'linear`, `'smooth` (default),
  `'ease-in`, `'ease-out` and `'ease-in-out`.
- `(spring seconds [damping])` settles exactly at the supplied time.
  Damping defaults to 0.82. Try 0.65 for more bounce or 1 for critical
  damping. Both arguments must be positive and damping can be at most 1.

### Showing and hiding a group

```scheme
(and inspecting?
     (column (@ (key 'folio) (style (background "#152638") (padding 20)
       (transition-enter (tween .22 'ease-out) 0 18 .97)
       (transition-exit (tween .16 'ease-in) 0 12 .98)))
       (text "Inspection")))
```

Both declarations take `timing [dx dy [scale [opacity]]]`. The defaults
are `0 0 1 0` for a fade in place. Here the panel starts 18 logical
units below its destination at 97% size and zero opacity. Scaling is
centered. The outermost animated group moves its whole subtree. Put
independently moving pieces beside that group in a stack.

Removing the group drops its hit targets and `ui-node` entries immediately.
Bamboo draws a copy until the exit finishes. Show the same key again
during the exit to reverse from its visible position and opacity.

### Shared elements

In `make compendium`, select a card and press **V**. The selected icon
already has a key in the grid. In the higher overlay, give the enlarged
icon its own key and point it at the grid's mounted view and source key.

```scheme
(box (@ (key (list 'enlarged id)) (style (texture (icon id))
     (offset 397 74) (width 224) (height 224)
     (shared-element view (list 'art id) (spring .48 .8)))))
```

![The bow moves from the selected card into the opening panel](assets/compendium-flight.png)

Keep the source mounted on the same output. Bamboo hides it while
the destination is present, preserving its space in the grid. The
destination draws its own artwork and can travel outside the inherited
clip. It samples the source rectangle on opening and again on closing,
even when the views use different logical scales. A missing or already
hidden source skips the trip. Use one destination per source.

![The settled inspection panel with Reduce motion above Back to catalog](assets/compendium-inspect.png)

### Reduced motion

Call `(set-ui-motion! view #f)` from `(bamboo ui)` for each mount,
including the overlay view. Layout changes, entry, exit, color changes
and scrolling then snap into place. Running animations settle on the
next frame. Read the setting with `(ui-motion? view)` and pass `#t` to
restore motion for future changes.

## Inspect an update

`(ui-outlines! view #t)` displays rectangles and the association list
returned by `(ui-stats view)`. The overlay itself is excluded from counts.

| Counter | Meaning |
| --- | --- |
| moving | Live groups moving or entering, including shared elements |
| exiting | Departing copies still visible after removal |
| measured | Text measurement cache misses in the last successful build |
| arranged | Flow objects whose child rectangles were recomputed |
| created, removed | Native parents and draw paths added or retired |
| reused | Paths kept from the previous build, including updated paths |
| skipped-draws | Retained draws in unchanged keyed groups that bypassed painting, included in reused |
| updated | Retained entries with changed properties, parent or bounds |

`(ui-changes view)` lists the last build's individual edits. For example,
`(updated box key flask 0)` identifies the first flask background. Numbers
between the draw kind and the key are child indices from the draw back
toward the keyed parent. A replacement appears as creation and removal.

The layout pass remembers the most recent measurement of each flow object
at its available width. Custom measurement callbacks should give consistent
answers within one pass. A new pass starts with an empty cache.

For repeated drag offsets, `(make-layout-translator tree key)` returns a
procedure taking logical `dx` and `dy`. Each call moves matching subtrees
relative to the original tree and shares unaffected branches. Create a
new translator when the source tree changes. `ui-preview-offset!` handles
this automatically for a mounted panel.

Headless callers can use `(relayout root w h measure-text previous on-arrange)`
with a previous placement tree and the same measurement policy. The callback
receives each object that needs arrangement. Pass `#f` for a fresh start.
