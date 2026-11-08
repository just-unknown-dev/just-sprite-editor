import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:just_editor_core/just_editor_core.dart'
    show PackageAssetPaths, ProjectFiles;
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart'
    show modelClipNamesOf;

import 'animator_graph_selection.dart';

/// One open animator graph. The graph itself is immutable, so an edit is a
/// new graph and undo is the list of old ones.
///
/// Every edit names a state or a parameter by its name, and reaches the
/// first of that name — the one the engine plays — so a file with two of
/// one name (written by hand, or merged) loses neither by an edit;
/// [renameDuplicates] gives the later ones names of their own.
class AnimatorGraphSession {
  /// A session on [graph], saved at [path] (relative to [root], the working
  /// directory when null) once it has one. A parameter can be bound to
  /// what [bindings] offers: the engine's own when null.
  AnimatorGraphSession(
    AnimatorGraph graph, {
    this.path,
    String? root,
    AnimatorBindings? bindings,
  }) : root = (root ?? Directory.current.path).replaceAll('\\', '/'),
       bindings = bindings ?? AnimatorBindings.builtIn,
       graph = Signal(graph, debugLabel: 'animatorGraph') {
    _saved = graph;
  }

  /// The project root, absolute, with `/` between parts.
  final String root;

  /// What a parameter can be bound to: the edited engine's bindings (the
  /// engine's own when none were given).
  final AnimatorBindings bindings;

  /// Project-relative path of the `.animator.json`; null until first saved.
  String? path;

  /// The graph as it is now. Every edit sets a new one.
  final Signal<AnimatorGraph> graph;

  /// What is selected on the canvas; null for nothing.
  final Signal<AnimatorGraphSelection?> selection = Signal(
    null,
    debugLabel: 'graphSelection',
  );

  /// The last thing the session has to say — "Saved", "A state needs a
  /// name of its own" — for a toast. Said again even when it is the same.
  final Signal<String?> message = Signal(null, debugLabel: 'graphMessage');

  /// The clips the graph's atlas or model has, as the game names them:
  /// what [refreshClips] last read. Empty until then, and when the graph
  /// names no clip source or it cannot be read.
  final Signal<List<String>> clips = Signal(
    const [],
    debugLabel: 'animatorClips',
  );

  final List<AnimatorGraph> _undo = [];
  final List<AnimatorGraph> _redo = [];
  late AnimatorGraph _saved;

  /// The file ending of an animator graph.
  static const String extension = 'animator.json';

  /// The canvas's Entry node. Not a state: no state may be called this.
  static const String entryNode = '\u0000entry';

  /// How many steps undo keeps.
  static const int maxUndoSteps = 200;

  AnimatorGraph get _g => graph.value;

  /// Whether the graph differs from the one last saved or opened.
  bool get isDirty => !identical(_saved, graph.value);

  /// Whether there is a step to undo.
  bool get canUndo => _undo.isNotEmpty;

  /// Whether there is a step to redo.
  bool get canRedo => _redo.isNotEmpty;

  /// The file's name, or what a graph not yet saved is called.
  String get fileName => path?.split('/').last ?? 'Untitled.$extension';

  /// [fileName], with a dot while there is work not saved.
  String get title => isDirty ? '$fileName •' : fileName;

  /// Puts [text] in [message].
  void say(String text) => message.forceSet(text);

  /// Replaces the graph, as one undo step.
  void apply(AnimatorGraph next) {
    final atlas = _g.atlasPath;
    _undo.add(graph.value);
    if (_undo.length > maxUndoSteps) _undo.removeAt(0);
    _redo.clear();
    graph.value = next;
    _clipSourceMaybeChanged(atlas);
  }

  /// Takes the last step back. A node being dragged goes back where the
  /// drag began instead: that drag is what is taken back.
  void undo() {
    if (_cancelDrag()) return;
    if (_undo.isEmpty) return;
    final atlas = _g.atlasPath;
    _redo.add(graph.value);
    graph.value = _undo.removeLast();
    _dropStaleSelection();
    _clipSourceMaybeChanged(atlas);
  }

