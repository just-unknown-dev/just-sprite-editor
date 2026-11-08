import 'package:meta/meta.dart' show internal;

import 'int_rect.dart';
import 'pixel_buffer.dart';
import 'sprite_document.dart';

/// One undoable step.
@internal
abstract class DocumentCommand {
  String get label;
  void redo(SpriteDocument doc);
  void undo(SpriteDocument doc);

  /// Rough bytes held, so the stack can stay within a budget.
  int get weight;
}

/// A change to the pixels of one cel: the touched rectangle, before and
/// after. A stroke across a 256² canvas that touched a 9×9 corner keeps 162
/// pixels, not two canvases.
@internal
class CelPatchCommand extends DocumentCommand {
  CelPatchCommand({
    required this.label,
    required this.layerId,
    required this.frameId,
    required this.rect,
    required this.before,
    required this.after,
    required this.createdCel,
  });

  @override
  final String label;
  final int layerId;
  final int frameId;
  final IntRect rect;
  final PixelBuffer before;
  final PixelBuffer after;

  /// The cel did not exist before this; undoing removes it again.
  final bool createdCel;

  @override
  int get weight => (before.pixels.length + after.pixels.length) * 4;

  @override
  void redo(SpriteDocument doc) {
    doc.ensureCel(layerId, frameId).paste(after, rect.left, rect.top);
    doc.touch();
  }

  @override
  void undo(SpriteDocument doc) {
    if (createdCel) {
      doc.setCel(layerId, frameId, null);
      return;
    }
    doc.ensureCel(layerId, frameId).paste(before, rect.left, rect.top);
    doc.touch();
  }
}

/// A change to the document's shape — layers, frames, tags, palette, canvas
/// size — kept as the structure before and after.
@internal
class StructureCommand extends DocumentCommand {
  StructureCommand(this.label, this.before, this.after)
    : weight = 1024 + _ownedBytes(before, after);

  @override
  final String label;
  final DocumentStructure before;
  final DocumentStructure after;

  /// Structures share cel buffers with the document; what counts is the
  /// buffers only [before] holds — the cels of a deleted layer, the
  /// canvas before a resize — which nothing else keeps alive.
  @override
  final int weight;

  static int _ownedBytes(DocumentStructure before, DocumentStructure after) {
    final kept = Set<PixelBuffer>.identity()..addAll(after.cels.values);
    var bytes = 0;
    for (final c in before.cels.values) {
      if (!kept.contains(c)) bytes += c.pixels.length * 4;
    }
    return bytes;
  }

  @override
  void redo(SpriteDocument doc) => doc.restore(after);

  @override
  void undo(SpriteDocument doc) => doc.restore(before);
}
