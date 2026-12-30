# Layout and presentation

Run **`make ridgepack`** from a checkout. Pack three items to meet the
warmth, water and food targets for each crossing. Switch views with **V**
while the pack is partly full. The locker, wheel and pack all present
the same Scheme data. Press **F1** to see the rectangles Bamboo computed.
Orange outlines mark keyed objects and turquoise outlines mark the rest.

![Ridgepack showing a field kit and three resource meters](assets/ridgepack.png)

| Control | Action |
| --- | --- |
| Click an item or press 1 through 6 | Add or remove gear |
| Click a packed item | Remove it |
| Tab or arrows, then Space | Move focus and activate |
| V | Cycle between grid, list and wheel |
| R | Empty the pack |
| Enter | Try the next crossing or restart after the final one |
| F1 | Toggle layout outlines |
| Esc | Close the demo |

Run `make check-ridgepack` for a headless playthrough with keyboard events,
hit tests, a restart and four PNGs in `dist/`. The desktop equivalent is
`uv run --locked --extra desktop ocotillo demos/ridgepack.scm --smoke`
after creating `dist/`. The playable example and its original pixel art
are in `demos/ridgepack.scm` and `demos/ridge-art.scm`.

## Present a document

A document is an ordinary Scheme list. The first symbol names the element.
An optional second list starting with `@` holds attributes. The remaining
children are strings or elements. Use `attr` to read a single value,
`children` to obtain the children and `content` to concatenate descendant
strings. An application can load documents as data with Scheme's `read`.

```scheme
(import (scheme base) (bamboo layout) (bamboo stylesheet))

(define kit
  '(locker (item (@ (id mug)) "Mug")
           (item (@ (id rope)) "Rope")))

(define-style card (padding 8) (background "#273d53"))

(define-stylesheet guide
  (element (locker n)
    (grid (auto-tracks 120) (gap 12) (process-children n)))
  (element (item n)
    (column card (key (attr n 'id)) (text (content n))))
  (mode compact
    (element (locker n)
      (row (gap 4) (process-children n)))))

(define tree (layout (present kit guide) 300 80))
(hit-test tree 12 12)  ;; mug
(layout (present kit guide 'compact) 300 80)
```

`define-stylesheet` expands into Scheme procedures. Use `stylesheet` inside
a procedure to close over local state or the current viewport dimensions.
The first matching rule in a mode wins. A missing mode rule falls back
to the default element rule. An unknown element raises an error. The active
mode continues through `process-children`, including through default rules.
Pass a second argument to `process-children` to switch mode for one subtree.
Strings produce text by default. Each rule can return an arbitrary flow
object, introduce wrappers, filter children or delegate to a procedure.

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

An invalidated view builds once on the next frame. The renderer prepares
a complete replacement before swapping it in. If a build fails, the old
tree remains available and the view retries on the next advance. Static
views retain their drawing. Resize and invalidation currently rebuild the
entire view. `ui-outlines!` toggles a separate inspection layer.

Use `ui-hit` for output pixels and `hit-test` for logical coordinates.
Left and top edges are inclusive. Right and bottom edges are exclusive.
Clipping applies to descendants. The last drawn keyed child wins.
`next-key` cycles distinct keys in document order. `direction-key` uses
rectangle centers and penalizes lateral movement. Repeated keys share an
action, and the first placement serves as the focus origin.

`close-ui!` releases the layer and frame callback early. Stop any separate
bindings when retiring their targets. Closing the scene cleans up both.