  /// Does again the last step undone. A node being dragged goes back where
  /// the drag began, and nothing is redone.
  void redo() {
    if (_cancelDrag()) return;
    if (_redo.isEmpty) return;
    final atlas = _g.atlasPath;
    _undo.add(graph.value);
    graph.value = _redo.removeLast();
    _dropStaleSelection();
    _clipSourceMaybeChanged(atlas);
  }

  void _dropStaleSelection() {
    final s = selection.value;
    if (s != null && !s.isIn(_g)) selection.value = null;
  }

  // ── States ───────────────────────────────────────────────────────────────

  /// Whether [name] cannot be a state's: empty, or a name the graph uses
  /// for something else — [AnimatorTransition.anyState], which a saved
  /// transition reads as "from any state", and the canvas's [entryNode].
  static bool isReservedStateName(String name) =>
      name.isEmpty || name == AnimatorTransition.anyState || name == entryNode;

  String _uniqueState(String base, [Set<String>? taken]) {
    if (isReservedStateName(base)) base = 'state';
    bool has(String n) => taken?.contains(n) ?? _g.stateNamed(n) != null;
    var name = base, n = 2;
    while (has(name)) {
      name = '$base$n';
      n++;
    }
    return name;
  }

  int _stateIndex(String name) => _g.states.indexWhere((s) => s.name == name);

  /// [_g]'s states with the first called [name] replaced by [next] — or
  /// left out, when [next] is null.
  List<AnimatorState> _statesWith(String name, AnimatorState? next) {
    final at = _stateIndex(name);
    return [
      for (var i = 0; i < _g.states.length; i++)
        if (i != at) _g.states[i] else ?next,
    ];
  }

  /// Adds a state at ([x], [y]). Named after [clip] when given, so the state
  /// plays the clip it is named for without saying so twice.
  String addState(double x, double y, {String? clip}) {
    final name = _uniqueState(clip == null || clip.isEmpty ? 'state' : clip);
    apply(
      _g.copyWith(
        states: [
          ..._g.states,
          AnimatorState(
            name: name,
            clip: clip != null && clip != name ? clip : '',
            x: x,
            y: y,
          ),
        ],
        entry: _g.states.isEmpty ? name : _g.entry,
      ),
    );
    selection.value = AnimatorGraphSelection.state(name);
    return name;
  }

  /// One state per clip not already played by some state, laid out in a row.
  int addStatesForClips(List<String> clips) {
    final have = {for (final s in _g.states) s.clipName};
    final missing = [
      for (final c in clips)
        if (!have.contains(c) && c.isNotEmpty) c,
    ];
    if (missing.isEmpty) return 0;
    var next = _g;
    var x = 260.0 + _g.states.length * 40;
    for (final clip in missing) {
      // Named for its clip, unless a state already has that name — one
      // that plays another clip — or the name is not one a state can have:
      // then a name of its own, and the clip said.
      final name = _uniqueState(clip, {for (final s in next.states) s.name});
      next = next.copyWith(
        states: [
          ...next.states,
          AnimatorState(
            name: name,
            clip: name == clip ? '' : clip,
            x: x,
            y: 80.0 + next.states.length % 3 * 90,
          ),
        ],
        entry: next.states.isEmpty && next.entry.isEmpty ? name : next.entry,
      );
      x += 170;
    }
    apply(next);
    return missing.length;
  }

  /// Replaces the state called [name] with [next], as one step.
  ///
  /// A rename follows through every transition and the entry. A state that
  /// played the clip of its own name — `clip` empty — goes on playing that
  /// clip under its new name: the old name is written into its clip.
  void updateState(String name, AnimatorState next) {
    final old = _g.stateNamed(name);
    if (old == null) return;
    final renamed = next.name != name;
    if (renamed) {
      if (isReservedStateName(next.name) || _g.stateNamed(next.name) != null) {
        return say(
          next.name == AnimatorTransition.anyState
              ? '"*" stands for any state in a transition: a state needs '
                    'another name.'
              : 'A state needs a name of its own.',
        );
      }
      if (old.clip.isEmpty && next.clip.isEmpty) {
        next = next.copyWith(clip: name);
      }
    }
    apply(
      _g.copyWith(
        states: _statesWith(name, next),
        // A rename follows through everything that named the state.
        transitions: !renamed
            ? null
            : [
                for (final t in _g.transitions)
                  t.copyWith(
                    from: t.from == name ? next.name : t.from,
                    to: t.to == name ? next.name : t.to,
                  ),
              ],
        entry: renamed && _g.entry == name ? next.name : null,
      ),
    );
    if (renamed) selection.value = AnimatorGraphSelection.state(next.name);
  }

