import '../../document/document.dart';
import '../sprite_studio_session.dart';

// Edits that are not gestures: the Edit menu.
/// The studio's commands on the selection or the cel: flip, rotate,
/// delete, replace a colour, select all, crop.
abstract final class StudioActions {
  /// Clears the selection's pixels (or the whole cel) on the active layer.
  static void deletePixels(SpriteStudioSession s) {
    final stroke = s.beginStroke('Delete');
    if (stroke == null) return;
    final mask = s.selection.value;
    if (mask == null) {
      stroke.buffer.clear();
    } else {
      mask.clearIn(stroke.buffer);
    }
    stroke.commit();
    s.changed();
  }

  /// Flips the selected pixels, or the active cel.
  static void flip(SpriteStudioSession s, {required bool horizontal}) {
    final stroke = s.beginStroke(
      horizontal ? 'Flip horizontal' : 'Flip vertical',
    );
    if (stroke == null) return;
    final doc = s.document;
    final mask =
        s.selection.value ??
        SelectionMask.rect(doc.width, doc.height, doc.bounds);
    final at = mask.bounds;
    final lifted = mask.lift(stroke.original);
    mask.clearIn(stroke.buffer);
    stroke.buffer.composite(
      horizontal ? lifted.flippedHorizontally() : lifted.flippedVertically(),
      at.left,
      at.top,
    );
    stroke.commit();
    s.changed();
  }

  /// A quarter turn of the selected pixels (or the cel) about their middle.
  static void rotate(SpriteStudioSession s, {bool clockwise = true}) {
    final stroke = s.beginStroke('Rotate 90°');
    if (stroke == null) return;
    final doc = s.document;
    final mask =
        s.selection.value ??
        SelectionMask.rect(doc.width, doc.height, doc.bounds);
    final at = mask.bounds;
    final turned = mask.lift(stroke.original).rotated90(clockwise: clockwise);
    mask.clearIn(stroke.buffer);
    final x = at.left + (at.width - turned.width) ~/ 2;
    final y = at.top + (at.height - turned.height) ~/ 2;
    stroke.buffer.composite(turned, x, y);
    stroke.commit();
    if (s.selection.value != null) {
      s.selection.value = SelectionMask.rect(
        doc.width,
        doc.height,
        IntRect.fromLTWH(x, y, turned.width, turned.height),
      );
    }
    s.changed();
  }

  /// Every pixel of the primary colour on the active cel becomes the
  /// secondary one.
  static void replaceColor(SpriteStudioSession s) {
    final stroke = s.beginStroke('Replace colour');
    if (stroke == null) return;
    final n = Raster.replaceColor(
      stroke.buffer,
      s.primary.value,
      s.secondary.value,
      mask: s.selection.value,
    );
    stroke.commit();
    s
      ..changed()
      ..say(n == 0 ? 'No pixels of that colour here.' : 'Replaced $n pixels.');
  }

  /// Selects the whole canvas.
  static void selectAll(SpriteStudioSession s) {
    final doc = s.document;
    s.selection.value = SelectionMask.rect(doc.width, doc.height, doc.bounds);
  }

  /// Cuts the canvas down to the selection; says so when there is none.
  static void cropToSelection(SpriteStudioSession s) {
    final mask = s.selection.value;
    if (mask == null || mask.isEmpty) {
      return s.say('Select an area to crop to.');
    }
    final to = mask.bounds;
    s
      ..selection.value = null
      ..structural('Crop', (d) => d.cropTo(to));
  }
}
