import 'argb.dart';
import 'int_rect.dart';
import 'pixel_buffer.dart';
import 'sheet_export_options.dart';
import 'sprite_tag.dart';

/// One layer of a sprite: a row of the timeline.
class SpriteLayer {
  /// A layer called [name], identified by [id].
  SpriteLayer({
    required this.id,
    required this.name,
    this.visible = true,
    this.locked = false,
    this.opacity = 255,
  });

  /// What cels and the history know it by; never reused in a sprite.
  final int id;

  /// What the timeline calls it.
  String name;

  /// Whether it is drawn, exported and played.
  bool visible;

  /// Whether drawing on it is refused.
  bool locked;

  /// 0–255.
  int opacity;

  /// A copy, with the same id.
  SpriteLayer clone() => SpriteLayer(
    id: id,
    name: name,
    visible: visible,
    locked: locked,
    opacity: opacity,
  );
}

/// One frame of a sprite: a column of the timeline.
class SpriteFrame {
  /// A frame identified by [id], shown for [durationMs].
  SpriteFrame({required this.id, this.durationMs = 100});

  /// What cels and the history know it by; never reused in a sprite.
  final int id;

  /// How long it shows, in milliseconds.
  int durationMs;

  /// A copy, with the same id.
  SpriteFrame clone() => SpriteFrame(id: id, durationMs: durationMs);
}

/// Everything about a document except the pixels inside its cels: what an
/// undo step for a structural change keeps. Cel buffers are shared, not
/// copied — pixel edits are undone by their own patches before a snapshot
/// that refers to the same buffer is ever restored.
class DocumentStructure {
  DocumentStructure._(
    this.width,
    this.height,
    this.layers,
    this.frames,
    this.tags,
    this.palette,
    this.cels,
    this.exportOptions,
  );

  /// The canvas width.
  final int width;

  /// The canvas height.
  final int height;

  /// The layers, copied.
  final List<SpriteLayer> layers;

  /// The frames, copied.
  final List<SpriteFrame> frames;

  /// The tags, copied.
  final List<SpriteTag> tags;

  /// The palette, copied.
  final List<int> palette;

  /// The cels, by their key — the buffers shared, not copied.
  final Map<int, PixelBuffer> cels;

  /// How the sheet is laid out.
  final SheetExportOptions exportOptions;
}

/// A sprite: a canvas size, layers bottom to top, frames in order, and a
/// cel — a canvas-sized buffer — wherever a layer has something in a frame.
class SpriteDocument {
  /// An empty [width] × [height] sprite: no layer, no frame.
  SpriteDocument({required this.width, required this.height})
    : assert(width > 0 && height > 0),
      assert(width <= maxImportSize && height <= maxImportSize);

  /// A blank sprite with one layer and one frame.
  factory SpriteDocument.blank(int width, int height, {List<int>? palette}) {
    final doc = SpriteDocument(width: width, height: height);
    doc
      ..addLayer(name: 'Layer 1')
      ..addFrame();
    if (palette != null) doc.palette.addAll(palette);
    return doc;
  }

  /// The largest sprite, either way, that can be saved — and so opened
  /// again.
  static const int maxSize = 2048;

  /// The largest image, either way, that can be brought in at all: a sheet
  /// bigger than [maxSize] opens so that it can be cut into frames, but
  /// cannot be saved until it fits ([fitsForSaving]).
  static const int maxImportSize = 8192;

  /// The canvas width, in pixels.
  int width;

  /// The canvas height, in pixels.
  int height;

  /// Whether this sprite is small enough to save: no side over [maxSize].
  bool get fitsForSaving => width <= maxSize && height <= maxSize;

  /// Bottom first.
  final List<SpriteLayer> layers = [];

  /// The frames, in playing order.
  final List<SpriteFrame> frames = [];

  /// The tags: named runs of frames, the clips a game plays.
  final List<SpriteTag> tags = [];

  /// The colours the artist keeps at hand, as `0xAARRGGBB`.
  final List<int> palette = [];

  /// How this sprite's sheet is laid out when it is exported.
  SheetExportOptions exportOptions = const SheetExportOptions(padding: 1);

  final Map<int, PixelBuffer> _cels = {};
  int _nextId = 1;