  /// Moves a node without an undo step per pixel: [commit] once, at the end
  /// of the drag.
  void moveState(String name, double x, double y, {required bool commit}) {
    final now = _g.stateNamed(name);
    if (now == null) return;
    final next = _g.copyWith(
      states: _statesWith(name, now.copyWith(x: x, y: y)),
    );
    if (commit) {
      // One step back is where the node was before the drag began, not
      // where it was a pixel ago.
      _undo.add(_dragBase ?? graph.value);
      if (_undo.length > maxUndoSteps) _undo.removeAt(0);
      _dragBase = null;
      _redo.clear();
      graph.value = next;
    } else {
      _dragBase ??= graph.value;
      graph.value = next;
    }
  }

  /// Ends a drag of [name] that stopped without a release — the pointer
  /// lost: where the node got to stays, as the one step the drag is.
  void endMove(String name) {
    if (_dragBase == null) return;
    final now = _g.stateNamed(name);
    if (now == null) {
      _dragBase = null;
      return;
    }
    moveState(name, now.x, now.y, commit: true);
  }

  AnimatorGraph? _dragBase;

  /// Puts a node being dragged back where the drag began; false when no
  /// drag is going on.
  bool _cancelDrag() {
    final base = _dragBase;
    if (base == null) return false;
    _dragBase = null;
    graph.value = base;
    return true;
  }

  /// Removes the state called [name], and every transition to or from it.
  void removeState(String name) {
    if (_g.stateNamed(name) == null) return;
    // Its transitions go only when no other state of that name is left to
    // take them over.
    final last = _g.states.where((s) => s.name == name).length == 1;
    apply(
      _g.copyWith(
        states: _statesWith(name, null),
        transitions: !last
            ? null
            : [
                for (final t in _g.transitions)
                  if (t.from != name && t.to != name) t,
              ],
        entry: last && _g.entry == name ? '' : null,
      ),
    );
    selection.value = null;
  }

  /// Makes [name] the state an animator starts in.
  void setEntry(String name) => apply(_g.copyWith(entry: name));

  /// Gives every state and parameter that shares its name with an earlier
  /// one a name of its own — `hit2`, `hit3` — as one step. Transitions
  /// and conditions keep reaching the first of each name, the one the
  /// engine played. Returns how many were renamed.
  int renameDuplicates() {
    var renamed = 0;
    final stateNames = <String>{};
    final states = <AnimatorState>[];
    for (final s in _g.states) {
      if (stateNames.add(s.name)) {
        states.add(s);
        continue;
      }
      final name = _uniqueState(s.name, {
        ...stateNames,
        for (final o in _g.states) o.name,
      });
      stateNames.add(name);
      // The clip it played stays its clip.
      states.add(s.copyWith(name: name, clip: s.clipName));
      renamed++;
    }
    final paramNames = <String>{};
    final parameters = <AnimatorParameter>[];
    for (final p in _g.parameters) {
      if (paramNames.add(p.name)) {
        parameters.add(p);
        continue;
      }
      var name = p.name, n = 2;
      while (paramNames.contains(name) ||
          _g.parameters.any((o) => o.name == name)) {
        name = '${p.name}$n';
        n++;
      }
      paramNames.add(name);
      parameters.add(p.copyWith(name: name));
      renamed++;
    }
    if (renamed > 0) {
      apply(_g.copyWith(states: states, parameters: parameters));
    }
    return renamed;
  }

  // ── Transitions ──────────────────────────────────────────────────────────

