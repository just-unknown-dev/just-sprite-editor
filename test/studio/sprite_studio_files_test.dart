// The studio on screen with the files it writes: a new sprite is
// offered a free name, and an import that does not happen leaves
// nothing behind.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_sprite_editor/just_sprite_editor.dart';
import 'package:just_sprite_editor/src/studio/studio_canvas.dart';

Future<SpriteStudioState> _pump(
  WidgetTester tester, {
  String? root,
  Future<String?> Function()? pickFile,
}) async {
  tester.view
    ..physicalSize = const Size(1400, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<SpriteStudioState>();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SpriteStudio(key: key, root: root, pickFile: pickFile),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return key.currentState!;
}

/// Lets work off the test's clock — files, other isolates, images being
/// made — finish, and the frames it asks for, until [until] holds.
Future<void> _settle(WidgetTester tester, {bool Function()? until}) async {
  for (var i = 0; i < 100 && !(until?.call() ?? false); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Offset _pixel(WidgetTester tester, SpriteStudioSession s, int x, int y) {
  final box = tester.getRect(find.byType(StudioCanvas));
  final z = s.zoom.value;
  final origin =
      box.topLeft +
      Offset(
        (box.width - s.document.width * z) / 2,
        (box.height - s.document.height * z) / 2,
      ) +
      s.pan.value;
  return origin + Offset((x + 0.5) * z, (y + 0.5) * z);
}

Future<void> _ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
}

Directory _project() {
  final dir = Directory.systemTemp.createTempSync('studio_guards');
  Directory('${dir.path}/assets/sprites').createSync(recursive: true);
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

void main() {
  testWidgets('a new sprite is offered a free name, and asks before it '
      'replaces another', (tester) async {
    final dir = _project();
    final root = dir.path.replaceAll(r'\', '/');
    final taken = File('$root/assets/sprites/sprite.jsprite')
      ..writeAsStringSync('the first one');
    final studio = await _pump(tester, root: root);
    final s = studio.session!;

    await tester.tapAt(_pixel(tester, s, 2, 2));
    await _ctrl(tester, LogicalKeyboardKey.keyS);
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(field).controller!.text,
      'sprite_2',
      reason: 'the name offered is one no sprite has',
    );

    await tester.enterText(field, 'sprite');
    await tester.tap(find.text('Save'));
    await _settle(
      tester,
      until: () => find.text('Replace sprite.jsprite?').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('Replace sprite.jsprite?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(taken.readAsStringSync(), 'the first one');
    expect(s.path, isNull, reason: 'still not saved');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('an import that does not happen leaves nothing behind', (
    tester,
  ) async {
    final dir = _project();
    final root = dir.path.replaceAll(r'\', '/');
    final outside = Directory.systemTemp.createTempSync('outside');
    addTearDown(() => outside.deleteSync(recursive: true));
    File('${outside.path}/coin.png').writeAsBytesSync([1, 2, 3]);
    File(
      '${outside.path}/broken.aseprite',
    ).writeAsBytesSync(List.filled(300, 7));
    var picked = '${outside.path}/coin.png';
    final studio = await _pump(
      tester,
      root: root,
      pickFile: () async => picked,
    );
    final s = studio.session!;
    await tester.tapAt(_pixel(tester, s, 1, 1));
    expect(s.isDirty, isTrue);

    // "Save changes?" — Cancel: what is open stays, unsaved, and the copy
    // that was to be opened goes again.
    await tester.tap(find.text('Import…'));
    await _settle(
      tester,
      until: () => find.textContaining('Save changes').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(studio.session, same(s));
    expect(s.isDirty, isTrue);
    expect(s.path, isNull);
    expect(File('$root/assets/sprites/coin.png').existsSync(), isFalse);
    expect(find.textContaining('Imported'), findsNothing);

    // A file that will not open says why, over the sprite still open.
    picked = '${outside.path}/broken.aseprite';
    await tester.tap(find.text('Import…'));
    await _settle(
      tester,
      until: () => find.textContaining('Save changes').evaluate().isNotEmpty,
    );
    await tester.tap(find.text("Don't save"));
    await _settle(
      tester,
      until: () => find.textContaining('Could not open').evaluate().isNotEmpty,
    );
    expect(
      find.textContaining('Could not open broken.aseprite'),
      findsOneWidget,
    );
    expect(studio.session, same(s));
    expect(File('$root/assets/sprites/broken.aseprite').existsSync(), isFalse);
    await tester.pump(const Duration(seconds: 3));
  });
}
