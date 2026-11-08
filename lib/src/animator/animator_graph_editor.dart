import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_editor_core/just_editor_core.dart' show EditorKeys;
import 'package:just_editor_core/kit.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_signals/just_signals.dart';

import 'animator_fields.dart';
import 'animator_graph_canvas.dart';
import 'animator_graph_session.dart';
import 'animator_inspector.dart';
import 'animator_parameters_panel.dart';

/// The animation state machine, as a graph: states are nodes, transitions
/// are arrows, and the side panel edits whichever is selected.
class AnimatorGraphEditor extends StatefulWidget {
  /// The editor, on the graph at [path] — or a new one.
  const AnimatorGraphEditor({
    super.key,
    this.path,
    this.root,
    this.newGraphFolder = 'assets/sprites',
    this.onClose,
    this.onSaved,
    this.liveState,
    this.fullScreen,
    this.onToggleFullScreen,
    this.setCloseGuard,
    this.bindings,
  });

  /// Project-relative `.animator.json` to open; none starts a new graph.
  final String? path;

  /// The project root; the working directory when null.
  final String? root;

  /// Where a new graph is saved the first time.
  final String newGraphFolder;

  /// Closes the editor; null hides Close.
  final VoidCallback? onClose;

  /// Called after each save with where the graph was written.
  final void Function(String path)? onSaved;

  /// The state a running game is in for the graph at the given path, or
  /// null when nothing is running it. Polled, to light the live node.
  final String? Function(String graphPath)? liveState;

  /// Whether the host is showing this filling the editor; null where there
  /// is no such choice.
  final ValueListenable<bool>? fullScreen;

  /// Switches between a dialog over the editor and filling it.
  final VoidCallback? onToggleFullScreen;

  /// Where to leave the question a host asks before it opens something
  /// else over this one: whether the unsaved work may go. Null clears it.
  final void Function(Future<bool> Function()? guard)? setCloseGuard;

  /// What a parameter can be bound to: the edited engine's
  /// (`context.animatorBindings`). The engine's own when null.
  final AnimatorBindings? bindings;

  @override
  State<AnimatorGraphEditor> createState() => AnimatorGraphEditorState();
}

/// The editor's state: the open session, for a host or a test.
class AnimatorGraphEditorState extends State<AnimatorGraphEditor> {
  AnimatorGraphSession? _session;
  String? _error;
  final GlobalKey<AnimatorGraphCanvasState> _canvas = GlobalKey();
  Timer? _livePoll;
  Timer? _clipPoll;
  String? _live;
  String? _toast;
  Timer? _toastTimer;
  VoidCallback? _stopMessages;

  /// The open session; null while it opens, or when it could not.
  AnimatorGraphSession? get session => _session;

  @override
  void initState() {
    super.initState();
    widget.setCloseGuard?.call(_mayLeave);
    _open();
    if (widget.liveState != null) {
      _livePoll = Timer.periodic(const Duration(milliseconds: 120), (_) {
        final path = _session?.path;
        final now = path == null ? null : widget.liveState!(path);
        if (now != _live && mounted) setState(() => _live = now);
      });
    }
  }

  Future<void> _open() async {
    try {
      final path = widget.path;
      final s = path == null
          ? AnimatorGraphSession(
              const AnimatorGraph(),
              root: widget.root,
              bindings: widget.bindings,
            )
          : await AnimatorGraphSession.open(
              path,
              root: widget.root,
              bindings: widget.bindings,
            );
      if (!mounted) return s.dispose();
      _stopMessages = s.message.watch(() => _showToast(s.message.value));
      setState(() => _session = s);
      if (s.message.value != null) _showToast(s.message.value);
      // The clip source is read away from the UI thread, and looked at
      // again now and then: another tool may write a new atlas.
      s.refreshClips();
      _clipPoll = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _session?.refreshClips(),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not open the graph: $e');
    }
  }