  /// Adds [from] → [to] and selects it. A transition from Any State to a
  /// state, or between two different states; one that already exists is
  /// selected instead.
  void addTransition(String from, String to) {
    if (from == to) return say('A state cannot lead to itself.');
    final existing = _g.transitions.indexWhere(
      (t) => t.from == from && t.to == to,
    );
    if (existing < 0) {
      apply(
        _g.copyWith(
          transitions: [
            ..._g.transitions,
            // Starts as "when the clip ends": harmless, and visibly a
            // transition, until the author gives it conditions.
            AnimatorTransition(from: from, to: to, hasExitTime: true),
          ],
        ),
      );
    }
    selection.value = AnimatorGraphSelection.transition(from, to);
  }

  /// Replaces the transition at [index] with [next], as one step.
  void updateTransition(int index, AnimatorTransition next) {
    final was = _g.transitions[index];
    apply(
      _g.copyWith(
        transitions: [
          for (var i = 0; i < _g.transitions.length; i++)
            i == index ? next : _g.transitions[i],
        ],
      ),
    );
    final s = selection.value;
    if (s != null && s.from == was.from && s.to == was.to) {
      selection.value = AnimatorGraphSelection.of(next);
    }
  }

  /// Removes the transition at [index].
  void removeTransition(int index) {
    apply(
      _g.copyWith(
        transitions: [
          for (var i = 0; i < _g.transitions.length; i++)
            if (i != index) _g.transitions[i],
        ],
      ),
    );
    selection.value = null;
  }

  // ── Parameters ───────────────────────────────────────────────────────────

  /// Adds a parameter called [name] — or `name2`, `name3`… when that is
  /// taken — of [type], bound to [binding] when given.
  void addParameter({
    String name = 'param',
    AnimatorParameterType type = AnimatorParameterType.float,
    String? binding,
  }) {
    var unique = name, n = 2;
    while (_g.parameterNamed(unique) != null) {
      unique = '$name$n';
      n++;
    }
    apply(
      _g.copyWith(
        parameters: [
          ..._g.parameters,
          AnimatorParameter(name: unique, type: type, binding: binding),
        ],
      ),
    );
  }

  int _parameterIndex(String name) =>
      _g.parameters.indexWhere((p) => p.name == name);

  /// Replaces the parameter called [name] with [next], as one step. A
  /// rename follows through the blend trees and conditions that use it.
  void updateParameter(String name, AnimatorParameter next) {
    final at = _parameterIndex(name);
    if (at < 0) return;
    final renamed = next.name != name;
    if (renamed &&
        (next.name.isEmpty || _g.parameterNamed(next.name) != null)) {
      return say('A parameter needs a name of its own.');
    }
    if (next.defaultValue case final num v when !v.isFinite) {
      return say(
        'The default of "${next.name}" must be a finite number, not $v.',
      );
    }
    apply(
      _g.copyWith(
        parameters: [
          for (var i = 0; i < _g.parameters.length; i++)
            i == at ? next : _g.parameters[i],
        ],
        // Blend trees follow the rename too.
        states: !renamed
            ? null
            : [
                for (final st in _g.states)
                  st.blend == null
                      ? st
                      : st.copyWith(
                          blend: st.blend!.copyWith(
                            parameter: st.blend!.parameter == name
                                ? next.name
                                : null,
                            parameterY: st.blend!.parameterY == name
                                ? next.name
                                : null,
                          ),
                        ),
              ],
        transitions: !renamed
            ? null
            : [
                for (final t in _g.transitions)
                  t.copyWith(
                    conditions: [
                      for (final c in t.conditions)
                        c.parameter == name
                            ? AnimatorCondition(
                                parameter: next.name,
                                op: c.op,
                                value: c.value,
                              )
                            : c,
                    ],
                  ),
              ],
      ),
    );
  }

