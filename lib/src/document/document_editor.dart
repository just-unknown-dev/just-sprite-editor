import 'document_commands.dart';
import 'int_rect.dart';
import 'pixel_buffer.dart';
import 'sprite_document.dart';

/// Pixels being drawn into one cel. Tools draw through [buffer]; [commit]
/// turns whatever changed into one undo step.
class CelStroke {
  CelStroke._(this._editor, this.label, this.layerId, this.frameId)
    : _existed = _editor.document.cel(layerId, frameId) != null,
      buffer = _editor.document.ensureCel(layerId, frameId) {
    _before = buffer.copy();
  }

  final DocumentEditor _editor;

  /// What the step is called in the undo list: "Pencil", "Fill".
  final String label;

  /// The layer the cel is on.
  final int layerId;

  /// The frame the cel is in.
  final int frameId;
  final bool _existed;

  /// The live cel: what is drawn here shows at once.
  final PixelBuffer buffer;
  late final PixelBuffer _before;
  bool _done = false;

  /// The cel as it was when the stroke began — for a tool that redraws its
  /// shape from scratch as the pointer moves.
  PixelBuffer get original => _before;

  /// Whether the stroke has been committed or cancelled. A tool holding a
  /// done stroke must stop drawing into [buffer]: what it drew there would
  /// be in no undo step.
  bool get isDone => _done;

  /// Puts the cel back as it was when the stroke began, to draw again —
  /// only inside [area] when given, which is all a tool that knows where it
  /// drew last needs. Does nothing once the stroke is [isDone].
  void reset([IntRect? area]) {
    if (_done) return;
    if (area == null) {
      buffer.pixels.setAll(0, _before.pixels);
      return;
    }
    final r = area.intersect(buffer.bounds);
    final w = buffer.width;
    for (var y = r.top; y < r.bottom; y++) {
      final row = y * w;
      buffer.pixels.setRange(
        row + r.left,
        row + r.right,
        _before.pixels,
        row + r.left,
      );
    }
  }

  /// Ends the stroke as one undo step. False when nothing changed.
  bool commit() {
    if (_done) return false;
    _done = true;
    _editor._stroke = null;
    final rect = _changedRect();
    if (rect.isEmpty) {
      if (!_existed) _editor.document.setCel(layerId, frameId, null);
      return false;
    }
    _editor._record(
      CelPatchCommand(
        label: label,
        layerId: layerId,
        frameId: frameId,
        rect: rect,
        before: _before.copyRect(rect),
        after: buffer.copyRect(rect),
        createdCel: !_existed,
      ),
    );
    _editor.document.touch();
    return true;
  }

  /// Ends the stroke and puts the cel back.
  void cancel() {
    if (_done) return;
    _done = true;
    _editor._stroke = null;
    if (_existed) {
      buffer.pixels.setAll(0, _before.pixels);
      _editor.document.touch();
    } else {
      _editor.document.setCel(layerId, frameId, null);
    }
  }

  IntRect _changedRect() {
    final w = buffer.width, h = buffer.height;
    var minX = w, minY = h, maxX = -1, maxY = -1;
    final a = _before.pixels, b = buffer.pixels;
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 0; x < w; x++) {
        if (a[row + x] == b[row + x]) continue;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
    return maxX < 0 ? IntRect.empty : IntRect(minX, minY, maxX + 1, maxY + 1);
  }
}

/// Every change to a [SpriteDocument] goes through here, so every change
/// can be undone.
class DocumentEditor {
  /// An editor of [document], keeping at most [maxSteps] steps and
  /// [maxBytes] of what they hold.
  DocumentEditor(
    this.document, {
    this.maxSteps = 200,
    this.maxBytes = 96 << 20,
  });

  /// The document every change goes to.
  final SpriteDocument document;

  /// How many steps undo keeps; the oldest go first.
  final int maxSteps;

