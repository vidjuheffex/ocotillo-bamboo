# Themes and custom widgets

Run `make themes` and switch between Bamboo, Studio, Terminal
and Fantasy. Drag Balance past either end, press Enter to center it and
change the theme. The same widget IDs keep their values and focus.
The playground simulates a mixer. It does not play audio.

![Fantasy palette and custom slider thumbs](assets/theme-playground.png)

![Terminal field receiver and live waveform](assets/theme-terminal.png)

The demo shares channel state across four layouts. Fantasy and Terminal use
original illustrated backdrops. The switches, readings and buttons inside
the frames are live widgets. Hardware decorations on the bezel are static.
The demo looks for local condensed, monospace and serif fonts on macOS,
Windows and Linux, falling back to bundled Lexend when unavailable.
Set `(font-file path)` on a container, widget or named text part to
override its inherited face. Use `#f` to restore bundled Lexend.
For example, give just the number field's suffix a different font.

```scheme
(widget-defaults 'number-field
  (part 'suffix (font-file mono-path) (font-weight 'bold) (letter-spacing 1)))
```

See [text layout](layout.md#typefaces-and-spacing) for measurement and wrapping.

## Style one widget

Use these imports with a [widget mount](widgets.md#mount-a-settings-panel).
Assume `save!` is a procedure taking no arguments.

```scheme
(import (scheme base) (bamboo widgets) (bamboo layout) (bamboo theme))

(button
  (@ (key 'save)
     (on-click save!)
     (style
       (background "#0000ff")
       (color "#ff0000")
       (when-state 'hover (background "#3344ff"))
       (when-state '(focused pressed) (border 2 "#ffffff"))
       (when-state 'disabled (opacity .45))))
  (text "Save"))
```

The button retains its focus frame, hit target and activation behavior.
Choose text colors with sufficient contrast in production. The saturated
blue and red illustrate how to change the two colors independently.

## Share a style

```scheme
(define studio
  (theme night-theme
    (corner-radius 0)
    (theme-token 'accent "#ffbe66")
    (theme-token 'density 'normal)
    (widget-size-defaults 'button 'compact (part 'face (padding 0 8)))
    (widget-variant 'button 'primary
      (background "#003f8c") (color "#ffffff")
      (when-state 'hover (background "#175cae")))
    (widget-defaults 'slider
      (part 'rail (height 4))
      (part 'thumb (width 14) (height 14) (radius 2)))))

(define (actions save! cancel!)
  (with-theme studio
    (with-widget-style 'button ((padding 3))
      (row (@ (style (gap 8)))
        (button (@ (key 'save) (label "Save") (on-click save!) (variant 'primary)))
        (button (@ (key 'cancel) (label "Cancel") (on-click cancel!) (size 'compact)))))))
```

Construct widgets inside the scope. Each captures its palette at construction.
The [density table](widgets.md#choose-a-density) gives built-in sizes.
Here the scoped padding adjusts the outer focus frame. The compact
button's face keeps eight pixels between the label and each side.
`with-theme` binds `widget-theme` dynamically. Start with `night-theme`,
`paper-theme`, or a [custom palette](controls.md). Read a token with
`(theme-color studio 'accent)`. Use the same accessor for application
tokens such as a panel radius. Custom layout nodes keep explicit radii.
`corner-radius` changes themed frames and faces, rails, fills and options.
Radio groups, scroll lists and segmented tabs expose the outer focus ring as `(part 'frame ...)`.
Rounded surfaces cap their radius at half the shorter side so slider ends stay circular.
Switch tracks, color previews, keyboard keys and prompt keycaps follow the theme.
Round switch and slider thumbs keep their shape until explicitly styled.

A pointer press keeps logical focus and hides the ring. Navigation commands
and explicit focus requests reveal it. Use `(when-state 'focus-visible ...)`
for a keyboard or controller outline and `focused` for logical focus.
Default buttons blend 7% toward the foreground on hover and 14% toward
black on press, with an 80 ms transition. Selection keeps its accent.
Use `(button-tone base ink 'hover)` or `(button-tone base ink 'pressed)`
to derive matching colors for custom fills. See [icons](widgets.md#icons)
to replace artwork across a theme.

Rules apply in this order.

1. Built-in appearance and theme tokens
2. Widget defaults
3. Size, then variant
4. Scoped overrides, outermost first
5. Instance declarations

Within each layer the last matching declaration for a property wins.
A state list requires all its members. An unconditional instance background
therefore overrides a theme hover background. Put an instance hover rule
after the background to change it. Inspect the override declarations with
`(widget-resolved-style studio 'button 'face '(hover) (variant 'primary))`.
The result is a layout style. It excludes the built-in painter's defaults.

## Parts

Text properties target the label. Button background, texture, gradient and
radius target the face. Geometry, opacity and borders target the root.
Use `part` to select a different surface. Every basic widget accepts
declarations in the `style` clause of its `@` block.

| Widget | Named styling targets |
| --- | --- |
| button | root, face, label |
| toggle | root, face, label, track, thumb |
| checkbox | root, face, label, box, indicator |
| slider | root, label, value, rail, fill, thumb |
| progress-bar | root, label, value, rail, fill |
| text-field, text-area | root, face, input, label, text, placeholder, selection, caret |
| number-field | root, face, input, label, text, placeholder, selection, caret, suffix, increment, decrement |
| radio-group | root, frame, label, option, option-label |
| scroll-list | root, frame, label, counter, option, option-label |
| dropdown | root, face, label, value, arrow, option, option-label |
| action-button | root, label |
| custom | root |

### Compound widgets

Use the same rules in theme defaults, scopes and local styles. For a part
that is a child widget, place the child's rules inside the parent part.
The child evaluates its own interaction states. For example, this tab bar
has square outer corners and highlights only the hovered option.

```scheme
(tab-bar
  (@ (key 'pages) (value (bind-value page))
     (style (part 'strip
              (part 'frame (radius 0))
              (part 'option (radius 0)
                (when-state 'hover (background "#355678"))))))
  (tab (@ (key 'files) (label "Files") (render build-files)))
  (tab (@ (key 'history) (label "History") (render build-history))))
```

The table lists additional targets beyond the root. Use `part` for a
surface and nested `part` rules for a child widget. Put child state
selectors inside its part. A tab descriptor supplies content through
its render procedure. Style the strip on the tab bar.

| Widget | Surfaces | Child widgets |
| --- | --- | --- |
| toolbar, button-group, property-inspector | — | Caller supplies children |
| tab-bar | — | strip (radio-group) |
| property-row | label | Caller supplies editor |
| section | root accepts open | header (action-button) |
| xyz-field | — | axis, then x, y or z (number-field) |
| date-picker, time-picker | — | field (number-field) |
| color-picker | swatch, label | channel, then red, green or blue (slider) |
| range-slider | rail, fill, thumb | — |
| action-button | label, icon | — |
| icon-button | icon | button (action-button) |
| split-button | — | primary, menu |
| command-menu | — | item |
| command-palette | — | search (search-field), menu (command-menu) |
| search-field | — | input, clear |
| combo-box | — | input, option |
| multi-select | — | option |
| dock-tabs | — | tab |
| tree-view | row | expander, item |
| data-view | row, empty | Caller renders cells |
| data-table | header | body (data-view) |
| dialog-panel | title | close |
| splitter | handle | — |
| notice, tooltip-label | label | — |
| keyboard | key, key-label, preview | — |
| binding-prompt | keycap, key-label, label | — |

Segmented controls use radio-group parts, editable cells use text-field
parts, and tri-state controls use action-button parts. Set the on-screen
keyboard palette with `set-keyboard-theme!` and pass a palette directly
to `binding-prompt`. Gamepad face symbols keep their circular shape.

Option hover and press rules apply to the individual pointer target.
The frame shares focus and disabled state across the group. Data rows
track selection, hover, press, focus and disabled state even with
`data-item-version` enabled.

Available interaction states include hover, pressed, focused, disabled,
checked, open, editing, invalid and dragging. Use selected on options,
action buttons and data rows. A selector only applies where the widget
provides that state. Editor line height and hit testing still use the
standard metrics. Keep text sizes close to the defaults in editable fields.

## Replace a part

Button content, the dropdown arrow and the slider thumb support
`part-view`. The callback receives the group and item and returns an
ordinary layout node. Keep slider thumb widths numeric.

```scheme
(define (save-content group item)
  (row (@ (style (align 'center) (justify 'center) (gap 8)))
    (box (@ (style (width 8) (height 8)
            (background (if (widget-state? group item 'hover)
                                   "#ffe095" "#77ccaa")))))
    (text (widget-label item) (@ (style (color "#ffffff"))))))

(button
  (@ (key 'save)
     (label "Save")
     (on-click save!)
     (style (part-view 'content save-content))))
```

For a [complete custom view](widgets.md#customize-a-widget) use
`widget-view`. The widget library exposes `widget-id`, `widget-value`,
`widget-label`, `widget-state?`, `widget-focus`, `widget-hover` and
`focus-widget!` for these callbacks.

## Custom behavior

```scheme
(define (pad on-change!)
  (define (handle event x y)
    (case event
      ((down drag up) (on-change! (min 100 (max 0 x))) #t)
      ((accept) (on-change! 50) #t)
      (else #f)))
  (define (draw group item)
    (box (@ (style (background (if (widget-state? group item 'pressed)
                                   "#43cfac" "#146e66"))))))
  (custom-widget
    (@ (key 'pad)
       (on-event handle)
       (render draw)
       (style (width 100)
              (height 28)
              (when-state 'focused (border 2 "#ffca56"))))))
```

A press captures the pointer. Drag and release deliver local coordinates,
including positions outside the widget. Cancellation sends `cancel` with
two false coordinates. Removing or disabling a captured widget cancels it.
Keyboard and gamepad commands such as `left`, `right` and `accept` also
receive two false coordinates. Return true to consume a command or false
to permit standard navigation. Tab moves focus. Bind `widget-navigation`
to `spatial` and optionally `widget-wrap-focus` to `both`, `horizontal`
or `vertical` around the call to `mount-widgets!` for spatial navigation.

## Migrating manual groups

Replace the controls and control-input imports with one
`(bamboo interaction)` import. Replace control-style with `(bamboo theme)`.
For manual groups, change `button` to `button-behavior`, `slider` to
`slider-behavior` and likewise for the other basic constructors. The layout
constructors in `(bamboo widgets)` take [named properties](widgets.md#properties-and-children). All three
libraries can be imported together. See [interaction groups](controls.md)
for custom screen navigation and overlay ownership.
