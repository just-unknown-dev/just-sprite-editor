# Changelog

## 0.2.0-beta.1

The package is cut by feature (`document`, `studio`, `animator`, `module`) with a layout guard test; the studio and the animator draw with `just_editor_core`'s kit instead of copies of it; and a round of fixes, chiefly a renamed animator state silently playing a missing clip.

Requires just_game_engine ^2.0.0, just_editor_core ^0.1.0, and — in `just_store.json` — just_game_engine_editor ^0.1.0.

### Breaking

- `GraphSelection` → `AnimatorGraphSelection`. A transition is selected by the states it joins: `AnimatorGraphSelection.transition(from, to)` (was `transition(int index)`), `AnimatorGraphSelection.of(transition)`; `transitionIn(graph)` gives its index, `isIn(graph)` whether it is still there. Its fields are `state`, `from` and `to` (was `transition`).
- `AnimatorGraphSession.g` is gone: use `graph.value`.
- `AnimatorGraphSession.clipNames()` is gone, and `readClipNames()` returns a `Future`. Clip names are in the new `clips` signal, which `refreshClips()` reads again — away from the UI thread — when the clip source's path, time or size changed.
- An atlas's clips are the ones the engine's own `AtlasParser` finds: an atlas whose `meta.app` is not Aseprite's offers no clips from `frameTags`, a tag over frames the atlas lacks is no clip, and a grid sheet's `clips` are read. A glTF animation named `""` is not offered.
- A 3-D model's clips are the ones the engine's `modelClipNamesOf` (just_graphics_engine, through `just_game_engine_3d.dart`) names, as a game loading the model names them: an animation that moves no node's translation, rotation or scale (only morph weights, or a node the model lacks) is no clip. `AnimatorGraphSession.modelClipNames`, the animator's copy of the loader's naming rule, is gone.
- Removed: `StudioTheme` and `StudioPalette` (the studio reads `EditorTheme`); `StudioHeader`, `StudioIconButton`, `FullScreenButton`, `PanelHeader` and `promptForText` (core's `WorkspaceHeader`, `EditorIconButton`, `EditorSectionHeader`, `showEditorPrompt`); `writeAtomically` (core's `ProjectFiles`); `Crc32` (use `just_deflate`'s `crc32`); `arrowBetween` (private); `kImportExtensions` and `kProjectExtension` (`SpriteStudioSession.fileExtensions`, `JspriteCodec.extension`).
- No longer exported: `StudioCanvas`, `StudioCanvasState`, `BackdropPainter`, `SpriteLibrary`, `SpriteAsset`, `pickSpriteFile`, `freeStem`, `safeFileName`, the panels (`ToolStrip`, `ToolOptionsBar`, `ColorPanel`, `LayersPanel`, `TimelinePanel`, `SpriteLibraryPanel`, `editTag`, `toolIcon`) and `DocumentCommand`, `CelPatchCommand`, `StructureCommand` — all `@internal` now.
- Source layout: `lib/src/studio/animator/` → `lib/src/animator/` (`animator_graph_editor.dart`, `animator_graph_session.dart`, `animator_graph_selection.dart`, and internal parts); `lib/editor.dart`'s module → `lib/src/module/`; `studio_session.dart` → `sprite_studio_session.dart`; `studio_tools.dart` → `tools/pixel_tools.dart` + `tools/studio_actions.dart`; `studio_library.dart` → `sprite_library.dart`; the panels → `studio/panels/`; `io/sheet_options.dart` → `sheet_export_options.dart`; `io/sheet_export.dart` → `io/sheet_exporter.dart` + `io/sheet_importer.dart`; `pixel_buffer.dart`, `raster.dart`, `document_editor.dart` and `sprite_document.dart` split into `int_rect.dart`, `argb.dart`, `selection_mask.dart`, `document_commands.dart` and `sprite_tag.dart`. The public libraries keep their names: `document.dart`, `just_sprite_editor.dart` and `editor.dart`, with `SpriteStudioModule`.
- The studio's and the animator's headers are core's: full screen is "Fill the editor" / "Back to a window", and the canvas size follows the file name. A new graph's name prompt takes letters, digits, `_` and `-` only, and Save is its button.

### Added

- `AnimatorGraphSession`: `clips`, `refreshClips()`, `clipProblems()` (a state playing a clip the source lacks — counted in the header's problems), `renameDuplicates()` (and a header button when names repeat), `changeParameterType()`, `setParameterDefault()`, `nonFiniteField()`, `whyNotWritable()`, `isReservedStateName()`, `entryNode`, `maxUndoSteps`.
- The parameters panel's **Starts at**: a parameter's default, a number or true/false.
- `SpriteStudioSession`: `fileExtensions`, `whyNotWritable()`; `changed(pixels:)`, so a stroke recomposites only the pixels it changed.
- `DocumentEditor.lastStepTooBigToUndo`.
- `test/library_layout_test.dart`: every file exported or internal, barrels only, the layers (`document` → `studio`, `animator` → `module`) with no loops, the document core plain Dart, and only the module naming the editor's module contract.
- `public_member_api_docs` is on, and every exported name is documented.

### Changed

- Both editors take their keys through core's `WorkspaceKeyScope`, ask about unsaved work with `mayLeaveUnsaved`, confirm with `showEditorConfirm`, name with `showEditorPrompt`, and save through `ProjectFiles` — whose writes retry on Windows while another program has the file open.
- They draw in `EditorTheme`: the module no longer copies the palette into a global on every build, so they follow the theme like the editor's own windows.
- "New sprite" and "New animator graph" save into the folder they were chosen on.
- Saves are one at a time: one asked for while another is being written waits, then writes what is there by then.
- The timeline builds again only the cells whose look a frame step changes; the animator reads clip sources off the UI thread, parsing them there too now that the engine's readers are synchronous (`AtlasParser.parse`, `modelClipNamesOf`), so only the names come back.
- Tests mirror `lib/src/` (`test/document/`, `test/studio/`, `test/animator/`, `test/module/`) and are named by subject; the review-round names (`…_hardening_test`, `…_guards_test`) are gone.
- Five files that were not formatted are; every file is.

### Fixed

- Renaming an animator state that played the clip of its own name — every state "Add a state for every clip" makes — kept it playing the clip of its *new* name, which the atlas does not have. The old name is now written into its clip.
- `Infinity`, `NaN` and `1e400` were taken by the animator's number fields, and from then on every save failed with an error naming no field. The fields refuse them, and a save names the field at fault.
- A package's sprite (`packages/<name>/…`) was opened from the project's folder rather than the package's, and a package graph in pub's shared cache was saved into the cache. Both now read from the package, say when it is read-only, and refuse to write there or outside the project.
- After typing in a field, a click on the canvas or graph left the keys with the scope around the workspace: Ctrl+Z, Delete and the tool keys did nothing until another click.
- In a file with two states (or parameters) of one name, an edit, a drag or a delete changed both: it reaches the first now.
- A state could be renamed `*`, which a saved transition reads as Any State; `*` and the canvas's Entry are refused as state names.
- Undo during a node drag took back the step before the drag; it takes back the drag now. A selected transition stays the one picked across an undo that brings back one before it.
- An Aseprite file with two tags of one name exported one clip; the second is renamed (`attack2`) and the import says so.
- Changing a parameter's type dropped its default.
- Slicing a very large sheet kept the whole sheet in memory for undo, past the budget: a step bigger than the budget is let go of, and the studio says undo stops there.
- Two `LayersPanel`s shared one opacity-drag start value.
- The clip-cache test depended on the wall clock.

### Removed

- The studio's own theme, header, buttons, dialogs, key handling and atomic write (see Breaking): `just_editor_core` provides them.

## 0.1.0-beta.1

The first release: a pixel-art sprite editor and an animator graph editor for `just_game_engine_editor`, and the document core under them.

- **Document core** (`package:just_sprite_editor/document.dart`, pure Dart, no widgets and no `dart:io`): `SpriteDocument` (layers, frames, canvas-sized cels, tags with direction, loop and events, palette, export options), `DocumentEditor` (undo as dirty-rectangle cel patches and structure snapshots, one stroke one step, saved-point tracking, a memory budget that counts what each step keeps alive), `Raster` (line, pixel-perfect paths, brushes, rectangle, ellipse, scanline fill, symmetry, replace colour) and `SelectionMask`.
- **Files**: `JspriteCodec` (the `.jsprite` project; cels deflated with `just_deflate`), `SheetExporter` (PNG + Aseprite-format JSON, with `meta.just` for clip loop flags and frame events — what `just_game_engine`'s atlas loader reads), `SheetImporter` (an image, or a sheet cut by grid), `AsepriteImporter` (`.ase` / `.aseprite`: layers, raw, compressed and linked cels, durations, tags, palette; RGBA, greyscale and indexed), `GifEncoder`, `PngEncoder`, and `Palettes` (presets; `.gpl`, JASC `.pal` and `.hex`).
- **Damaged files say so**: a `.jsprite`, `.aseprite` or image that is cut short, has a value of the wrong type, an id used twice, a cel outside the canvas or a size that is a lie is refused with a `FormatException` and a message, before anything big is made from it. The studio shows the message.
- **Sizes**: a sprite is at most 2048 × 2048, and the codec never writes one bigger. An image up to 8192 opens to be cut into frames, and is saved once it fits. A sheet larger than 16384 either way is not exported (the project still saves, and says why). The canvas keeps up with the pen up to about 512 × 512.
- **The studio** (`SpriteStudio`): a zoomable canvas with checkerboard, pixel grid, onion skins, selection outline, symmetry axes and brush preview; pencil, eraser, fill, colour picker, line, rectangle, ellipse, rectangular select and move, with brush size, pixel-perfect strokes, mirror drawing, filled shapes and contiguous fill; flip, rotate, delete, replace colour, crop, canvas size, and slice into frames (one undo step); an HSV + hex colour panel with the sprite's palette and presets; layers (visibility, lock, opacity, order, duplicate, merge down); a layers × frames timeline with per-frame duration, tags (direction, loop, events), playback per tag and onion skin; a list of the project's sprites and an Import… button; Aseprite-style shortcuts, with Cmd on macOS; undo and redo; trackpad pan and pinch.
- **Saving** writes the project and re-exports the sheet and atlas beside it, each file whole or not at all. The first save keeps what was there before as `name.original.png` and `name.original.json`. A new sprite is offered a name nothing has yet, and the studio asks before it writes over another sprite or an atlas it did not write.
- **The animator graph editor** (`AnimatorGraphEditor`): states as draggable nodes, transitions as arrows, Entry and Any State; an inspector for states (clip, speed, loop, a Timeline Player's `.timeline.json`, a blend tree over one or two number parameters) and transitions (conditions, exit time, blend time, priority); parameters with a binding dropdown; one state per clip of an atlas or a 3-D model (`.glb`, `.gltf`) in a click; validation warnings; undo; the live state of a running game lit on the graph. It edits animator graph format 2.
- **`SpriteStudioModule`** (`package:just_sprite_editor/editor.dart`): both editors as workspaces of `just_game_engine_editor` (through `just_editor_core`'s module contract), asset actions, a toolbar button and two prefabs, *Animated sprite* and *Animated character*. Installed from the Asset Store, it registers itself.
- Every library of the package is design-time only; a game needs none of it, since the engine plays what the studio saves.
