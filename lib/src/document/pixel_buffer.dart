import 'dart:typed_data';

import 'argb.dart';
import 'int_rect.dart';

/// A rectangle of pixels. Reads outside it give transparent; writes outside
/// it are ignored — so a tool never has to clip.
class PixelBuffer {
  /// A transparent [width] × [height] buffer.
  PixelBuffer(this.width, this.height)
    : assert(width >= 0 && height >= 0),
      pixels = Uint32List(width * height);

  /// A [width] × [height] buffer over [pixels], rows top to bottom.
  PixelBuffer.of(this.width, this.height, this.pixels)
    : assert(pixels.length == width * height);

  /// How many pixels across.
  final int width;

  /// How many pixels down.
  final int height;

  /// Row-major `0xAARRGGBB`.
  final Uint32List pixels;

  /// Every pixel of it.
  IntRect get bounds => IntRect(0, 0, width, height);

  /// Whether pixel ([x], [y]) is in the buffer.
  bool inside(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;

  /// The colour at ([x], [y]); transparent outside the buffer.
  int get(int x, int y) => inside(x, y) ? pixels[y * width + x] : 0;

  /// Sets ([x], [y]) to [color]; nothing outside the buffer.
  void set(int x, int y, int color) {
    if (inside(x, y)) pixels[y * width + x] = color;
  }

  /// Sets every pixel to [color].
  void fill(int color) => pixels.fillRange(0, pixels.length, color);

  /// Makes every pixel transparent.
  void clear() => fill(Argb.transparent);

  /// Whether every pixel is transparent.
  bool get isBlank {
    for (final p in pixels) {
      if (Argb.alpha(p) != 0) return false;
    }
    return true;
  }

  /// A copy with pixels of its own.
  PixelBuffer copy() =>
      PixelBuffer.of(width, height, Uint32List.fromList(pixels));

  /// The pixels of [rect] (clipped to this buffer) as a new buffer the size
  /// of the clipped rectangle.
  PixelBuffer copyRect(IntRect rect) {
    final r = rect.intersect(bounds);
    final out = PixelBuffer(r.width, r.height);
    for (var y = 0; y < r.height; y++) {
      final from = (r.top + y) * width + r.left;
      out.pixels.setRange(y * r.width, (y + 1) * r.width, pixels, from);
    }
    return out;
  }

  /// Writes [src] with its corner at ([dx], [dy]), replacing what is there —
  /// transparent included.
  void paste(PixelBuffer src, int dx, int dy) {
    final r = IntRect.fromLTWH(dx, dy, src.width, src.height).intersect(bounds);
    for (var y = r.top; y < r.bottom; y++) {
      final sy = y - dy;
      final from = sy * src.width + (r.left - dx);
      pixels.setRange(
        y * width + r.left,
        y * width + r.right,
        src.pixels,
        from,
      );
    }
  }

  /// Draws [src] over this with its corner at ([dx], [dy]), blending by
  /// alpha, with [opacity] 0–255 on top.
  void composite(PixelBuffer src, int dx, int dy, {int opacity = 255}) {
    if (opacity <= 0) return;
    final r = IntRect.fromLTWH(dx, dy, src.width, src.height).intersect(bounds);
    for (var y = r.top; y < r.bottom; y++) {
      var si = (y - dy) * src.width + (r.left - dx);
      var di = y * width + r.left;
      for (var x = r.left; x < r.right; x++, si++, di++) {
        final s = src.pixels[si];
        if (s >> 24 != 0) pixels[di] = Argb.over(pixels[di], s, opacity);
      }
    }
  }

  /// The smallest rectangle holding every pixel that is not fully
  /// transparent; [IntRect.empty] for a blank buffer.
  IntRect get contentBounds {
    var minX = width, minY = height, maxX = -1, maxY = -1;
    for (var y = 0; y < height; y++) {
      final row = y * width;
      for (var x = 0; x < width; x++) {
        if (pixels[row + x] >> 24 == 0) continue;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
    return maxX < 0 ? IntRect.empty : IntRect(minX, minY, maxX + 1, maxY + 1);
  }

  /// A copy mirrored left to right.
  PixelBuffer flippedHorizontally() {
    final out = PixelBuffer(width, height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        out.pixels[y * width + (width - 1 - x)] = pixels[y * width + x];
      }
    }
    return out;
  }

  /// A copy mirrored top to bottom.
  PixelBuffer flippedVertically() {
    final out = PixelBuffer(width, height);
    for (var y = 0; y < height; y++) {
      out.pixels.setRange(
        (height - 1 - y) * width,
        (height - y) * width,
        pixels,
        y * width,
      );
    }
    return out;
  }

  /// A quarter turn; the result is [height] wide and [width] tall.
  PixelBuffer rotated90({bool clockwise = true}) {
    final out = PixelBuffer(height, width);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final nx = clockwise ? height - 1 - y : y;
        final ny = clockwise ? x : width - 1 - x;
        out.pixels[ny * height + nx] = pixels[y * width + x];
      }
    }
    return out;
  }

  /// A copy of [newWidth] × [newHeight] with this content placed at
  /// ([dx], [dy]): a canvas resize, not a scale.
  PixelBuffer resizedCanvas(
    int newWidth,
    int newHeight, {
    int dx = 0,
    int dy = 0,
  }) => PixelBuffer(newWidth, newHeight)..paste(this, dx, dy);

  /// Scaled by whole-number [factor] with no smoothing.
  PixelBuffer scaledUp(int factor) {
    assert(factor >= 1);
    final out = PixelBuffer(width * factor, height * factor);
    for (var y = 0; y < out.height; y++) {
      final sy = (y ~/ factor) * width;
      final dy = y * out.width;
      for (var x = 0; x < out.width; x++) {
        out.pixels[dy + x] = pixels[sy + x ~/ factor];
      }
    }
    return out;
  }

  /// Whether [other] is the same size with the same pixels.
  bool sameAs(PixelBuffer other) {
    if (other.width != width || other.height != height) return false;
    for (var i = 0; i < pixels.length; i++) {
      if (pixels[i] != other.pixels[i]) return false;
    }
    return true;
  }

  /// RGBA bytes, row-major — what image encoders and `dart:ui` take.
  Uint8List toRgbaBytes() {
    final out = Uint8List(pixels.length * 4);
    for (var i = 0, o = 0; i < pixels.length; i++, o += 4) {
      final c = pixels[i];
      out[o] = (c >> 16) & 0xFF;
      out[o + 1] = (c >> 8) & 0xFF;
      out[o + 2] = c & 0xFF;
      out[o + 3] = (c >> 24) & 0xFF;
    }
    return out;
  }

  /// From straight-alpha RGBA bytes.
  factory PixelBuffer.fromRgbaBytes(int width, int height, List<int> rgba) {
    final out = PixelBuffer(width, height);
    for (var i = 0, o = 0; i < out.pixels.length; i++, o += 4) {
      out.pixels[i] = Argb.from(rgba[o + 3], rgba[o], rgba[o + 1], rgba[o + 2]);
    }
    return out;
  }
}
