# Materials, shaders, lights and render targets

Run `make glaze` to render `dist/glaze.png` with OpenGL. The
[glaze example](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/glaze.scm)
generates a 16 × 16 pattern in Scheme, repeats it around the bowl and
combines a material base color with a named paint uniform. The rest of
the scene still uses the original vertex colors.

![Bamboo in a teal bowl with a gold diamond band](assets/glaze.png)

## Bind resources

Import these libraries on the scene thread with the desktop extra or
a compatible host Panda build. Each constructor returns the underlying
Panda object. The following example can run without a window.

```scheme
(import (scheme base) (only panda3d.core NodePath)
        (bamboo material) (bamboo texture) (bamboo shader))

(define bowl (NodePath "bowl"))
(define glaze
  (make-material "lagoon"
    (base-color 0.025 0.29 0.32 1.0)
    (roughness 0.35)
    (metallic 0.0)))
(define stripe
  (make-texture "stripe" 2 1
    (bytevector 255 222 160 255  12 74 80 255)))
(set-texture-sampling! stripe 'repeat 'trilinear)
(set-material! bowl glaze)
(set-texture! bowl stripe)
(set-shader-input! bowl "paint" 1.0 0.88 0.61)
```

Binding state alone does not draw geometry. In a scene, use the path
returned by [`attach-geometry!`](geometry.md) or its parent. Panda
propagates state to descendants. The renderer or shader determines
which material properties and inputs contribute to the result.

### Materials

`(make-material name option ...)` constructs a native Material.
`(base-color r g b a)`, `(roughness value)` and `(metallic value)`
each accept components from 0 to 1. Omitted properties retain Panda
defaults. Duplicate and unknown options raise errors. An alpha component
alone does not enable transparency.

`(set-material! path material)` binds the material. `(clear-material! path)`
removes the local override. This leaves the parent and other placements
alone.

### Textures

- `(make-texture name width height pixels)` copies an RGBA8 bytevector.
  Use positive exact dimensions and four bytes per pixel. The first row
  is the bottom of the image.
- `(load-texture path)` reads an image from a filesystem path into an
  independent Texture. Missing and unreadable files raise an error.
- `(set-texture-sampling! texture wrap filter)` sets both axes to `'repeat`
  or `'clamp`. Choose `'nearest`, `'linear` or `'trilinear`. Trilinear
  uses linear mipmap filtering when shrinking and linear magnification.
  Changing a texture affects every placement sharing it.
- `(set-texture! path texture)` binds Panda's default stage. GLSL can read
  it as `p3d_Texture0`. `(clear-texture! path)` clears only that stage.
  For additional named samplers pass the Texture to `set-shader-input!`.

### GLSL and live replacement

`(make-shader vertex fragment)` accepts two nonempty source strings.
Supply the version directive and feature definitions appropriate to
the host. Bamboo preserves the sources and leaves Python modules alone.

`(set-shader! path program)` uses Panda's deferred compilation. For a
live replacement, pass the current graphics state guardian as a third
argument on the draw thread. Obtain it from the host's graphics output
with `(call-method win 'get-gsg)` using `(ocotillo python)`. In the
single-threaded demo the host already has the context current.

```scheme
(define (replace-program! path gsg vertex fragment)
  (let ((candidate (make-shader vertex fragment)))
    (set-shader! path candidate gsg)))
```

Panda prepares the candidate before Bamboo changes the path. If preparation
fails, the existing program remains bound and the caller receives an error.
The driver reports GLSL diagnostics. This check cannot detect every
draw-time issue, such as an unbound sampler or missing vertex attribute.

