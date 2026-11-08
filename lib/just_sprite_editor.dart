/// A pixel-art sprite editor and animator.
///
/// This library is the document core, the Sprite Studio and the Animator —
/// design time only, like every library of this package: the widgets read
/// and write project files with `dart:io`, use `file_selector` for the
/// Open dialog and `just_editor_core` for the editor's look, keys and
/// project files, and the store keeps the whole package out of a game's
/// release build. A game needs nothing from here: the engine plays what
/// the studio saves. The module that plugs both into
/// `just_game_engine_editor` is `package:just_sprite_editor/editor.dart`.
library;

export 'document.dart';
export 'src/animator/animator.dart';
export 'src/studio/studio.dart';
