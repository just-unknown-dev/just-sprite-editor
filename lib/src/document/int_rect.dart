/// An integer rectangle: left/top inclusive, right/bottom exclusive.
class IntRect {
  /// The rectangle from ([left], [top]) up to, not including,
  /// ([right], [bottom]).
  const IntRect(this.left, this.top, this.right, this.bottom);

  /// The [width] × [height] rectangle at ([left], [top]).
  const IntRect.fromLTWH(int left, int top, int width, int height)
    : this(left, top, left + width, top + height);

  /// From two corners in any order, both inclusive.
  factory IntRect.fromPoints(int x0, int y0, int x1, int y1) => IntRect(
    x0 < x1 ? x0 : x1,
    y0 < y1 ? y0 : y1,
    (x0 > x1 ? x0 : x1) + 1,
    (y0 > y1 ? y0 : y1) + 1,
  );

  /// No pixels at all.
  static const IntRect empty = IntRect(0, 0, 0, 0);

  /// The first column in it.
  final int left;

  /// The first row in it.
  final int top;

  /// The first column past it.
  final int right;

  /// The first row past it.
  final int bottom;

  /// How many columns it covers.
  int get width => right - left;

  /// How many rows it covers.
  int get height => bottom - top;

  /// Whether it covers no pixel.
  bool get isEmpty => right <= left || bottom <= top;

  /// Whether pixel ([x], [y]) is in it.
  bool contains(int x, int y) =>
      x >= left && x < right && y >= top && y < bottom;

  /// The pixels in both; [empty] when none are.
  IntRect intersect(IntRect o) {
    final l = left > o.left ? left : o.left;
    final t = top > o.top ? top : o.top;
    final r = right < o.right ? right : o.right;
    final b = bottom < o.bottom ? bottom : o.bottom;
    return r <= l || b <= t ? empty : IntRect(l, t, r, b);
  }

  /// The smallest rectangle holding both; an empty one does not count.
  IntRect union(IntRect o) {
    if (isEmpty) return o;
    if (o.isEmpty) return this;
    return IntRect(
      left < o.left ? left : o.left,
      top < o.top ? top : o.top,
      right > o.right ? right : o.right,
      bottom > o.bottom ? bottom : o.bottom,
    );
  }

  /// This rectangle moved by [dx] columns and [dy] rows.
  IntRect translate(int dx, int dy) =>
      IntRect(left + dx, top + dy, right + dx, bottom + dy);

  @override
  bool operator ==(Object other) =>
      other is IntRect &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'IntRect($left, $top, $right, $bottom)';
}
