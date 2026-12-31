# Widget and editing proposal for Bamboo 0.10.0

The [widget manual](widgets.md) covers mounting, numeric editing, linked XYZ
fields, property rows, sections, toolbars, tabs and transaction history.
The retained painter protocol remains a proposal. Existing applications can keep using the
[controls](controls.md), [layout](layout.md) and UI APIs independently.

The acceptance case is a pose inspector with a toolbar, three numeric
fields, a slider, a custom painter and document undo. Changing a tool can
replace the fields while a panel stays mounted. Walk West owns transforms,
coordinate systems, pose snapshots, file formats and visual identity.
This proposal leaves viewport widgets, cameras, scene input, gizmos and
timelines for separate design work. It reserves no API for them.

## What the editor does today

| Evidence from the two checkouts | Reuse | Work Bamboo could take over |
| --- | --- | --- |
| Walk West `src/world_widgets.sld`, `mount-widgets` and `pointer-for` | Bamboo already captures a slider and handles navigation. | Replace position-based IDs, one-unit layouts per target, coordinate conversion and parallel focus, popup and cleanup lists. |
| Bamboo `ui.sld`, `interaction.sld` and `theme.sld` | The standard UI tracks reads, paints keyed nodes and exposes placements to input. | Let custom painters consume that same geometry and interaction state without implementing input. |
| Walk West `src/widget_number_field.scm` and `src/motion_editor.scm` | Text controls already handle selection, composition, clipboard and local undo. | Own draft parsing, field focus, stepper regions, invalid styling, clamping and commit policy. |
| Walk West `src/flashlight_editor.scm`, `axis-field` | The game knows which axes are active and how to apply changes. | Display changing units and steps while keeping absolute input separate from relative adjustments. |
| Walk West `src/widget_history.scm` and `src/motion_settings.scm` | The document already owns history and groups edits. | Define gesture boundaries, cancellation, bounded history and consistent observer timing. |
| Walk West `src/pose_editor.scm`, `pose-editor-header` and `pose-view-toolbar` | The game chooses actions, labels and visibility. | Compose keyed, themed controls with shared sizing, hints and navigation. |

## One panel, one layout

Use `(bamboo widgets)` for buttons, tab bars and larger compositions.
Widgets go directly into ordinary `(bamboo layout)` containers.
`mount-widgets!` connects input and delegates rendering and lifecycle
to `(bamboo ui)`. The existing controls library supplies behavior internally.
Use the existing unique symbol ID as the interaction key within each panel.
Reject duplicates before replacing the live tree.

Today Walk West adapts a resized slider to a synthetic placement.
This excerpt shows the conversion in `pointer-for` with the bounds unpacked.

```scheme
(let ((tree (flow:layout (flow:box (flow:key id)) 1 1)))
  (bc:control-pointer! group tree event
    (if (and x (positive? w)) (/ (- x u) w) -1)
    (if (and y (positive? h)) (/ (- y v) h) -1)))
```

