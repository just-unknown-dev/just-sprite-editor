import 'package:flutter/material.dart';
import 'package:just_editor_core/just_editor_core.dart';

import '../studio/studio.dart';
import 'sprite_asset_actions.dart';
import 'sprite_prefabs.dart';

/// Adds the Sprite Studio to the editor: a workspace that opens images and
/// `.jsprite` projects, "Edit" and "New sprite" in the Assets dock, a
/// toolbar button, and the "Animated sprite" and "Animated character"
/// prefabs for the Level Designer. The graph an animated character's
/// `AnimatorComponent` runs is edited in the Animator
/// (`just_animator_editor`).
///
/// Installed from the Asset Store it is registered for you (through the
/// generated `lib/editor/store_modules.g.dart`). In a project without the
/// store, hand it to the editor yourself:
///
/// ```dart
/// JustGameEditorPlugin.register(
///   engine: engine,
///   modules: [PlatformerModule(), SpriteStudioModule()],
/// );
/// ```
///
/// The workspace draws in the editor's theme (`EditorTheme`), so it
/// follows the accent the user picks like the editor's own windows.
class SpriteStudioModule extends EditorModule {
  /// The module, with new sprites made in [spriteFolder] unless "New
  /// sprite" was chosen on another folder.
  SpriteStudioModule({this.spriteFolder = 'assets/sprites'});

  /// Where new sprites are saved when no folder was chosen: from the
  /// toolbar, or with the studio's own New.
  final String spriteFolder;

  /// The Sprite Studio's workspace.
  static const String workspaceId = 'sprite_studio';

  @override
  String get id => 'just.sprite_studio';

  @override
  String get name => 'Sprite Studio';

  @override
  List<WorkspaceDefinition> get workspaces => [
    WorkspaceDefinition(
      id: workspaceId,
      label: 'Sprite Studio',
      icon: Icons.brush,
      fileExtensions: SpriteStudioSession.fileExtensions,
      build: (context, workspace) {
        final target = workspaceTarget(workspace.path);
        return SpriteStudio(
          path: target.file,
          newSpriteFolder: target.folder ?? spriteFolder,
          onClose: workspace.onClose,
          // The level shows the new sheet the moment it is saved.
          onSaved: (saved) => workspace.reloadAssets?.call(saved.atlasPath),
          fullScreen: workspace.fullScreen,
          onToggleFullScreen: workspace.onToggleFullScreen,
          setCloseGuard: workspace.setCloseGuard,
        );
      },
    ),
  ];

  @override
  List<AssetAction> get assetActions =>
      spriteAssetActions(spriteFolder: spriteFolder, studio: workspaceId);

  @override
  List<ToolbarButton> get toolbarButtons => [
    ToolbarButton(
      id: 'sprite_studio.open',
      icon: Icons.brush,
      tooltip: 'Sprite Studio: draw and animate sprites',
      onPressed: (scope) => scope.openWorkspace(workspaceId),
    ),
  ];

  @override
  List<PrefabCategory> get prefabCategories => const [spritePrefabCategory];

  @override
  List<PrefabDefinition> get prefabs => spritePrefabs;
}
