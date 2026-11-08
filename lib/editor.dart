/// Plugs the Sprite Studio into `just_game_engine_editor`.
///
/// Design-time only, as is every library of this package: a game imports
/// none of them — the engine plays the sheets, atlases and animator graphs
/// the studio saves — so nothing of the editor reaches a release build.
/// Installed from the Asset Store, the module ([SpriteStudioModule])
/// registers itself.
library;

export 'src/module/module.dart';
