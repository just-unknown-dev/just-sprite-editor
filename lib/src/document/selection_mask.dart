import 'dart:typed_data';

import 'argb.dart';
import 'int_rect.dart';
import 'pixel_buffer.dart';

/// Which pixels of the canvas are selected.
class SelectionMask {
  /// An empty selection of a [width] × [height] canvas.
  SelectionMask(this.width, this.height) : _bits = Uint8List(width * height);

  /// A rectangle, clipped to the canvas.
  factory SelectionMask.rect(int width, int height, IntRect rect) {
    final mask = SelectionMask(width, height);
    final r = rect.intersect(IntRect(0, 0, width, height));
    for (var y = r.top; y < r.bottom; y++) {
      mask._bits.fillRange(y * width + r.left, y * width + r.right, 1);
    }
    return mask;
  }

  /// The canvas width it selects in.
  final int width;

  /// The canvas height it selects in.
  final int height;
  final Uint8List _bits;

  /// Whether pixel ([x], [y]) is selected.
  bool contains(int x, int y) =>
      x >= 0 && y >= 0 && x < width && y < height && _bits[y * width + x] != 0;

  /// Selects pixel ([x], [y]), or not, by [selected].
  void set(int x, int y, bool selected) {
    if (x >= 0 && y >= 0 && x < width && y < height) {
      _bits[y * width + x] = selected ? 1 : 0;
      _bounds = null;
      _outline = null;
    }
  }

  /// Whether nothing is selected.
  bool get isEmpty => bounds.isEmpty;

  /// The smallest rectangle holding every selected pixel; worked out once
  /// until the mask changes.
  IntRect get bounds => _bounds ??= _findBounds();
  IntRect? _bounds;

  IntRect _findBounds() {
    var minX = width, minY = height, maxX = -1, maxY = -1;
    for (var y = 0; y < height; y++) {
      final row = y * width;
      for (var x = 0; x < width; x++) {
        if (_bits[row + x] == 0) continue;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
    return maxX < 0 ? IntRect.empty : IntRect(minX, minY, maxX + 1, maxY + 1);
  }

  /// The selection's edge, in canvas pixels: every unit segment where a
  /// selected pixel meets one that is not, with the segments of one row or
  /// column joined into runs. `(x0, y0, x1, y1)` each. Worked out once
  /// until the mask changes — a view draws it scaled, every frame.
  List<(int, int, int, int)> get outline => _outline ??= _findOutline();
  List<(int, int, int, int)>? _outline;

  List<(int, int, int, int)> _findOutline() {
    final b = bounds;
    final out = <(int, int, int, int)>[];
    // Horizontal edges: along each line y between rows y-1 and y.
    for (var y = b.top; y <= b.bottom; y++) {
      var start = -1;
      for (var x = b.left; x <= b.right; x++) {
        final edge = x < b.right && contains(x, y) != contains(x, y - 1);
        if (edge && start < 0) start = x;
        if (!edge && start >= 0) {
          out.add((start, y, x, y));
          start = -1;
        }
      }
    }
    // Vertical edges: along each line x between columns x-1 and x.
    for (var x = b.left; x <= b.right; x++) {
      var start = -1;
      for (var y = b.top; y <= b.bottom; y++) {
        final edge = y < b.bottom && contains(x, y) != contains(x - 1, y);
        if (edge && start < 0) start = y;
        if (!edge && start >= 0) {
          out.add((x, start, x, y));
          start = -1;
        }
      }
    }
    return out;
  }

  /// The selected pixels of [source] as a buffer the size of [bounds], the
  /// rest transparent.
  PixelBuffer lift(PixelBuffer source) {
    final b = bounds;
    final out = PixelBuffer(b.width, b.height);
    for (var y = b.top; y < b.bottom; y++) {
      for (var x = b.left; x < b.right; x++) {
        if (contains(x, y)) out.set(x - b.left, y - b.top, source.get(x, y));
      }
    }
    return out;
  }

  /// Makes the selected pixels of [target] transparent.
  void clearIn(PixelBuffer target) {
    final b = bounds.intersect(target.bounds);
    for (var y = b.top; y < b.bottom; y++) {
      for (var x = b.left; x < b.right; x++) {
        if (_bits[y * width + x] != 0) {
          target.pixels[y * target.width + x] = Argb.transparent;
        }
      }
    }
  }

  /// This selection moved by ([dx], [dy]); what moves off the canvas goes.
  SelectionMask translated(int dx, int dy) {
    final out = SelectionMask(width, height);
    final b = bounds;
    final to = b.translate(dx, dy).intersect(IntRect(0, 0, width, height));
    for (var y = to.top; y < to.bottom; y++) {
      final from = (y - dy) * width + (to.left - dx);
      final row = y * width;
      out._bits.setRange(row + to.left, row + to.right, _bits, from);
    }
    return out;
  }
}