  void _showToast(String? text) {
    if (!mounted || text == null) return;
    _toastTimer?.cancel();
    setState(() => _toast = text);
    _toastTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  @override
  void dispose() {
    widget.setCloseGuard?.call(null);
    _livePoll?.cancel();
    _clipPoll?.cancel();
    _toastTimer?.cancel();
    _stopMessages?.call();
    _session?.dispose();
    super.dispose();
  }

  /// Saves the graph: asks a new one for a name first, offering one no
  /// graph has yet, and asks before writing over another graph.
  Future<void> save() async {
    final s = _session;
    if (s == null) return;
    var target = s.path;
    if (target == null) {
      const ext = '.${AnimatorGraphSession.extension}';
      final folder = '${s.root}/${widget.newGraphFolder}';
      final name = await showEditorPrompt(
        context,
        title: 'Name this animator',
        // A name no graph has yet: taking the one offered never writes
        // over another.
        initial: _freeName(folder, 'character', ext),
        actionLabel: 'Save',
        validate: (text) => RegExp(r'^[A-Za-z0-9_\-]*$').hasMatch(text)
            ? null
            : 'Letters, digits, _ and - only: it names a file.',
      );
      if (name == null || name.isEmpty || !mounted) return;
      target = '${widget.newGraphFolder}/$name$ext';
      if (File('$folder/$name$ext').existsSync() &&
          !await _mayReplace('$name$ext')) {
        return;
      }
    }
    try {
      widget.onSaved?.call(await s.save(to: target));
    } on FormatException catch (e) {
      _showToast('Could not save: ${e.message}');
    } on FileSystemException catch (e) {
      _showToast(
        'Could not save: ${e.osError == null ? e.message : '${e.message} '
                  '(${e.osError!.message})'}',
      );
    } catch (e) {
      _showToast('Could not save: $e');
    }
  }

  /// [stem], or `stem_2`, `stem_3`… — the first with no `<stem><ext>` in
  /// [folder].
  static String _freeName(String folder, String stem, String ext) {
    if (!File('$folder/$stem$ext').existsSync()) return stem;
    for (var i = 2; ; i++) {
      if (!File('$folder/${stem}_$i$ext').existsSync()) return '${stem}_$i';
    }
  }

  /// Whether saving may write over [file], another graph's.
  Future<bool> _mayReplace(String file) async {
    if (!mounted) return false;
    return showEditorConfirm(
      context,
      title: 'Replace $file?',
      message:
          'Another animator graph is saved there. Saving writes over it, '
          'and that cannot be undone.',
      confirmLabel: 'Replace',
    );
  }

  /// Whether it is fine to go: nothing unsaved, or the author said what
  /// to do with it — and if that was Save, it saved.
  Future<bool> _mayLeave() {
    final s = _session;
    return mayLeaveUnsaved(
      context,
      dirty: s != null && s.isDirty,
      title: 'Save changes to this animator?',
      save: () async {
        await save();
        return !(_session?.isDirty ?? false);
      },
    );
  }

  /// Closes the editor, asking first when there is work not saved.
  Future<void> close() async {
    if (await _mayLeave()) widget.onClose?.call();
  }