Use `(set-shader-input! path name value)` for a scalar or native Panda
object. Pass multiple numeric components for a vector as in the example.
`(clear-shader-input! path name)` removes one named input.
`(clear-shader! path)` clears the local shader selection. Remove
unneeded input bindings separately. A scene borrows these resources.
After [disposal](geometry.md#ownership-and-transforms), release any
references retained by application code.

Run `make check-render` to verify the material, texture, live tint changes,
rejected shader replacement and scene disposal against rendered pixels.
The test intentionally compiles one invalid fragment shader. The [browser probe](showcase.md#browser-smoke-test)
covers basic drawing, tint and disposal under WebGL2. Multithreaded draw
contexts remain unverified.

### Loading GLSL files

Import `(bamboo shader-source)` for `(shader-source directory entry generated flags)`.
The loader expands quoted includes relative to the file containing them.
It preserves comments and repeated includes, resolves paths under the
source root and rejects cycles. Expansion happens before GLSL preprocessing,
so even includes inside inactive branches need to exist.

```scheme
(define generated
  (list (cons "settings.glsl" (lambda () "const float gain = 0.8;"))))
(define fragment
  (shader-source "shaders" "surface.frag" generated '("USE_FOG")))
```

Generated names are relative to the root. The associated zero-argument
procedure returns source text. Pass `'()` for either empty list. Each flag
is a GLSL identifier inserted as a `#define` after the leading `#version`
line. Sources are read again on every call. See the
[riverbank showcase](showcase.md) for a live example.

## Lights and shadows

Import `(bamboo light)` explicitly. `(make-directional-light name)` and
`(make-spot-light name)` return native Panda lights; `(attach-light! owner parent
light)` returns a native NodePath and registers removal with the owning scene.
Construct coordinate-sensitive resources **after opening the application**.
The attachment parent is independent of the owner: the showcase preserves the
host render parent shared by its camera, rather than moving lights under the
Bamboo scene root.

```scheme
(import (bamboo light))
;; In setup, after open-application!:
(define sun (make-directional-light "sun"))
(define lamp (attach-light! owner host-render sun))
(set-light! owner landscape lamp)
```

`(set-light! owner path light-path)` installs a scene-owned binding on an
explicit path. Disposal clears that binding before removing owned light
attachments. A binding already present is not adopted. `(clear-light! path
light-path)` clears just the specified light, not sibling lights. Borrowed
native lights and paths survive disposal. Each `(path, light-path)` binding
has one owner until disposal: `clear-light!` changes native state but does not
cancel that owner's cleanup. Do not clear and transfer the same binding to a
second owner before disposing the first; there is deliberately no global
binding registry or implicit ownership transfer.

`(configure-shadow! light width height lens mask tag-key tag-states)` configures
a directional or spot light. Supply exact dimensions from 1 to 2147483647, a native
lens with positive finite film dimensions and `0 < near < far`, an unsigned
32-bit camera mask, a string tag key, and an association list of unique string
keys to native RenderStates. Validation precedes native setters. The lens and
states are borrowed; the supplied association list replaces the light's tag
states. `(clear-shadow! light)` disables casting without destroying the light
or lens. Use native lens, light color, transforms and render-state operations
for additional settings. No automatic shaders or game uniforms are installed.
The showcase retains depth-shader selection and live replacement locally.

## Offscreen render targets

Import `(bamboo render-target)` explicitly. This fixed-size API owns a separate
RGBA8 color/depth offscreen output, texture, camera path and display region:

```scheme
(define target
  (make-render-target owner engine host-output render-scene lens "reflection" 256 128))
(set-texture! surface (render-target-texture target))
;; Later, or automatically when owner is disposed:
(close-render-target! target)
```

All arguments are explicit. `owner` is a live Bamboo scene; `engine` and
`host-output` are a matching live native GraphicsEngine/GraphicsOutput pair.
`render-scene` is the native root the target camera should draw, not an implicit
host scene. `lens` is borrowed and must have positive finite film dimensions
and `0 < near < far`. Dimensions are exact integers from 1 to 2147483647
(actual hardware limits can be lower and creation can fail). The camera is
attached under the owner's root; position it with ordinary native transforms.
Bamboo does not alter the host output, its regions, the supplied scene or lens.
The target requests 24-bit depth on OpenGL. TinyDisplay uses the host's
fixed depth precision (20 bits on Panda 1.11).
The target clears to transparent black with depth clearing enabled. Use native
output/region calls to select clear values, sort or other pass-specific policy.

`render-target?`, `render-target-output`, `render-target-texture` and
`render-target-camera` expose the resource and its native objects.
`render-target-closed?` reports retirement. `close-render-target!` is idempotent:
it deactivates the output, removes its regions and camera, clears render-texture
attachments and removes only this output from its engine. Cleanup continues
through individual failures and reports them. Construction failure rolls back
acquired resources. Retained native references remain inspectable after close,
but do not represent an active target; a retained texture is not cleared.
Borrowed host resources, lenses and sibling targets survive.

There is deliberately **no resize API**: construct a candidate target first,
then rebind consumers and close the old target after successful creation.
The caller owns that multi-consumer transaction. There is no render graph,
implicit capture loop, auto shader or per-frame static setup. Call from the
scene/render thread while the host is open. Advanced formats, multisampling,
context loss and browser render-target/shadow support are not yet verified.

`make check-render` exercises a real two-pass OpenGL use in `tests/render.scm`:
a private scene renders to the target, the host pass samples its texture, and
both captured and sampled pixels are checked. Headless lifetime tests cover
repeated construction/disposal, region/output counts and rollback after output
allocation. These checks do not establish a full game postprocessing pipeline.
