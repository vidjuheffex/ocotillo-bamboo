# Ocotillo Bamboo

**Built on Bamboo. Powered by Panda.**

Build a mesh once and place it under any number of Panda3D parents.
Bamboo provides Scheme procedures for static geometry, transforms,
render state and explicit cleanup. Open a window or reuse an existing Panda host.

![Bamboo stalks assembled from shared geometry](assets/bamboo.png)

## Using Bamboo

- [Application, camera and keyboard](application.md) covers the frame loop, input and host ownership.
- [The Last Beacon](menu.md) takes a playable game from its title screen through three crossings and a victory screen.
- [Screen navigation and world labels](navigation.md) connects a game to menus and places prompts above objects on [Bell Island](menu.md#bell-island).
- [Layout and presentation](layout.md) builds interactive interfaces and a playable packing puzzle.
- [Embertrail](layout.md#embertrail) combines a responsive character sheet with live equipment comparisons.
- [Atlas workbench](widgets.md#atlas-workbench-prototype) shows a virtual material library with a detachable native inspector.
- [Theme playground](themes.md) applies four themes to one interactive mixer.
- [Widget gallery and Cirrus](widgets.md#run-the-demos) show the interactive component explorer and a custom weather dashboard.
- [Interaction and focus groups](controls.md) demonstrates a live settings menu and theme changes.
- [Actions and rebinding](actions.md) covers contexts, controller input and saved controls.
- [Audio mixer](audio.md) connects reactive volume, fades and spatial sounds to scene-owned voices.
- [Scene transitions](transitions.md) prepares a destination in the background and switches scenes under a fade.
- [Shared resources](resources.md) covers asset lifetimes, prefetch, reload and memory budgets.
- [Live Scheme REPL](repl.md) covers the terminal, CLI, in-game consoles and [hot reload](repl.md#hot-reload).
- [Geometry and scenes](geometry.md) walks through a triangle, shared placements and disposal.
- [Materials, textures and shaders](rendering.md) shows how to shade a model and replace a program safely.
- [Riverbank showcase](showcase.md) runs a private copy of Walk West terrain with a live Scheme prompt.
- [Profiling with PStats](profiling.md) shows where a frame spends its time.
- [Mesh and frame benchmarks](benchmarks.md) cover mesh comparisons with direct Panda uploads and Bamboo frame timings.
- [Testing and releases](development.md) describes package discovery and local checks.

## Design and direction

The [architecture](architecture.md) explains how Bamboo works with Panda3D.
See [how Walk West uses Bamboo](audit.md) and the
[integration checks](migration.md) for an example from a running game.
