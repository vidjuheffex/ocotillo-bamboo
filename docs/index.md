# Ocotillo Bamboo

Build a mesh once and place it under any number of Panda3D parents.
Bamboo provides Scheme procedures for static geometry, transforms,
render state and explicit cleanup. Open a window or reuse an existing Panda host.

![Bamboo stalks assembled from shared geometry](assets/bamboo.png)

## Try the first implementation

- [Application, camera and keyboard](application.md) covers the frame loop, input and host ownership.
- [Geometry and scenes](geometry.md) walks through a triangle, shared placements and disposal.
- [Materials, textures and shaders](rendering.md) shows how to shade a model and replace a program safely.
- [Riverbank showcase](showcase.md) runs a private copy of Walk West terrain with a live Scheme prompt.
- [Profiling with PStats](profiling.md) shows where a frame spends its time.
- [Mesh and frame benchmarks](benchmarks.md) cover paired mesh comparisons with Ursina and Bamboo frame timings.
- [Testing and releases](development.md) describes package discovery and local checks.

## Design and direction

The [architecture](architecture.md) separates the current API from planned
application services. The [Walk West audit](audit.md) and [migration plan](migration.md)
describe the first intended consumer. Bamboo runs independently of the game.