  /// Makes the parameter called [name] hold a [type], keeping its default
  /// as that type reads it — a float's 2.5 is the int 2, a bool's true the
  /// number 1 — rather than dropping it.
  void changeParameterType(String name, AnimatorParameterType type) {
    final p = _g.parameterNamed(name);
    if (p == null || p.type == type) return;
    final was = p.defaultValue;
    final Object? kept = was == null
        ? null
        : switch (type) {
            AnimatorParameterType.float => AnimatorParameter.asNumber(was),
            AnimatorParameterType.int => AnimatorParameter.asNumber(
              was,
            ).truncate(),
            AnimatorParameterType.bool ||
            AnimatorParameterType.trigger => AnimatorParameter.asBool(was),
          };
    updateParameter(
      name,
      AnimatorParameter(
        name: p.name,
        type: type,
        defaultValue: kept,
        binding: p.binding,
      ),
    );
  }

  /// Sets the value the parameter called [name] starts at: a finite number
  /// for a number, a bool for a bool or a trigger; null takes it back to
  /// zero / false.
  void setParameterDefault(String name, Object? value) {
    final p = _g.parameterNamed(name);
    if (p == null) return;
    updateParameter(
      name,
      value == null
          ? p.copyWith(clearDefaultValue: true)
          : p.copyWith(defaultValue: value),
    );
  }

  /// Removes a parameter and every condition that tested it. A blend tree
  /// that blended by it keeps its motions but no longer names it: the
  /// graph's problems say so, until another parameter is picked.
  void removeParameter(String name) {
    final at = _parameterIndex(name);
    if (at < 0) return;
    // What tested it goes only when no other parameter of that name is
    // left to be tested instead.
    final last = _g.parameters.where((p) => p.name == name).length == 1;
    apply(
      _g.copyWith(
        parameters: [
          for (var i = 0; i < _g.parameters.length; i++)
            if (i != at) _g.parameters[i],
        ],
        states: !last
            ? null
            : [
                for (final st in _g.states)
                  st.blend == null ||
                          (st.blend!.parameter != name &&
                              st.blend!.parameterY != name)
                      ? st
                      : st.copyWith(
                          blend: st.blend!.copyWith(
                            parameter: st.blend!.parameter == name ? '' : null,
                            parameterY: st.blend!.parameterY == name
                                ? ''
                                : null,
                          ),
                        ),
              ],
        transitions: !last
            ? null
            : [
                for (final t in _g.transitions)
                  t.copyWith(
                    conditions: [
                      for (final c in t.conditions)
                        if (c.parameter != name) c,
                    ],
                  ),
              ],
      ),
    );
  }

  /// [state] blending by a number parameter: a 1-D tree with its current
  /// clip as the one motion, to add to. Says so when there is no number
  /// parameter to blend by.
  void addBlendTree(AnimatorState state) {
    final numbers = [
      for (final p in _g.parameters)
        if (p.type == AnimatorParameterType.float ||
            p.type == AnimatorParameterType.int)
          p.name,
    ];
    if (numbers.isEmpty) {
      return say('Add a number parameter to blend by first.');
    }
    updateState(
      state.name,
      state.copyWith(
        blend: AnimatorBlendTree(
          parameter: numbers.first,
          motions: [AnimatorBlendMotion(clip: state.clipName)],
        ),
      ),
    );
  }

  /// A condition that makes sense for [parameter]'s type, to start from.
  AnimatorCondition defaultConditionFor(AnimatorParameter parameter) =>
      switch (parameter.type) {
        AnimatorParameterType.float ||
        AnimatorParameterType.int => AnimatorCondition(
          parameter: parameter.name,
          op: AnimatorOp.greater,
          value: 0,
        ),
        _ => AnimatorCondition(parameter: parameter.name),
      };

  // ── Numbers a file can hold ──────────────────────────────────────────────