  /// How much memory the steps may hold together, in bytes; the oldest
  /// go first — a step bigger than all of it, at once
  /// ([lastStepTooBigToUndo]).
  final int maxBytes;

  final List<DocumentCommand> _undo = [];
  final List<DocumentCommand> _redo = [];
  CelStroke? _stroke;
  int _bytes = 0;

  /// The undo-stack depth at the last [markSaved]; null when that point has
  /// been dropped off the stack or overwritten.
  int? _savedAt = 0;

  /// Whether there is a step to undo.
  bool get canUndo => _undo.isNotEmpty;

  /// Whether there is a step to redo.
  bool get canRedo => _redo.isNotEmpty;

  /// What undo would take back, for its tooltip; null when nothing.
  String? get undoLabel => _undo.isEmpty ? null : _undo.last.label;

  /// What redo would do again, for its tooltip; null when nothing.
  String? get redoLabel => _redo.isEmpty ? null : _redo.last.label;

  /// Bumped by every step recorded, undone or redone, and by [markSaved]:
  /// whatever the history or the saved point shows has changed when this
  /// has. Pixels drawn into a stroke still open do not bump it.
  int get version => _version;
  int _version = 0;

  /// Whether there is anything since the last [markSaved].
  bool get isDirty => _savedAt != _undo.length;

  /// Whether the last step recorded was bigger than [maxBytes] on its own,
  /// so it was let go of at once: it is done, but it cannot be undone, nor
  /// can anything before it. Slicing a very large sheet into frames is such
  /// a step — keeping it would keep the whole sheet in memory as well.
  bool get lastStepTooBigToUndo => _lastTooBig;
  bool _lastTooBig = false;

  /// Remembers this point of the history as the saved one: [isDirty] is
  /// false until the document changes again.
  void markSaved() {
    _savedAt = _undo.length;
    _version++;
  }

  /// Starts drawing into a cel. A stroke still open is committed first.
  /// Null for a locked or missing layer.
  CelStroke? beginStroke(String label, int layerId, int frameId) {
    _stroke?.commit();
    final layer = document.layerById(layerId);
    if (layer == null || layer.locked) return null;
    if (document.frameIndex(frameId) < 0) return null;
    return _stroke = CelStroke._(this, label, layerId, frameId);
  }

  /// A change to the document's shape, as one undo step. [change] does it
  /// through the document's own methods.
  void structural(String label, void Function(SpriteDocument doc) change) {
    _stroke?.commit();
    final before = document.snapshot();
    change(document);
    // Whatever it changed — a list the document exposes, a field of a layer
    // — views hear about it.
    document.touch();
    _record(StructureCommand(label, before, document.snapshot()));
  }

  void _record(DocumentCommand command) {
    _version++;
    _undo.add(command);
    _bytes += command.weight;
    if (_redo.isNotEmpty) {
      _redo.clear();
      // The saved point was on the branch just discarded.
      if (_savedAt != null && _savedAt! > _undo.length - 1) _savedAt = null;
    }
    // Over the budget, the oldest steps go first — the one just recorded
    // too, when it alone is over it: kept, it would hold the memory the
    // budget is there to bound.
    while (_undo.length > maxSteps || _bytes > maxBytes) {
      _bytes -= _undo.removeAt(0).weight;
      if (_savedAt != null) _savedAt = _savedAt! > 0 ? _savedAt! - 1 : null;
    }
    _lastTooBig = !identical(_undo.lastOrNull, command);
  }

  /// Takes the last step back. False when there was none.
  bool undo() {
    _stroke?.commit();
    if (_undo.isEmpty) return false;
    final command = _undo.removeLast()..undo(document);
    _bytes -= command.weight;
    _redo.add(command);
    _version++;
    return true;
  }

  /// Does the last step undone again. False when there was none.
  bool redo() {
    _stroke?.commit();
    if (_redo.isEmpty) return false;
    final command = _redo.removeLast()..redo(document);
    _bytes += command.weight;
    _undo.add(command);
    _version++;
    return true;
  }
}
