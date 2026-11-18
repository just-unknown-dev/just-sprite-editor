// The module that puts the studio in the game editor:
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

  test('animator graphs are left to the Animator (just_animator_editor)', () {
    final module = SpriteStudioModule();
    const path = 'assets/animators/hero.animator.json';
    expect(module.workspaces.map((w) => w.matchOf(path)), everyElement(0));
    expect(
      module.assetActions.where((a) => a.appliesTo(path, isDirectory: false)),
      isEmpty,
    );
  });

  group('New sprite', () {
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
      final a = action('sprite_studio.new');
      expect(a.appliesTo('assets/sprites', isDirectory: true), isTrue);
      expect(a.appliesTo('assets/sprites/enemies', isDirectory: true), isTrue);
      expect(a.appliesTo('assets/sprites_old', isDirectory: true), isFalse);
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

      // What it tells the editor after a save: the atlas the level shows.
      studio.onSaved!(const SavedSprite('a/h.jsprite', 'a/h.png', 'a/h.json'));
      expect(reloaded, ['a/h.json']);
    });
  });
}
