// The document editor's undo budget: what it keeps, and what it lets go.

import 'package:flutter_test/flutter_test.dart';
import 'package:just_sprite_editor/document.dart';

void main() {
  group('a step bigger than the whole budget', () {
    late DocumentEditor editor;
    setUp(() {
      // 64 × 64 pixels are 16 KB a copy; the budget is 8 KB.
      editor = DocumentEditor(SpriteDocument.blank(64, 64), maxBytes: 8 << 10);
      // A cel to resize: a pixel drawn, one small step.
      final doc = editor.document;
      editor.beginStroke('Pencil', doc.layers.first.id, doc.frames.first.id)!
        ..buffer.set(0, 0, 0xFF000000)
        ..commit();
    });

    test('is done, but not kept: it, and all before it, cannot be undone', () {
      editor.structural('Rename', (d) => d.layers.first.name = 'Ink');
      expect(editor.canUndo, isTrue);
      expect(editor.lastStepTooBigToUndo, isFalse);

      editor.structural(
        'Canvas size',
        (d) => d.resizeCanvas(128, 128, dx: 0, dy: 0),
      );
      expect(editor.document.width, 128, reason: 'done');
      expect(editor.lastStepTooBigToUndo, isTrue);
      expect(editor.canUndo, isFalse, reason: 'its memory is let go of');
      expect(editor.isDirty, isTrue);

      // The next small step is kept again.
      editor.structural('Rename', (d) => d.layers.first.name = 'Line');
      expect(editor.lastStepTooBigToUndo, isFalse);
      expect(editor.canUndo, isTrue);
      expect(editor.undo(), isTrue);
      expect(editor.document.width, 128, reason: 'undo stops there');
    });
  });

  test('steps within the budget are all kept', () {
    final editor = DocumentEditor(SpriteDocument.blank(8, 8));
    for (var i = 0; i < 5; i++) {
      editor.structural('Rename', (d) => d.layers.first.name = 'L$i');
    }
    expect(editor.lastStepTooBigToUndo, isFalse);
    var undone = 0;
    while (editor.undo()) {
      undone++;
    }
    expect(undone, 5);
  });
}