  /// What in [graph] holds a number a file cannot — infinity, or not a
  /// number at all — said as the field it is in; null when nothing does.
  static String? nonFiniteField(AnimatorGraph graph) {
    String? check(String what, num? v) =>
        v == null || v.isFinite ? null : '$what is $v';
    for (final s in graph.states) {
      final where = 'State "${s.name}"';
      final found =
          check('$where: Speed', s.speed) ??
          check('$where: x', s.x) ??
          check('$where: y', s.y);
      if (found != null) return found;
      final tree = s.blend;
      if (tree == null) continue;
      for (var i = 0; i < tree.motions.length; i++) {
        final m = tree.motions[i];
        final motion = '$where: blend motion ${i + 1}';
        final bad =
            check('$motion threshold', m.threshold) ??
            check('$motion x', m.x) ??
            check('$motion y', m.y) ??
            check('$motion speed', m.speed);
        if (bad != null) return bad;
      }
    }
    for (final t in graph.transitions) {
      final where = '${t.isFromAny ? 'Any State' : t.from} → ${t.to}';
      final found =
          check('$where: exit time', t.exitTime) ??
          check('$where: Blend (s)', t.duration);
      if (found != null) return found;
      for (final c in t.conditions) {
        if (c.value case final num v when !v.isFinite) {
          return '$where: the condition on "${c.parameter}" is $v';
        }
      }
    }
    for (final p in graph.parameters) {
      if (p.defaultValue case final num v when !v.isFinite) {
        return 'Parameter "${p.name}": its default is $v';
      }
    }
    return null;
  }

  // ── Where clip names come from ───────────────────────────────────────────

  String? _clipsOf;
  String? _clipsStamp;
  int _clipsTicket = 0;
  bool _disposed = false;

  void _clipSourceMaybeChanged(String atlasBefore) {
    if (_g.atlasPath.trim() != atlasBefore.trim()) refreshClips();
  }

  /// Reads [clips] again when the clip source has changed since the last
  /// read — another path, or the file's time or size — and not otherwise.
  /// The reading is done away from the UI thread; a view can call this as
  /// often as it likes to notice a file written by another tool.
  Future<void> refreshClips() async {
    final atlas = _g.atlasPath.trim();
    final ticket = ++_clipsTicket;
    final stamp = await _stampOf(atlas);
    if (ticket != _clipsTicket || _disposed) return;
    if (atlas == _clipsOf && stamp == _clipsStamp) return;
    final read = await readClipNames();
    if (ticket != _clipsTicket || _disposed) return;
    _clipsOf = atlas;
    _clipsStamp = stamp;
    clips.value = read;
  }

  Future<String?> _stampOf(String atlas) async {
    if (atlas.isEmpty) return null;
    try {
      final stat = await PackageAssetPaths.of(root).file(atlas).stat();
      if (stat.type == FileSystemEntityType.notFound) return null;
      return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
    } on FileSystemException {
      return null;
    }
  }

  /// The clips of the graph's atlas or model, as the game names them; empty
  /// when there is none or it cannot be read. Reads the file every time
  /// (away from the UI thread): [refreshClips] keeps [clips] up to date
  /// without that.
  ///
  /// The names come from the engine's own readers — an atlas's from its
  /// parser ([AtlasParser]), a 3-D model's from [modelClipNamesOf] — so
  /// they are the ones a game playing it has. A model's clip named "" is
  /// left out: an empty clip means "the clip of the state's own name", so
  /// no state could play it.
  Future<List<String>> readClipNames() async {
    final atlas = _g.atlasPath.trim();
    if (atlas.isEmpty) return const [];
    final file = PackageAssetPaths.of(root).absolute(atlas);
    final lower = atlas.toLowerCase();
    final model = lower.endsWith('.glb') || lower.endsWith('.gltf');
    try {
      return await Isolate.run(() {
        // A 3-D model's animations, for a graph that plays on its skeleton.
        if (model) {
          return [
            for (final name in modelClipNamesOf(_modelJson(file)))
              if (name.isNotEmpty) name,
          ];
        }
        final json = jsonDecode(File(file).readAsStringSync());
        if (json is! Map<String, dynamic>) return const <String>[];
        return AtlasParser.detect(
          json,
          jsonPath: atlas,
        ).parse(json, '').clipNames.toList();
      });
    } catch (_) {
      return const [];
    }
  }

  /// What of the model at [path] [modelClipNamesOf] needs: a `.gltf` whole,
  /// but of a `.glb` only its header and JSON chunk — not the meshes and
  /// textures after them, which can be most of the file.
  static Uint8List _modelJson(String path) {
    final raf = File(path).openSync();
    try {
      final head = raf.readSync(20);
      final isGlb =
          head.length >= 20 &&
          head[0] == 0x67 &&
          head[1] == 0x6C &&
          head[2] == 0x54 &&
          head[3] == 0x46;
      if (!isGlb) {
        raf.setPositionSync(0);
        return raf.readSync(raf.lengthSync());
      }
      final length = ByteData.sublistView(head).getUint32(12, Endian.little);
      return (BytesBuilder(copy: false)
            ..add(head)
            ..add(raf.readSync(length)))
          .toBytes();
    } finally {
      raf.closeSync();
    }
  }

