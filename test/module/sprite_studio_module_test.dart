// The module that puts the studio and the animator in the game editor:
// what it offers for which files, where "New" makes a file, and what it
// hands the editor back.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_sprite_editor/editor.dart';
import 'package:just_sprite_editor/just_sprite_editor.dart';

void main() {
  test('the module offers the studio for sprites, and only sprites', () {
    final module = SpriteStudioModule();
    final workspace = module.workspaces.firstWhere(
      (w) => w.id == SpriteStudioModule.workspaceId,
    );
    expect(workspace.matchOf('assets/sprites/hero.jsprite'), greaterThan(0));
    expect(workspace.matchOf('assets/sprites/hero.PNG'), greaterThan(0));
    expect(workspace.matchOf('assets/scenes/level.json'), 0);

    final edit = module.assetActions.firstWhere(
      (a) => a.id == 'sprite_studio.edit',
    );
    expect(edit.appliesTo('assets/a.png', isDirectory: false), isTrue);
    expect(edit.appliesTo('assets/a.ASE', isDirectory: false), isTrue);
    expect(
      edit.appliesTo('assets/a.original.png', isDirectory: false),
      isFalse,
      reason: 'a kept original is not the sprite',
    );
    final create = module.assetActions.firstWhere(
      (a) => a.id == 'sprite_studio.new',
    );
    expect(create.appliesTo('assets/sprites', isDirectory: true), isTrue);
    expect(create.appliesTo('assets/audio', isDirectory: true), isFalse);

    final character = module.prefabs.last.build(
      Offset.zero,
      const Size(32, 32),
    );
    expect(character.map((c) => c.runtimeType.toString()), [
      'TransformComponent',
      'SpriteAnimationComponent',
      'AnimatorComponent',
    ]);
    expect(module, isA<EditorModule>());
  });

  test('the module opens animator graphs in their own workspace', () {
    final module = SpriteStudioModule();
    final byId = {for (final w in module.workspaces) w.id: w};
    final graph = byId[SpriteStudioModule.animatorWorkspaceId]!;
    final sprite = byId[SpriteStudioModule.workspaceId]!;
    const path = 'assets/sprites/hero.animator.json';
    expect(graph.matchOf(path), greaterThan(sprite.matchOf(path)));
    expect(
      module.assetActions
          .where((a) => a.appliesTo(path, isDirectory: false))
          .map((a) => a.id),
      ['sprite_studio.edit_animator'],
    );
  });

  group('New sprite and New animator graph', () {
    late SpriteStudioModule module;
    late EditorScope scope;
    setUp(() {
      module = SpriteStudioModule();
      scope = EditorScope(world: World()..initialize(), modules: [module]);
      addTearDown(scope.dispose);
    });

    AssetAction action(String id) =>
        module.assetActions.firstWhere((a) => a.id == id);

    test('are offered on the sprite folder and in it, not on a folder '
        'that only starts with its name', () {
      for (final id in ['sprite_studio.new', 'sprite_studio.new_animator']) {
        final a = action(id);
        expect(a.appliesTo('assets/sprites', isDirectory: true), isTrue);
        expect(
          a.appliesTo('assets/sprites/enemies', isDirectory: true),
          isTrue,
        );
        expect(
          a.appliesTo('assets/sprites_old', isDirectory: true),
          isFalse,
          reason: id,
        );
      }
    });

    testWidgets('make the new file in the folder they were chosen on', (
      tester,
    ) async {
      final reloaded = <String>[];
      final built = <Widget>[];
      Future<void> buildOpen() async {
        final open = scope.activeWorkspace.value!;
        await tester.pumpWidget(
          Builder(
            builder: (context) {
              built.add(
                open.definition.build(
                  context,
                  WorkspaceContext(
                    scope: scope,
                    path: open.path,
                    onClose: () {},
                    reloadAssets: reloaded.add,
                  ),
                ),
              );
              return const SizedBox();
            },
          ),
        );
      }

      action('sprite_studio.new').run(scope, 'assets/sprites/enemies');
      await buildOpen();
      final studio = built.last as SpriteStudio;
      expect(studio.path, isNull, reason: 'a new sprite');
      expect(studio.newSpriteFolder, 'assets/sprites/enemies');

      action('sprite_studio.new_animator').run(scope, 'assets/sprites/bosses');
      await buildOpen();
      final animator = built.last as AnimatorGraphEditor;
      expect(animator.path, isNull, reason: 'a new graph');
      expect(animator.newGraphFolder, 'assets/sprites/bosses');

      // From the toolbar: the module's own folder.
      scope.toolbarButtons
          .firstWhere((b) => b.id == 'sprite_studio.open')
          .onPressed(scope);
      await buildOpen();
      expect((built.last as SpriteStudio).newSpriteFolder, 'assets/sprites');

      // A file opens the file.
      action('sprite_studio.edit').run(scope, 'assets/sprites/hero.png');
      await buildOpen();
      expect((built.last as SpriteStudio).path, 'assets/sprites/hero.png');

      // What each tells the editor after a save: the atlas the level
      // shows, the graph its animators run.
      studio.onSaved!(const SavedSprite('a/h.jsprite', 'a/h.png', 'a/h.json'));
      animator.onSaved!('a/g.animator.json');
      expect(reloaded, ['a/h.json', 'a/g.animator.json']);
    });
  });

  test("the animator's live state is the state an entity running that "
      'graph is in: the selected one first', () {
    final module = SpriteStudioModule();
    final scope = EditorScope(world: World()..initialize(), modules: [module]);
    addTearDown(scope.dispose);
    final graph = module.workspaces.firstWhere(
      (w) => w.id == SpriteStudioModule.animatorWorkspaceId,
    );
    late AnimatorGraphEditor editor;
    // The builder needs no context of its own.
    final context = _FakeContext();
    editor =
        graph.build(context, WorkspaceContext(scope: scope, onClose: () {}))
            as AnimatorGraphEditor;
    expect(editor.liveState!('g.animator.json'), isNull, reason: 'none runs');

    Entity running(String path, String state) {
      final e = scope.world.createEntity(name: state);
      e.addComponent(AnimatorComponent(graphPath: path)..currentState = state);
      return e;
    }

    running('other.animator.json', 'idle');
    running('g.animator.json', 'run');
    final jumping = running('g.animator.json', 'jump');
    expect(editor.liveState!('g.animator.json'), 'run', reason: 'the first');
    scope.sceneState.selectedEntity.value = jumping;
    expect(editor.liveState!('g.animator.json'), 'jump', reason: 'selected');
  });
}

/// A [BuildContext] for a builder that never reads it.
class _FakeContext extends Fake implements BuildContext {}
