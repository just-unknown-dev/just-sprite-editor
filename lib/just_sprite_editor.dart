/// A pixel-art sprite editor.
///
/// This library is the document core and the Sprite Studio —
/// design time only, like every library of this package: the widgets read
/// and write project files with `dart:io`, use `file_selector` for the
/// Open dialog and `just_editor_core` for the editor's look, keys and
/// project files, and the store keeps the whole package out of a game's
/// release build. A game needs nothing from here: the engine plays what
/// the studio saves. The module that plugs it into
/// `just_game_engine_editor` is `package:just_sprite_editor/editor.dart`.
/// The animator graphs a sprite's clips are chosen by are edited in the
/// Animator, `just_animator_editor`.
library;

export 'document.dart';
export 'src/studio/studio.dart';