  /// What is wrong with the states' clips, in words an author can act on:
  /// each state that plays a clip [clips] does not have. Empty while
  /// [clips] is — no source, or one not read yet — since then nothing is
  /// known to be missing.
  List<String> clipProblems() {
    final have = clips.value.toSet();
    if (have.isEmpty) return const [];
    return [
      for (final s in _g.states)
        if (s.blend == null && !have.contains(s.clipName))
          'State "${s.name}" plays "${s.clipName}", which the clip source '
              'does not have.',
    ];
  }

  // ── Files ────────────────────────────────────────────────────────────────

  /// Why the animator does not write [key] — a path that leaves the
  /// project, or a package's file in pub's shared cache, which every
  /// project reads — or null when it does.
  String? whyNotWritable(String key) {
    if (!ProjectFiles.isContained(key)) {
      return '$key is outside the project, so the animator does not write '
          'it: copy it into the project to change it.';
    }
    if (!PackageAssetPaths.of(root).isWritable(key)) {
      return "$key is in pub's shared cache, which is read-only: copy it "
          'into the project to change it.';
    }
    return null;
  }

  /// Saves the graph to [to] (or where it already lives), whole or not at
  /// all, and returns the path.
  ///
  /// Throws, writing nothing, where the animator does not write
  /// ([whyNotWritable]: a [FileSystemException]), or when the graph holds
  /// a number a file cannot ([nonFiniteField]: a [FormatException] naming
  /// the field). One save at a time: one asked for while another is being
  /// written waits for it.
  Future<String> save({String? to}) async {
    while (_saving != null) {
      try {
        await _saving;
      } catch (_) {
        // That save's caller hears of its failure; this one goes on.
      }
    }
    final run = _save(to: to);
    _saving = run;
    try {
      return await run;
    } finally {
      if (identical(_saving, run)) _saving = null;
    }
  }

  Future<String>? _saving;

  Future<String> _save({String? to}) async {
    final target = to ?? path;
    if (target == null) {
      throw StateError('A new graph needs a path to save to.');
    }
    final why = whyNotWritable(target);
    if (why != null) throw FileSystemException(why, target);
    final current = graph.value;
    final bad = nonFiniteField(current);
    if (bad != null) {
      throw FormatException(
        '$bad, which a file cannot hold. Type a number there, then save.',
      );
    }
    // Whole or not at all: a failed save leaves the graph that was there.
    await ProjectFiles.writeString(
      PackageAssetPaths.of(root).absolute(target),
      current.encode(),
    );
    path = target;
    _saved = current;
    // Dirtiness is identity: tell listeners it changed without a new graph.
    graph.forceSet(graph.value);
    say('Saved ${target.split('/').last}');
    return target;
  }

  /// Opens the `.animator.json` at [path] — a package's (`packages/<name>/…`)
  /// read from where that package is — and starts reading its clips. One
  /// the animator would not write back ([whyNotWritable]) says so.
  static Future<AnimatorGraphSession> open(
    String path, {
    String? root,
    AnimatorBindings? bindings,
  }) async {
    final base = (root ?? Directory.current.path).replaceAll('\\', '/');
    final session = AnimatorGraphSession(
      AnimatorGraph.parse(
        await PackageAssetPaths.of(base).file(path).readAsString(),
      ),
      path: path,
      root: base,
      bindings: bindings,
    );
    final readOnly = session.whyNotWritable(path);
    if (readOnly != null) session.say(readOnly);
    return session;
  }

  /// Lets go of the signals.
  void dispose() {
    _disposed = true;
    _clipsTicket++;
    graph.dispose();
    selection.dispose();
    message.dispose();
    clips.dispose();
  }
}
