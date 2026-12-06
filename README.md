<h1 align="center">PolyVela</h1>

<p align="center"><strong>Turn transparent textures into editable Polygon2D contours, right inside Godot.</strong></p>

<p align="center">
  <a href="https://github.com/yanjun11744/PolyVela/releases/tag/v0.5.0"><img alt="Release: 0.5.0 preview" src="https://img.shields.io/badge/release-0.5.0%20preview-5865F2?style=flat-square"></a>
  <img alt="Tested with Godot 4.7.2" src="https://img.shields.io/badge/tested%20with-Godot%204.7.2-478CBF?style=flat-square&amp;logo=godotengine&amp;logoColor=white">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-3DA639?style=flat-square"></a>
  <img alt="Languages: English and Chinese" src="https://img.shields.io/badge/languages-English%20%7C%20%E4%B8%AD%E6%96%87-6C757D?style=flat-square">
</p>

PolyVela is an editor plugin for selecting a texture component, generating a contour, checking its coverage, and applying the result with undo/redo. Use the compact dock for a quick pass, or open the visual workspace for finer control.

[简体中文](README.zh-CN.md) · [Releases](https://github.com/yanjun11744/PolyVela/releases) · [Report an issue](https://github.com/yanjun11744/PolyVela/issues)

> [!IMPORTANT]
> **Early preview · Godot 4.7.2**
>
> Scene writes are guarded, but full interactive validation across platforms and editor configurations is still in progress. Try PolyVela on a copy of your scene first.

## Highlights

- **From pixels to polygons** — isolate connected opaque components and generate a contour from the selected part of a texture atlas.
- **Choose your shape** — automatic, preserve-shape, uniform and adaptive sampling, with padding and vertex-spacing controls.
- **Preview before applying** — inspect the original and generated contours, vertices and validation results in a dedicated workspace.
- **Work from the dock** — set a texture and basic parameters, generate a preview and apply compatible results without opening the workspace.
- **Guarded scene edits** — coverage, foreign-component intrusion, geometry, stale preview and compatibility checks protect the write; changes integrate with Godot Undo/Redo.
- **Made for the editor** — Chinese and English interface, editable zoom, selection tools, and Godot trackpad gesture support.

## Screenshots

### Select a texture component

Choose a component from the thumbnail list in the PolyVela dock.

![PolyVela dock showing the component thumbnail list](docs/images/component-selection.png)

### Apply a contour

Generate and apply a contour directly from the dock.

![A generated contour applied to a Polygon2D in Godot](docs/images/contour-applied.png)

## Installation

1. Download the plugin ZIP from [Releases](https://github.com/yanjun11744/PolyVela/releases) and extract it into your Godot project. The resulting path should be `res://addons/polyvela/plugin.cfg`.
2. In Godot, open **Project → Project Settings → Plugins** and enable **PolyVela**.
3. Select a `Polygon2D` node to show the PolyVela dock.

> [!NOTE]
> Godot editor plugins are installed **per project**. This version was developed and tested with **Godot 4.7.2**; compatibility with other versions has not been established.

## Quick start

1. Select a `Polygon2D`. If it has no texture, choose one in the PolyVela dock; assigning the texture is undoable.
2. Set the generation mode, padding and target vertex spacing.
3. Click **Generate Preview**. If an existing polygon identifies a component, PolyVela attempts to match it automatically. For an empty polygon or an ambiguous match, select the desired component using its thumbnail in the dock or workspace.
4. Review the preview and apply it when validation permits. Use Godot Undo/Redo to revert or restore the change.

In the workspace, use the wheel to zoom and middle-drag or Space + drag to pan. The toolbar includes editable zoom, fit-to-texture, fit-to-selection, display options and language selection. Diagnostic information and exports are available from the workspace.

On the current development branch (not yet in v0.5.0), strict validation protects every other opaque region by default. For isolated noise, **More Options → Ignore small foreign regions** opts out of protecting regions below the minimum component area. The preview reports ignored regions, pixels and pixels inside the contour. Small regions can be real artwork: inspect the result before applying. Turn the option off or set the minimum area to 1 for strict validation.

The `dev` branch also has an experimental **Preview internal mesh** option under More Options. It shows triangles and internal vertices, with a spacing control and minimum-angle statistic. Mesh generation runs in the preview worker and applying a validated result writes the vertices, UVs and topology as one undoable action. Dense contour details can still produce small angles; inspect the warning and result before relying on it for deformation.

With mesh preview enabled, **Refine near skeleton joints** samples more densely within the chosen radius of the selected `Polygon2D`'s assigned `Skeleton2D`. Joint locations use the current editor pose, not the rest pose. A changed pose invalidates the preview. For a bound node, PolyVela automatically recalculates weights by distance to bone segments, supports up to four bones per vertex, and shows each bone's weights from blue (zero) to red (one). **Bone influence radius** limits the distance of influence; vertices outside every radius use the nearest bone and are counted in the preview. Apply updates the original node, or choose **Create New Polygon2D** to keep it unchanged; both actions support Undo. Test deformations and adjust weights manually: distance-based weights are not guaranteed to suit every rig. This experimental workflow supports default texture transforms and identity UV mapping only.

## Safety and current limits

- Applying to a skeleton-bound node replaces its weights with automatically generated weights; Undo restores the original geometry and weights. A detached node retains historical bone weights, which may no longer correspond to the new vertices.
- Custom UV mapping, invalid topology, incompatible texture transforms, animation dependencies and stale previews are conservatively rejected. Compatible existing topology can be replaced and restored with Undo. The checks do not cover every possible project setup.
- Contour deviation is estimated by bidirectional edge sampling and point-to-segment distances. The reported sampling bound is not a proof covering all floating-point errors.
- Pixel-center coverage does not guarantee every visual outcome at transparent edges or under texture filtering. Padding that reaches another component is rejected.
- The workspace has had focused editor testing; complete manual validation of scene switching, light themes and macOS trackpad behavior remains outstanding.

## Development and testing

Open this repository as a Godot project. The GBot test fixture is `tests/fixtures/gbot_fixture.tscn`.

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --editor --path . --quit
"$GODOT" --headless --path . --script res://tests/run_tests.gd
"$GODOT" --headless --path . --script res://tests/test_localized_ui.gd
"$GODOT" --headless --path . --script res://tests/test_apply_ui.gd
"$GODOT" --headless --path . --script res://tests/test_noise_policy.gd
"$GODOT" --headless --path . --script res://tests/test_interior_mesh.gd
"$GODOT" --headless --path . --script res://tests/test_bone_mesh.gd
"$GODOT" --headless --path . --script res://tests/test_bone_preview.gd
"$GODOT" --headless --path . --script res://tests/test_mesh_write.gd
"$GODOT" --headless --path . --script res://tests/test_skin_weights.gd
"$GODOT" --path . --resolution 128x128 --script res://tests/test_skin_render.gd
python3 tests/test_editor_quick.py
python3 tests/test_preview_protection.py
```

Set `GODOT` to your Godot executable when running the Python editor integration tests on another system. Test outputs are written under `tests/output/`.

For local development, a test project's `addons/polyvela` can be a relative symbolic link to this repository's plugin directory; preserve the existing copy before switching. Links depend on the relative locations of both projects, so use a ZIP containing actual files for distribution or independent project copies.

## License and credits

PolyVela is licensed under the [MIT License](LICENSE). The GBot fixture artwork by Andreas Esau has its own MIT attribution and source information in [GBOT_LICENSE.md](tests/fixtures/GBOT_LICENSE.md); it is not included in the plugin ZIP.
