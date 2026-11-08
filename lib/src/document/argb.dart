/// Colours as `0xAARRGGBB` ints with straight (not premultiplied) alpha —
/// the same layout as Flutter's `Color.value`.
abstract final class Argb {
  /// Nothing: every channel 0.
  static const int transparent = 0x00000000;

  /// [c]'s alpha, 0–255.
  static int alpha(int c) => (c >> 24) & 0xFF;

  /// [c]'s red, 0–255.
  static int red(int c) => (c >> 16) & 0xFF;

  /// [c]'s green, 0–255.
  static int green(int c) => (c >> 8) & 0xFF;

  /// [c]'s blue, 0–255.
  static int blue(int c) => c & 0xFF;

  /// The colour of alpha [a], red [r], green [g] and blue [b], each
  /// 0–255.
  static int from(int a, int r, int g, int b) =>
      ((a & 0xFF) << 24) | ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF);

  /// [src] over [dst], with [opacity] (0–255) scaling the source's alpha.
  static int over(int dst, int src, [int opacity = 255]) {
    var sa = alpha(src);
    if (opacity < 255) sa = (sa * opacity + 127) ~/ 255;
    if (sa == 0) return dst;
    final da = alpha(dst);
    if (sa == 255 || da == 0) return (src & 0x00FFFFFF) | (sa << 24);
    // Straight-alpha "over": out = src·sa + dst·da·(1 − sa), divided by the
    // resulting alpha.
    final inv = 255 - sa;
    final outA = sa + (da * inv + 127) ~/ 255;
    if (outA == 0) return transparent;
    int mix(int s, int d) =>
        ((s * sa * 255 + d * da * inv) + (outA * 255) ~/ 2) ~/ (outA * 255);
    return from(
      outA,
      mix(red(src), red(dst)),
      mix(green(src), green(dst)),
      mix(blue(src), blue(dst)),
    );
  }

  /// `#RRGGBB` or `#AARRGGBB`.
  static String toHex(int c) {
    final a = alpha(c);
    final rgb = (c & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return a == 255
        ? '#$rgb'.toUpperCase()
        : '#${a.toRadixString(16).padLeft(2, '0')}$rgb'.toUpperCase();
  }

  /// Parses `RRGGBB`, `AARRGGBB`, with or without `#`. Null when it is not
  /// one.
  static int? parseHex(String text) {
    var t = text.trim();
    if (t.startsWith('#')) t = t.substring(1);
    if (t.length == 3) t = t.split('').map((ch) => '$ch$ch').join();
    if (t.length != 6 && t.length != 8) return null;
    final v = int.tryParse(t, radix: 16);
    if (v == null) return null;
    return t.length == 6 ? 0xFF000000 | v : v;
  }
}
