# Changelog

## Unreleased

- Add native directional/spot lights, scene-owned attachments and bindings, and validated shadow lens/mask/tag-state configuration.
- Add explicitly scene-owned fixed-size RGBA render targets with native access, rollback and idempotent cleanup; verify two-pass OpenGL pixels and resource lifetime.
- Migrate showcase lighting without changing its host parent, shader policy or captured images.
- Add owned and borrowed applications, ordered frame callbacks, pause and cancellation.
- Add perspective and orbit camera controls and scene-owned keyboard bindings.
- Move both demos and the browser smoke test onto the application API.
- Load relative and generated shader includes with optional feature flags.
- Add a standalone Walk West riverbank demo, desktop comparison, resource stress test and WebGL2 smoke test.
- Cache mesh buffer methods while preserving validation.

- Add native materials, RGBA and file textures, texture sampling, GLSL programs and named inputs.
- Check shader replacement in an offscreen OpenGL test and render a glazed bamboo bowl.
- Compare real Walk West terrain packets against Ursina from an isolated source copy.
- Add packed indexed geometry with float32 attributes, reusable Panda3D Geoms and native NodePath placements.
- Add parent-relative transforms, scene ownership and reverse-order cleanup.
- Render the bamboo demo and compare packed mesh installation with Ursina.
- Check headless imports and the desktop API from the checkout and an installed wheel.
- Document the Walk West dependency audit, proposed Panda3D API and migration experiments.
