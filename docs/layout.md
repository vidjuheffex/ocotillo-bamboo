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
`uv run --locked --extra desktop ocotillo demos/ridgepack.scm --smoke`
after creating `dist/`. The playable example and its original pixel art
are in `demos/ridgepack.scm` and `demos/ridge-art.scm`.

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
  (text (sxml:text n) (key (sxml:attr n 'id)) (color ink)))

(define slots
  (stylesheet
    (template 'item (n)
      (text (sxml:text n) (key (list 'slot (sxml:attr n 'id))) (width 'fill)))))

(define guide
  (stylesheet
    (template 'locker (n)
      (column (gap 8)
        (grid (auto-tracks 120) (height 'fill)
          (apply-templates (items n)))
        (row (height 32)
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

`(bamboo layout)` operates on plain Scheme values. A flow object takes
styles, children, lists of either, and optional branches that can return
`#f`. Later properties override earlier ones. Use `style` to group properties
and `define-style` to name a group. There is no implicit style inheritance.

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
- `grid` allocates equal-height rows in source order. Set horizontal tracks
  with `(tracks 120 'fill (fill 2))` or `(auto-tracks 120)` for as many
  equal columns as fit. Each child occupies its whole cell. Wrap a child
  in a stack to constrain it inside its cell.
- `wrap` breaks a row between objects. `flow` also splits styled text at
  ASCII spaces. For ordinary paragraphs, a single `text` lets Panda wrap
  a run with its own font metrics. Headless measurement estimates 0.6 em
  per character and 1.2 em per line. Supply a procedure of string, font
  size and available width returning a list of two dimensions to replace it.

For example, the first panel below takes 240 units, the second reaches
its maximum of 500 and the last gets 300 after two gaps.

```scheme
(layout
  (row (gap 16)
    (box (width 240))
    (box (width (fill 3)) (max-width 500))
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

## Mount and update

```scheme
(import (scheme base) (bamboo application) (bamboo layout)
        (bamboo ui) (bamboo bindings) (reactive))

(define-reactive count 0)

(define (install! app)
  (define view
    (mount-ui! app
      (lambda (w h)
        (column (padding 16)
          (text (number->string count) (font-size 24) (color "#89e3bd"))))
      640 360))
  (bind! (application-scene app) count (lambda (v) (invalidate-ui! view)))
  view)
```

Mount on an open application. One logical unit initially equals one
output pixel. Optional minimum width and height scale the canvas down
uniformly when necessary. An optional final display order defaults to 50.
Use the builder's logical dimensions to select a presentation. Colors are
`#rrggbb`. The `texture` property borrows a Panda texture.

An invalidated view calls its builder once on the next frame. The builder
still describes the whole view. Bamboo compares the description with the
previous tree, reuses matching rectangles and updates individual native
paths. Changing a color alone skips measurement and arrangement in the
built-in layouts. Custom arrangers run on each invalidation because they
can read external state. A per-view cache holds up to 512 text measurements
by string, font size and available width. Treat descriptions, keys and
their strings as immutable between builds.

On a failed build or paint, the last successful tree stays available and
the view retries on the next advance. Closing the scene releases the view.
For manual teardown use `close-ui!` and stop any separate bindings.

## Stable keys and transitions

Choose a key that identifies an object across presentations. For example,
move this square by changing `x` and invalidating the view.

```scheme
(define (marker x)
  (stack
    (box (key 'marker) (transition-layout .28)
         (offset x 24) (width 48) (height 48)
         (background "#89e3bd"))))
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
action, and the first placement serves as the focus origin.

## Inspect an update

`(ui-outlines! view #t)` displays rectangles and the association list
returned by `(ui-stats view)`. The overlay itself is excluded from counts.

| Counter | Meaning |
| --- | --- |
| moving | Currently active transitions |
| measured | Text measurement cache misses in the last successful build |
| arranged | Flow objects whose child rectangles were recomputed |
| created, removed | Native parents and draw paths added or retired |
| reused | Paths kept from the previous build, including updated paths |
| updated | Retained entries with changed properties, parent or bounds |

`(ui-changes view)` lists the last build's individual edits. For example,
`(updated box key flask 0)` identifies the first flask background. Numbers
between the draw kind and the key are child indices from the draw back
toward the keyed parent. A replacement appears as creation and removal.

Headless callers can use `(relayout root w h measure-text previous on-arrange)`
with a previous placement tree and the same measurement policy. The callback
receives each object that needs arrangement. Pass `#f` for a fresh start.