  /// The editor's keys. [WorkspaceKeyScope] hands over only those pressed
  /// while nothing is being typed.
  KeyEventResult _onKey(KeyEvent event) {
    final s = _session;
    if (s == null || event is! KeyDownEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final ctrl = EditorKeys.primaryPressed;
    final key = event.logicalKey;
    if (ctrl && key == LogicalKeyboardKey.keyS) {
      save();
    } else if (ctrl && key == LogicalKeyboardKey.keyZ) {
      keys.isShiftPressed ? s.redo() : s.undo();
    } else if (ctrl && key == LogicalKeyboardKey.keyY) {
      s.redo();
    } else if (key == LogicalKeyboardKey.escape) {
      _canvas.currentState?.cancelLink();
      s.selection.value = null;
    } else if (EditorKeys.isDeleteKey(key)) {
      // Delete, and the Mac's delete key (Backspace), as across the editor.
      final sel = s.selection.value;
      final index = sel?.transitionIn(s.graph.value);
      if (sel?.state != null) s.removeState(sel!.state!);
      if (index != null) s.removeTransition(index);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    if (s == null) {
      return ColoredBox(
        color: EditorTheme.dialogBg,
        child: Center(
          child: _error == null
              ? const CircularProgressIndicator(strokeWidth: 2)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, style: animatorBodyStyle),
                    TextButton(
                      onPressed: widget.onClose,
                      child: const Text('Close'),
                    ),
                  ],
                ),
        ),
      );
    }
    return WorkspaceKeyScope(
      onKey: _onKey,
      child: Material(
        color: EditorTheme.dialogBg,
        child: SignalConsumer(
          signals: [s.graph, s.selection, s.clips],
          builder: (context, _) => Column(
            children: [
              _bar(s),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 250,
                      child: AnimatorParametersPanel(session: s),
                    ),
                    VerticalDivider(width: 1, color: EditorTheme.borderStrong),
                    Expanded(
                      child: AnimatorGraphCanvas(
                        key: _canvas,
                        session: s,
                        live: _live,
                        toast: _toast,
                      ),
                    ),
                    VerticalDivider(width: 1, color: EditorTheme.borderStrong),
                    SizedBox(
                      width: 280,
                      child: AnimatorInspector(
                        key: ValueKey(s.selection.value),
                        session: s,
                        clips: s.clips.value,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar(AnimatorGraphSession s) {
    final g = s.graph.value;
    final problems = [...g.validate(), ...s.clipProblems()];
    final hasDuplicates =
        {for (final st in g.states) st.name}.length < g.states.length ||
        {for (final p in g.parameters) p.name}.length < g.parameters.length;
    return WorkspaceHeader(
      icon: Icons.account_tree_outlined,
      title: 'Animator',
      file: s.fileName,
      dirty: s.isDirty,
      onSave: save,
      onUndo: s.canUndo ? s.undo : null,
      onRedo: s.canRedo ? s.redo : null,
      fullScreen: widget.fullScreen,
      onToggleFullScreen: widget.onToggleFullScreen,
      onClose: widget.onClose == null ? null : close,
      tools: [
        Text('Clips from', style: animatorLabelStyle),
        const SizedBox(width: 6),
        SizedBox(
          width: 260,
          height: 24,
          child: AnimatorTextField(
            key: ValueKey('atlas:${g.atlasPath}'),
            value: g.atlasPath,
            hint: 'an atlas (hero.json) or a 3D model (hero.glb)',
            onSubmitted: (v) => s.apply(g.copyWith(atlasPath: v.trim())),
          ),
        ),
        EditorIconButton(
          icon: Icons.auto_awesome_motion_outlined,
          tooltip: 'Add a state for every clip in the atlas or model',
          onTap: () async {
            final n = s.addStatesForClips(await s.readClipNames());
            s.say(
              n == 0
                  ? 'No new clips found. Is the atlas path right?'
                  : 'Added $n states.',
            );
          },
        ),
      ],
      trailing: [
        if (_live != null)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Text(
              '● LIVE  $_live',
              style: animatorLabelStyle.copyWith(
                color: const Color(0xFF7DE6B1),
              ),
            ),
          ),
        if (hasDuplicates)
          EditorIconButton(
            icon: Icons.drive_file_rename_outline,
            tooltip:
                'Rename duplicates: give each state and parameter that '
                'shares a name with an earlier one a name of its own',
            color: EditorTheme.warning,
            onTap: () {
              final n = s.renameDuplicates();
              s.say('Renamed $n.');
            },
          ),
        if (problems.isNotEmpty)
          Tooltip(
            message: problems.join('\n'),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: EditorTheme.warning,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${problems.length}',
                    style: animatorLabelStyle.copyWith(
                      color: EditorTheme.warning,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
