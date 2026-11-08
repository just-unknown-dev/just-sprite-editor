// The studio's keys: pressed mid-stroke, after typing in a field, and the
// Mac's delete key.

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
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

void main() {
  testWidgets('Ctrl+Z mid-stroke takes the stroke back, and the rest of the '
      'drag draws nothing', (tester) async {
    final s = (await _pump(tester)).session!;
    // Something there already, saved: the cel the stroke goes into.
    await tester.tapAt(_pixel(tester, s, 0, 0));
    s.editor.markSaved();
    final gesture = await tester.startGesture(
      _pixel(tester, s, 1, 1),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(_pixel(tester, s, 5, 1));
    await _ctrl(tester, LogicalKeyboardKey.keyZ);
    await gesture.moveTo(_pixel(tester, s, 5, 6));
    await gesture.moveTo(_pixel(tester, s, 9, 9));
    await gesture.up();
    await tester.pump();
    final cel = s.document.cel(s.layer.id, s.frame.id)!;
    expect(cel.get(0, 0), s.primary.value);
    for (final (x, y) in [(1, 1), (5, 1), (5, 6), (9, 9)]) {
      expect(cel.get(x, y), 0, reason: '($x, $y)');
    }
    expect(s.editor.undoLabel, 'Pencil', reason: 'the first one');
    expect(s.editor.canRedo, isTrue, reason: 'the stroke, to redo');
    expect(s.isDirty, isFalse, reason: 'back where it was saved');
  });

  testWidgets('after typing in a field, a click on the canvas takes the '
      'keys back: Ctrl+Z undoes what it drew', (tester) async {
    final s = (await _pump(tester)).session!;
    final hex = find.byWidgetPredicate(
      (w) => w is TextField && w.style?.fontFamily == 'monospace',
    );
    await tester.tap(hex, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.enterText(hex, '#FF0000');
    await tester.pump();
    // The click that leaves the field draws a pixel, and hands the keys
    // back to the studio, not to the scope around it.
    await tester.tapAt(_pixel(tester, s, 2, 2), kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump();
    expect(s.primary.value, 0xFFFF0000, reason: 'the colour was kept');
    final cel = s.document.cel(s.layer.id, s.frame.id)!;
    // Drawn by the same press, before the field let go: in the colour the
    // studio had then.
    expect(cel.get(2, 2), isNot(0));
    await _ctrl(tester, LogicalKeyboardKey.keyZ);
    await tester.pump();
    // The stroke made the cel; undone, it is gone again.
    expect(
      s.document.cel(s.layer.id, s.frame.id)?.get(2, 2) ?? 0,
      0,
      reason: 'Ctrl+Z reached the studio',
    );
    expect(s.editor.canRedo, isTrue);
    // On a desktop a click outside a field leaves it.
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Backspace is not Delete, except on a Mac', (tester) async {
    final s = (await _pump(tester)).session!;
    await tester.tapAt(_pixel(tester, s, 2, 2));
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(s.document.cel(s.layer.id, s.frame.id)!.isBlank, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    expect(s.document.cel(s.layer.id, s.frame.id)!.isBlank, isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.tapAt(_pixel(tester, s, 2, 2));
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(s.document.cel(s.layer.id, s.frame.id)!.isBlank, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });
}