  /// Bumped by every change, pixel or structural: what a view watches.
  int revision = 0;

  /// Says something changed: [revision] goes up.
  void touch() => revision++;

  /// The whole canvas.
  IntRect get bounds => IntRect(0, 0, width, height);

  /// Layer and frame ids are from 1 up to below this, so that a pair packs
  /// into one key.
  static const int idLimit = 0x100000;

  static int _key(int layerId, int frameId) => layerId * idLimit + frameId;

  // ── Cels ─────────────────────────────────────────────────────────────────

  /// The cel of [layerId] in [frameId], or null where it is empty.
  PixelBuffer? cel(int layerId, int frameId) => _cels[_key(layerId, frameId)];

  /// The cel, made blank if there was none.
  PixelBuffer ensureCel(int layerId, int frameId) =>
      _cels[_key(layerId, frameId)] ??= PixelBuffer(width, height);

  /// Puts [buffer] in the cel of layer [layerId] in frame [frameId] —
  /// or, for null, empties it.
  void setCel(int layerId, int frameId, PixelBuffer? buffer) {
    assert(
      buffer == null || (buffer.width == width && buffer.height == height),
    );
    if (buffer == null) {
      _cels.remove(_key(layerId, frameId));
    } else {
      _cels[_key(layerId, frameId)] = buffer;
    }
    touch();
  }

  /// How many cels hold a buffer.
  int get celCount => _cels.length;

  // ── Layers ───────────────────────────────────────────────────────────────

