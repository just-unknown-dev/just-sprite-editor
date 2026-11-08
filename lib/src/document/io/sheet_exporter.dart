import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../argb.dart';
import '../int_rect.dart';
import '../pixel_buffer.dart';
import '../sheet_export_options.dart';
import '../sprite_document.dart';
import 'png_encoder.dart';

/// What an export produced: the sheet, and the JSON that describes it.
class SheetExport {
  /// An export of [sheet], described by [json].
  SheetExport(this.sheet, this.json);

  /// Every frame, laid out on one image.
  final PixelBuffer sheet;

  /// The atlas the engine reads: frames, tags as clips, and what the
  /// studio adds under `meta.just`.
  final Map<String, dynamic> json;

  /// [sheet] as a PNG file.
  Uint8List get pngBytes => PngEncoder.encode(sheet);

  /// [json] as the text of the atlas file.
  String get jsonText => const JsonEncoder.withIndent('  ').convert(json);
}

/// Turns a document into what the game loads: a sprite sheet PNG and the
/// atlas JSON beside it, in Aseprite's export format (hash frames,
/// `frameTags`, per-frame `duration`) — which the engine's atlas loader
/// already reads — plus a `meta.just` block for what that format cannot say:
/// which clips do not loop, and frame events.
abstract final class SheetExporter {
  /// The widest or tallest sheet [export] makes: past this a GPU will not
  /// take it as one texture, so the game could not show it.
  static const int maxSheetSize = 16384;

  /// Throws [ArgumentError] when the sheet would be bigger than
  /// [maxSheetSize] either way.
  static SheetExport export(
    SpriteDocument doc, {
    required String name,
    required String imageFile,
    SheetExportOptions options = const SheetExportOptions(),
  }) {
    final scale = options.scale < 1 ? 1 : options.scale;
    final pad = options.padding < 0 ? 0 : options.padding;
    final count = doc.frames.length;

    final images = <PixelBuffer>[];
    final sources = <IntRect>[];
    for (var i = 0; i < count; i++) {
      final flat = doc.flatten(i);
      var content = options.trim ? flat.contentBounds : flat.bounds;
      // A blank frame still needs a cell: one transparent pixel.
      if (content.isEmpty) content = const IntRect(0, 0, 1, 1);
      images.add(flat.copyRect(content));
      sources.add(content);
    }

    final cellW = images.fold(0, (m, i) => math.max(m, i.width));
    final cellH = images.fold(0, (m, i) => math.max(m, i.height));
    final (columns, rows) = _grid(options.layout, count);
    final size = (
      (pad + columns * (cellW + pad)) * scale,
      (pad + rows * (cellH + pad)) * scale,
    );
    if (size.$1 > maxSheetSize || size.$2 > maxSheetSize) {
      throw ArgumentError(_tooBig(size));
    }
    final sheet = PixelBuffer(
      pad + columns * (cellW + pad),
      pad + rows * (cellH + pad),
    );

    final frames = <String, dynamic>{};
    for (var i = 0; i < count; i++) {
      final x = pad + (i % columns) * (cellW + pad);
      final y = pad + (i ~/ columns) * (cellH + pad);
      sheet.paste(images[i], x, y);
      final src = sources[i];
      frames['$name $i'] = {
        'frame': _rect(x, y, images[i].width, images[i].height, scale),
        'rotated': false,
        'trimmed': options.trim && src != doc.bounds,
        'spriteSourceSize': _rect(
          src.left,
          src.top,
          src.width,
          src.height,
          scale,
        ),
        'sourceSize': {'w': doc.width * scale, 'h': doc.height * scale},
        'duration': doc.frames[i].durationMs,
      };
    }

    final out = scale == 1 ? sheet : sheet.scaledUp(scale);
    final noLoop = {
      for (final t in doc.tags)
        if (!t.loop) t.name: {'loop': false},
    };
    final events = {
      for (final t in doc.tags)
        if (t.events.isNotEmpty)
          t.name: [
            for (final e in t.events) {'time': e.timeMs / 1000, 'name': e.name},
          ],
    };

    return SheetExport(out, {
      'frames': frames,
      'meta': {
        // The engine picks its Aseprite parser by this word.
        'app': 'just_sprite_editor (aseprite-compatible)',
        'version': '1',
        'image': imageFile,
        'format': 'RGBA8888',
        'size': {'w': out.width, 'h': out.height},
        'scale': '$scale',
        'frameTags': [
          for (final t in doc.tags)
            {
              'name': t.name,
              'from': t.from,
              'to': t.to,
              'direction': t.direction.name,
              'color': '${Argb.toHex(t.color)}ff'.toLowerCase(),
            },
        ],
        if (noLoop.isNotEmpty || events.isNotEmpty)
          'just': {
            if (noLoop.isNotEmpty) 'clips': noLoop,
            if (events.isNotEmpty) 'events': events,
          },
      },
    });
  }

  static (int columns, int rows) _grid(SheetLayout layout, int count) {
    final columns = switch (layout) {
      SheetLayout.horizontal => count,
      SheetLayout.vertical => 1,
      SheetLayout.grid => math.max(1, math.sqrt(count).ceil()),
    };
    return (columns, (count / columns).ceil());
  }

  static String _tooBig((int, int) size) =>
      'The sheet would be ${size.$1} × ${size.$2}, more than a game can '
      'load ($maxSheetSize either way). Lay it out as a grid, or export it '
      'at a smaller scale.';

  static Map<String, int> _rect(int x, int y, int w, int h, int scale) => {
    'x': x * scale,
    'y': y * scale,
    'w': w * scale,
    'h': h * scale,
  };
}