The [inspector example](widgets.md#numeric-fields-and-inspectors) uses an
existing action map and a document. The builder calls the same widget constructors for simple and composite elements.
The panel observes reactive reads in the builder. Plain mutable models can
invalidate explicitly. The host owns the action map and its device adapters.
The mount owns only its subscriptions, input routing and presentation.

### Layout, rendering and input contract

1. Build a pure tree and reconcile by ID and widget kind. Retain focus,
   text selection, scroll and capture across reorder or resize. Replace
   handlers on rebuild. Use a different key when changing the edited
   property or document. Cancel an old interaction before replacing its target.
2. Resolve layout once per invalidation. Derive paint order, clipped hit
   regions, navigation and part rectangles from the same displayed placements,
   including scroll and animation. Hit test front to back. A skin can provide
   metrics and layout for parts such as step buttons before placement.
3. Default to Bamboo's control styles. A retained custom painter receives
   create, update and dispose calls keyed by control and part. An update
   carries the displayed rectangle, effective clip, stacking order, content
   and visual state. A painter owns its drawing resources. It never registers
   hit regions. A skin change that alters metrics triggers layout.
4. Route modal input first, then popup, then the active panel. Escape closes
   the innermost interaction. Restore focus to the opener if eligible,
   otherwise the next enabled control in traversal order. A captured drag
   continues outside its bounds using current geometry. Release ends it once.
5. Cancel on disable, removal, focus loss during drag or scene disposal.
   Release capture before disposing targets. Unsubscribe even on a failed
   mount. An unchanged panel should cause zero new layout passes, painter
   updates or subscription churn on idle frames.

Icon buttons, searchable selectors, tooltips and declarative modal dialogs
remain possible additions. Keep search text, open sections and active tabs transient.

## Numeric editing

The motion editor currently supplies its own clamp and step logic.

```scheme
(define (change value)
  (ui:signal-set! source (max (motion-field-low field)
                             (min (motion-field-high field) value))))
(ui:number-field (motion-field-label field) source 1 change
  (lambda (delta) (change (+ (ui:signal-value source) delta))) enabled?)
```

With a model binding the equivalent for an enabled field is

```scheme
(number-field 'speed (motion-field-label field)
  (value-binding (lambda () (ui:signal-value source))
                 (lambda (n) (ui:signal-set! source n)))
  (minimum (motion-field-low field)) (maximum (motion-field-high field))
  (step 1))
```

A nonreactive binding needs a host invalidation when it changes externally.
For the flashlight, the binding writer receives an absolute value.
An optional `on-delta` replaces the default additive step. Walk West can
multiply scale by 1.025 on a positive step and divide on a negative one.
Bamboo rereads the model after either operation. It never adds a second step.

| Event | Behavior |
| --- | --- |
| Focus | Select all by default. Keep a local draft and leave units outside the editable text. |
| Type or paste | Accept signed decimal drafts including incomplete signs and dots. Mark invalid drafts. Reject nonfinite results and fractional input in integer mode. Never write while composing. |
| Enter | Parse, round using the configured rule, clamp and write once if changed. Keep invalid input focused. |
| Escape or blur | Escape discards. Blur commits valid input and reverts invalid input. Removing a control discards unfinished text. |
| Up, Down or step button | Commit a valid dirty draft and apply the signed step in one edit. Block steps on invalid drafts. |
| Optional scrub | Begin on a drag threshold, preview signed deltas, commit on release and restore on cancel. Keep click-to-edit available. |
| External change | Refresh clean text. Preserve a dirty draft until commit or cancellation. Escape reveals the latest model value. |

Provide integer and decimal modes, finite ordered bounds, positive step,
display precision, optional commit rounding, suffix, select-all policy and
custom parse and format procedures. Formatting alone never changes the model.
Keep text undo local while editing. Route document undo outside the field.

## Transactions belong to the document

The [inspector demo](widgets.md#cancellable-slider-edits) now uses
Reactive's document histories and Bamboo's optional `(bamboo edits)`
adapter. Reactive owns atomic restoration, live previews, nested commands,
limits and labels. Bamboo starts and ends slider gestures. The existing
`batch` and `call-with-undo-group` APIs remain available.

Keep the history and its cells outside the panel and the reload batch.
Create view cells outside the document history. Wrap discrete document
writes in `undoable` and keep UI updates outside the command. Walk West owns pose mathematics and
snapshot formats. Revisit a snapshot adapter only if immutable values in
Reactive cells prove insufficient for those models.

## Delivery and review

Start each behavior change with a failing headless SRFI 64 test. Keep import
checks safe for workers. Use a synthetic inspector in Bamboo so this work
requires no edits to Walk West.

| Order | Proof required before moving on |
| --- | --- |
| 1. Panel and painter | Reorder and resize during capture, clip a partially visible target, remove a focused child and verify no idle painter work or leaked subscriptions. |
| 2. History | Drag through 100 updates, undo once, cancel with redo pending, restore XYZ atomically, isolate two documents and retain history across remount and reload. |
| 3. Numbers | Exercise signed drafts, composition, bounds, rounding, custom units, additive and multiplicative stepping, invalid blur and scrub cancellation. |
| 4. Components | Run the same inspector with the default and custom painters. Verify keyboard, controller, pointer, modal restoration and browser text input. |

Before the next stage, review two choices. Should custom painters receive
part-level updates or whole widgets? Should invalid blur revert or keep the
draft visible? The examples assume part-level updates and revert on invalid blur.