  /// The layer [id] names; null when none does.
  SpriteLayer? layerById(int id) {
    for (final l in layers) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// Where layer [id] is in [layers], bottom first; -1 when nowhere.
  int layerIndex(int id) => layers.indexWhere((l) => l.id == id);

  /// Adds a layer above [above] (an index), or on top.
  SpriteLayer addLayer({String? name, int? above}) {
    final layer = SpriteLayer(
      id: _nextId++,
      name: name ?? 'Layer ${layers.length + 1}',
    );
    final at = above == null
        ? layers.length
        : (above + 1).clamp(0, layers.length);
    layers.insert(at, layer);
    touch();
    return layer;
  }

  /// Removes a layer and its cels. The last layer stays.
  bool removeLayer(int id) {
    if (layers.length <= 1) return false;
    final i = layerIndex(id);
    if (i < 0) return false;
    layers.removeAt(i);
    for (final f in frames) {
      _cels.remove(_key(id, f.id));
    }
    touch();
    return true;
  }

  /// Moves the layer at [from] to [to] in [layers].
  void moveLayer(int from, int to) {
    if (from < 0 || from >= layers.length) return;
    final layer = layers.removeAt(from);
    layers.insert(to.clamp(0, layers.length), layer);
    touch();
  }

  /// A copy of the layer, with copies of its cels, right above it.
  SpriteLayer? duplicateLayer(int id) {
    final i = layerIndex(id);
    if (i < 0) return null;
    final source = layers[i];
    final copy = SpriteLayer(
      id: _nextId++,
      name: '${source.name} copy',
      visible: source.visible,
      opacity: source.opacity,
    );
    layers.insert(i + 1, copy);
    for (final f in frames) {
      final c = cel(id, f.id);
      if (c != null) _cels[_key(copy.id, f.id)] = c.copy();
    }
    touch();
    return copy;
  }

  /// Draws [upperId] onto the layer below it and removes it.
  bool mergeDown(int upperId) {
    final i = layerIndex(upperId);
    if (i <= 0) return false;
    final upper = layers[i];
    final lower = layers[i - 1];
    for (final f in frames) {
      final top = cel(upper.id, f.id);
      if (top == null) continue;
      // A fresh buffer, so an undo snapshot's buffer is left as it was.
      final merged = (cel(lower.id, f.id) ?? PixelBuffer(width, height)).copy()
        ..composite(top, 0, 0, opacity: upper.opacity);
      _cels[_key(lower.id, f.id)] = merged;
    }
    return removeLayer(upperId);
  }

  // ── Frames ───────────────────────────────────────────────────────────────

  /// Where frame [id] is in [frames]; -1 when nowhere.
  int frameIndex(int id) => frames.indexWhere((f) => f.id == id);

  /// Adds an empty frame after [after] (an index), or at the end. Tags that
  /// start later shift; a tag the frame lands inside grows.
  SpriteFrame addFrame({int? after, int durationMs = 100}) {
    final frame = SpriteFrame(id: _nextId++, durationMs: durationMs);
    final at = after == null
        ? frames.length
        : (after + 1).clamp(0, frames.length);
    frames.insert(at, frame);
    for (final t in tags) {
      if (t.from >= at) t.from++;
      if (t.to >= at) t.to++;
    }
    touch();
    return frame;
  }

  /// A copy of the frame — every layer's cel — right after it.
  SpriteFrame? duplicateFrame(int index) {
    if (index < 0 || index >= frames.length) return null;
    final source = frames[index];
    final copy = addFrame(after: index, durationMs: source.durationMs);
    for (final l in layers) {
      final c = cel(l.id, source.id);
      if (c != null) _cels[_key(l.id, copy.id)] = c.copy();
    }
    touch();
    return copy;
  }

  /// Removes a frame and its cels. The last frame stays. Tags shrink; one
  /// left with no frames goes.
  bool removeFrame(int index) {
    if (frames.length <= 1 || index < 0 || index >= frames.length) return false;
    final frame = frames.removeAt(index);
    for (final l in layers) {
      _cels.remove(_key(l.id, frame.id));
    }
    tags.removeWhere((t) => t.from == index && t.to == index);
    for (final t in tags) {
      if (t.from > index) t.from--;
      if (t.to >= index) t.to--;
    }
    touch();
    return true;
  }

  /// Moves the frame at [from] to [to] in [frames].
  void moveFrame(int from, int to) {
    if (from < 0 || from >= frames.length) return;
    final frame = frames.removeAt(from);
    frames.insert(to.clamp(0, frames.length), frame);
    touch();
  }

  /// Total length of [tag]'s playback, or of every frame when null, in ms.
  int durationMs([SpriteTag? tag]) {
    final order = tag?.playOrder ?? [for (var i = 0; i < frames.length; i++) i];
    var total = 0;
    for (final i in order) {
      if (i >= 0 && i < frames.length) total += frames[i].durationMs;
    }
    return total;
  }

  /// The tag called [name]; null when none is.
  SpriteTag? tagNamed(String name) {
    for (final t in tags) {
      if (t.name == name) return t;
    }
    return null;
  }

  // ── The picture ──────────────────────────────────────────────────────────

  /// Frame [frameIndex] with every visible layer drawn, bottom to top.
  PixelBuffer flatten(int frameIndex, {bool onlyVisible = true}) {
    final out = PixelBuffer(width, height);
    if (frameIndex < 0 || frameIndex >= frames.length) return out;
    final frameId = frames[frameIndex].id;
    for (final l in layers) {
      if (onlyVisible && !l.visible) continue;
      final c = cel(l.id, frameId);
      if (c != null) out.composite(c, 0, 0, opacity: l.opacity);
    }
    return out;
  }

  /// The one pixel ([x], [y]) of [flatten]`(frameIndex)`, without drawing
  /// the rest of the frame: what a colour picker reads.
  int pixelAt(int frameIndex, int x, int y, {bool onlyVisible = true}) {
    if (frameIndex < 0 || frameIndex >= frames.length) return 0;
    if (x < 0 || y < 0 || x >= width || y >= height) return 0;
    final frameId = frames[frameIndex].id;
    var out = Argb.transparent;
    for (final l in layers) {
      if (onlyVisible && !l.visible) continue;
      final c = cel(l.id, frameId);
      if (c == null || l.opacity <= 0) continue;
      final p = c.pixels[y * width + x];
      if (p >> 24 != 0) out = Argb.over(out, p, l.opacity);
    }
    return out;
  }

  // ── Whole-canvas changes ─────────────────────────────────────────────────

  /// Replaces every cel with [change] of it and adopts the new size. Used
  /// for canvas resize, crop, flip and rotate.
  void transformCanvas(
    int newWidth,
    int newHeight,
    PixelBuffer Function(PixelBuffer cel) change,
  ) {
    assert(newWidth > 0 && newHeight > 0);
    for (final key in _cels.keys.toList()) {
      final next = change(_cels[key]!);
      assert(next.width == newWidth && next.height == newHeight);
      _cels[key] = next;
    }
    width = newWidth;
    height = newHeight;
    touch();
  }

  /// Makes the canvas [newWidth] × [newHeight], each cel moved by
  /// ([dx], [dy]) in it.
  void resizeCanvas(int newWidth, int newHeight, {int dx = 0, int dy = 0}) =>
      transformCanvas(
        newWidth,
        newHeight,
        (c) => c.resizedCanvas(newWidth, newHeight, dx: dx, dy: dy),
      );

  /// Cuts the canvas down to [rect].
  void cropTo(IntRect rect) {
    final r = rect.intersect(bounds);
    if (r.isEmpty) return;
    transformCanvas(r.width, r.height, (c) => c.copyRect(r));
  }

  /// Mirrors every cel: left to right when [horizontal], else top to
  /// bottom.
  void flipCanvas({required bool horizontal}) => transformCanvas(
    width,
    height,
    (c) => horizontal ? c.flippedHorizontally() : c.flippedVertically(),
  );

  /// Turns every cel a quarter turn — [clockwise] or not — swapping
  /// the canvas width and height.
  void rotateCanvas({bool clockwise = true}) =>
      transformCanvas(height, width, (c) => c.rotated90(clockwise: clockwise));

  /// Becomes [other]: its size, layers, frames, cels, tags, palette and
  /// export options. Layers and frames get new ids from this document, so
  /// no id that ever meant something else here comes back. [other] is left
  /// as it was; its cels are taken, not copied.
  ///
  /// Through [DocumentEditor.structural] this is one undo step — how a
  /// sheet is cut into frames in place.
  void replaceWith(SpriteDocument other) {
    final layerIds = <int, int>{for (final l in other.layers) l.id: _nextId++};
    final frameIds = <int, int>{for (final f in other.frames) f.id: _nextId++};
    width = other.width;
    height = other.height;
    layers
      ..clear()
      ..addAll([
        for (final l in other.layers)
          SpriteLayer(
            id: layerIds[l.id]!,
            name: l.name,
            visible: l.visible,
            locked: l.locked,
            opacity: l.opacity,
          ),
      ]);
    frames
      ..clear()
      ..addAll([
        for (final f in other.frames)
          SpriteFrame(id: frameIds[f.id]!, durationMs: f.durationMs),
      ]);
    tags
      ..clear()
      ..addAll([for (final t in other.tags) t.clone()]);
    palette
      ..clear()
      ..addAll(other.palette);
    exportOptions = other.exportOptions;
    _cels.clear();
    for (final l in other.layers) {
      for (final f in other.frames) {
        final c = other.cel(l.id, f.id);
        if (c != null) _cels[_key(layerIds[l.id]!, frameIds[f.id]!)] = c;
      }
    }
    touch();
  }

  /// Drops cels with nothing in them.
  void pruneBlankCels() {
    _cels.removeWhere((_, c) => c.isBlank);
  }

  // ── Undo support ─────────────────────────────────────────────────────────

  /// Everything but the pixels inside the cels, for an undo step to put
  /// back with [restore].
  DocumentStructure snapshot() => DocumentStructure._(
    width,
    height,
    [for (final l in layers) l.clone()],
    [for (final f in frames) f.clone()],
    [for (final t in tags) t.clone()],
    List.of(palette),
    Map.of(_cels),
    exportOptions,
  );

  /// Puts back what [snapshot] took.
  void restore(DocumentStructure s) {
    width = s.width;
    height = s.height;
    layers
      ..clear()
      ..addAll([for (final l in s.layers) l.clone()]);
    frames
      ..clear()
      ..addAll([for (final f in s.frames) f.clone()]);
    tags
      ..clear()
      ..addAll([for (final t in s.tags) t.clone()]);
    palette
      ..clear()
      ..addAll(s.palette);
    _cels
      ..clear()
      ..addAll(s.cels);
    exportOptions = s.exportOptions;
    touch();
  }

  /// For a codec rebuilding a saved document: the id the next layer or
  /// frame gets must be past every one in use.
  void reserveIds(int highestUsed) {
    if (highestUsed >= _nextId) _nextId = highestUsed + 1;
  }
}
