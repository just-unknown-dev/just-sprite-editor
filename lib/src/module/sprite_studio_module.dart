import 'package:flutter/material.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_game_engine/just_game_engine.dart' as jge;

import '../animator/animator.dart';
import '../studio/studio.dart';
import 'sprite_asset_actions.dart';
import 'sprite_prefabs.dart';

/// Adds the Sprite Studio to the editor: a workspace that opens images and
/// `.jsprite` projects, another for `.animator.json` state machines, "Edit"
/// and "New sprite" in the Assets dock, a toolbar button, and the
/// "Animated sprite" and "Animated character" prefabs for the Level
/// Designer.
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
/// Both workspaces draw in the editor's theme (`EditorTheme`), so they
/// follow the accent the user picks like the editor's own windows.
class SpriteStudioModule extends EditorModule {
  /// The module, with new sprites and animator graphs made in
  /// [spriteFolder] unless "New sprite" was chosen on another folder.
  SpriteStudioModule({this.spriteFolder = 'assets/sprites'});

  /// Where new sprites and animator graphs are saved when no folder was
  /// chosen: from the toolbar, or with the studio's own New.
  final String spriteFolder;

  /// The Sprite Studio's workspace.
  static const String workspaceId = 'sprite_studio';

  /// The Animator's workspace.
  static const String animatorWorkspaceId = 'animator_graph';

  /// The state some entity in [scope]'s world is in for the graph at
  /// [graphPath]: the selected entity if it runs that graph, else the first
  /// that does.
  static String? _liveState(EditorScope scope, String graphPath) {
    String? of(jge.Entity? e) {
      final animator = e?.getComponent<jge.AnimatorComponent>();
      if (animator == null || animator.graphPath.trim() != graphPath) {
        return null;
      }
      return animator.currentState.isEmpty ? null : animator.currentState;
    }

    final selected = of(scope.sceneState.selectedEntity.value);
    if (selected != null) return selected;
    for (final e in scope.world.query([jge.AnimatorComponent])) {
      final state = of(e);
      if (state != null) return state;
    }
    return null;
  }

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
    WorkspaceDefinition(
      id: animatorWorkspaceId,
      label: 'Animator',
      icon: Icons.account_tree_outlined,
      order: 110,
      fileExtensions: const [AnimatorGraphSession.extension],
      build: (context, workspace) {
        final target = workspaceTarget(workspace.path);
        return AnimatorGraphEditor(
          path: target.file,
          newGraphFolder: target.folder ?? spriteFolder,
          onClose: workspace.onClose,
          // Animators running this graph start over with the new one.
          onSaved: (path) => workspace.reloadAssets?.call(path),
          liveState: (path) => _liveState(workspace.scope, path),
          bindings: workspace.scope.context.animatorBindings,
          fullScreen: workspace.fullScreen,
          onToggleFullScreen: workspace.onToggleFullScreen,
          setCloseGuard: workspace.setCloseGuard,
        );
      },
    ),
  ];

  @override
  List<AssetAction> get assetActions => spriteAssetActions(
    spriteFolder: spriteFolder,
    studio: workspaceId,
    animator: animatorWorkspaceId,
  );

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
