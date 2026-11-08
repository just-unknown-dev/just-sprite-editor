import '../int_rect.dart';
import '../pixel_buffer.dart';
import '../sheet_export_options.dart';
import '../sprite_document.dart';

/// Brings existing art in.
abstract final class SheetImporter {
  /// One image as a one-frame sprite, exported without padding: saved
  /// untouched, the sheet is the same picture at the same size, so
  /// whatever else uses that PNG — a tile map, a background — still lines
  /// up.
  ///
  /// Throws [FormatException] for an image larger than
  /// [SpriteDocument.maxImportSize] either way. One larger than
  /// [SpriteDocument.maxSize] opens, but must be cut into frames (or
  /// cropped) before it can be saved.
  static SpriteDocument fromImage(PixelBuffer image) {
    checkImportSize(image.width, image.height);
    final doc = SpriteDocument.blank(image.width, image.height)
      ..exportOptions = const SheetExportOptions();
    doc.setCel(doc.layers.first.id, doc.frames.first.id, image.copy());
    doc.revision = 0;
    return doc;
  }

  /// Throws [FormatException] when an image of [width] × [height] is too
  /// big to open ([SpriteDocument.maxImportSize]), or empty.
  static void checkImportSize(int width, int height) {
    const most = SpriteDocument.maxImportSize;
    if (width < 1 || height < 1) {
      throw const FormatException('The image is empty.');
    }
    if (width > most || height > most) {
      throw FormatException(
        'The image is $width × $height; the studio opens images up to '
        '$most × $most.',
      );
    }
  }

  /// A sheet cut into frames of [frameWidth] × [frameHeight], reading rows
  /// left to right. [margin] is the border around the sheet and [spacing]
  /// the gap between cells. Cells with nothing in them are skipped when
  /// [skipBlank] — a sheet's last row is rarely full.
  static SpriteDocument fromSheet(
    PixelBuffer sheet, {
    required int frameWidth,
    required int frameHeight,
    int margin = 0,
    int spacing = 0,
    int durationMs = 100,
    bool skipBlank = true,
  }) {
    if (frameWidth <= 0 || frameHeight <= 0) {
      throw ArgumentError('A frame must be at least 1 × 1.');
    }
    if (margin < 0 || spacing < 0) {
      throw ArgumentError('Margin and spacing cannot be negative.');
    }
    if (frameWidth > SpriteDocument.maxSize ||
        frameHeight > SpriteDocument.maxSize) {
      throw ArgumentError(
        'A frame can be at most ${SpriteDocument.maxSize} × '
        '${SpriteDocument.maxSize}.',
      );
    }
    final doc = SpriteDocument(width: frameWidth, height: frameHeight);
    final layer = doc.addLayer(name: 'Layer 1');
    for (
      var y = margin;
      y + frameHeight <= sheet.height - margin;
      y += frameHeight + spacing
    ) {
      for (
        var x = margin;
        x + frameWidth <= sheet.width - margin;
        x += frameWidth + spacing
      ) {
        final cell = sheet.copyRect(
          IntRect.fromLTWH(x, y, frameWidth, frameHeight),
        );
        if (skipBlank && cell.isBlank) continue;
        final frame = doc.addFrame(durationMs: durationMs);
        doc.setCel(layer.id, frame.id, cell);
      }
    }
    if (doc.frames.isEmpty) doc.addFrame(durationMs: durationMs);
    doc.revision = 0;
    return doc;
  }
}
