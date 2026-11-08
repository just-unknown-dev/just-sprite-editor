import 'package:flutter/material.dart';
import 'package:just_signals/just_signals.dart';
import 'package:just_editor_core/kit.dart';
import 'package:meta/meta.dart' show internal, visibleForTesting;

import '../sprite_studio_session.dart';
import 'tag_dialog.dart';

/// The timeline: layers down, frames across, tags along the top, and the
/// transport that plays them.
@internal
class TimelinePanel extends StatelessWidget {
  const TimelinePanel({super.key, required this.session});

  final SpriteStudioSession session;

  /// How many cel cells were built, for a test to count.
  @visibleForTesting
  static int cellBuilds = 0;

  static const double _cell = 24;
  static const double _names = 112;
  static const double _row = 22;

  @override
  Widget build(BuildContext context) {
    final s = session;
    // Not the frame cursor: playback moves it every frame's worth of
    // milliseconds, and the transport and the cells follow it themselves.
    return SignalConsumer(
      signals: [
        s.structureRevision,
        s.layerIndex,
        s.isPlaying,
        s.playTag,
        s.onionSkin,
      ],
      builder: (context, _) {
        final doc = s.document;
        final frames = doc.frames.length;
        final onion = s.onionSkin.value;
        return Container(
          color: EditorTheme.menuBg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SignalConsumer(
                signals: [s.frameIndex],
                builder: (context, _) => Container(
                  height: 30,
                  color: EditorTheme.panelRaised,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      EditorIconButton(
                        icon: Icons.skip_previous,
                        tooltip: 'Previous frame  (,)',
                        onTap: () => s.stepFrame(-1),
                      ),
                      EditorIconButton(
                        icon: s.isPlaying.value
                            ? Icons.pause
                            : Icons.play_arrow,
                        tooltip: s.isPlaying.value
                            ? 'Pause  (Enter)'
                            : 'Play  (Enter)',
                        isActive: s.isPlaying.value,
                        onTap: frames > 1 ? s.togglePlay : null,
                      ),
                      EditorIconButton(
                        icon: Icons.skip_next,
                        tooltip: 'Next frame  (.)',
                        onTap: () => s.stepFrame(1),
                      ),
                      const SizedBox(width: 6),
                      _PlayRange(session: s),
                      const SizedBox(width: 12),
                      Text(
                        'Frame ${s.frameIndex.value + 1}/$frames',
                        style: _labelStyle,
                      ),
                      const SizedBox(width: 8),
                      _DurationField(
                        key: ValueKey('${s.frame.id}:${s.frame.durationMs}'),
                        ms: s.frame.durationMs,
                        onChanged: s.setFrameDuration,
                      ),
                      const SizedBox(width: 12),
                      EditorIconButton(
                        icon: Icons.layers_outlined,
                        tooltip: 'Onion skin: neighbouring frames, faintly',
                        isActive: onion.enabled,
                        onTap: () => s.onionSkin.value = onion.copyWith(
                          enabled: !onion.enabled,
                        ),
                      ),
                      if (onion.enabled)
                        Tooltip(
                          message: 'Frames shown either side',
                          child: InkWell(
                            onTap: () {
                              final n = onion.before % 3 + 1;
                              s.onionSkin.value = onion.copyWith(
                                before: n,
                                after: n,
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                '±${onion.before}',
                                style: _labelStyle,
                              ),
                            ),
                          ),
                        ),
                      const Spacer(),
                      EditorIconButton(
                        icon: Icons.sell_outlined,
                        tooltip: 'Tag this frame as a clip',
                        onTap: () =>
                            s.addTag(s.frameIndex.value, s.frameIndex.value),
                      ),
                      EditorIconButton(
                        icon: Icons.content_copy,
                        tooltip: 'Duplicate frame  (Alt+N)',
                        onTap: s.addFrame,
                      ),
                      EditorIconButton(
                        icon: Icons.add_box_outlined,
                        tooltip: 'New empty frame',
                        onTap: () => s.addFrame(duplicate: false),
                      ),
                      EditorIconButton(
                        icon: Icons.delete_outline,
                        tooltip: 'Delete frame',
                        onTap: frames > 1 ? s.removeFrame : null,
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: _names,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: _row * 2),
                            for (var l = doc.layers.length - 1; l >= 0; l--)
                              InkWell(
                                onTap: () => s.layerIndex.value = l,
                                child: Container(
                                  height: _row,
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.only(left: 8),
                                  color: l == s.layerIndex.value
                                      ? EditorTheme.selectionBg
                                      : null,
                                  child: Text(
                                    doc.layers[l].name,
                                    overflow: TextOverflow.ellipsis,
                                    style: _labelStyle.copyWith(
                                      color: doc.layers[l].visible
                                          ? EditorTheme.textPrimary
                                          : EditorTheme.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: frames * _cell + 8,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _TagRow(session: s),
                                Row(
                                  children: [
                                    for (var f = 0; f < frames; f++)
                                      _FrameNumber(session: s, index: f),
                                  ],
                                ),
                                for (var l = doc.layers.length - 1; l >= 0; l--)
                                  Row(
                                    children: [
                                      for (var f = 0; f < frames; f++)
                                        _CelCell(
                                          session: s,
                                          layer: l,
                                          frame: f,
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FrameNumber extends StatelessWidget {
  const _FrameNumber({required this.session, required this.index});

  final SpriteStudioSession session;
  final int index;

  @override
  Widget build(BuildContext context) => _OnCursor(
    session: session,
    look: (layer, frame) => frame == index ? 1 : 0,
    builder: _build,
  );

  Widget _build(BuildContext context) {
    final active = index == session.frameIndex.value;
    return InkWell(
      onTap: () => session.goToFrame(index),
      child: Container(
        width: TimelinePanel._cell,
        height: TimelinePanel._row,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? EditorTheme.primaryBright.withValues(alpha: 0.25)
              : null,
          border: Border(
            right: BorderSide(color: EditorTheme.borderStrong, width: 0.5),
          ),
        ),
        child: Text(
          '${index + 1}',
          style: _labelStyle.copyWith(
            color: active ? EditorTheme.textPrimary : EditorTheme.textMuted,
          ),
        ),
      ),
    );
  }
}

class _CelCell extends StatelessWidget {
  const _CelCell({
    required this.session,
    required this.layer,
    required this.frame,
  });

  final SpriteStudioSession session;
  final int layer;
  final int frame;

  @override
  Widget build(BuildContext context) => _OnCursor(
    session: session,
    look: (l, f) => l == layer && f == frame
        ? 2
        : l == layer || f == frame
        ? 1
        : 0,
    builder: _build,
  );

  Widget _build(BuildContext context) {
    TimelinePanel.cellBuilds++;
    final s = session;
    final doc = s.document;
    // Worked out once per change to the sprite, not on every rebuild.
    final hasArt = s.celHasArt(doc.layers[layer].id, doc.frames[frame].id);
    final active = layer == s.layerIndex.value && frame == s.frameIndex.value;
    final inRowOrColumn =
        layer == s.layerIndex.value || frame == s.frameIndex.value;
    return InkWell(
      onTap: () {
        s.layerIndex.value = layer;
        s.goToFrame(frame);
      },
      child: Container(
        width: TimelinePanel._cell,
        height: TimelinePanel._row,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? EditorTheme.selectionBg
              : inRowOrColumn
              ? EditorTheme.panelRaised
              : null,
          border: Border.all(
            color: active
                ? EditorTheme.primaryBright
                : EditorTheme.borderStrong,
            width: active ? 1 : 0.5,
          ),
        ),
        // A full dot where there is something drawn, a ring where there is
        // not: the shape of the animation at a glance.
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hasArt ? EditorTheme.textPrimary : null,
            border: hasArt
                ? null
                : Border.all(
                    color: EditorTheme.textMuted.withValues(alpha: 0.4),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Each tag as a bar over the frames it names. Click to edit.
class _TagRow extends StatelessWidget {
  const _TagRow({required this.session});

  final SpriteStudioSession session;

  @override
  Widget build(BuildContext context) {
    final doc = session.document;
    return SizedBox(
      height: TimelinePanel._row,
      child: Stack(
        children: [
          for (var i = 0; i < doc.tags.length; i++)
            Positioned(
              left: doc.tags[i].from * TimelinePanel._cell + 1,
              width:
                  (doc.tags[i].to - doc.tags[i].from + 1) *
                      TimelinePanel._cell -
                  2,
              top: 3,
              bottom: 3,
              child: Tooltip(
                message:
                    '${doc.tags[i].name} · ${doc.tags[i].direction.name}'
                    '${doc.tags[i].loop ? '' : ' · once'} — click to edit',
                waitDuration: const Duration(milliseconds: 400),
                child: InkWell(
                  onTap: () => editTag(context, session, i),
                  child: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: Color(doc.tags[i].color).withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: Color(doc.tags[i].color)),
                    ),
                    child: Text(
                      doc.tags[i].name,
                      overflow: TextOverflow.clip,
                      softWrap: false,
                      style: _labelStyle.copyWith(
                        color: EditorTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Which frames Play runs through: all of them, or one tag.
class _PlayRange extends StatelessWidget {
  const _PlayRange({required this.session});

  final SpriteStudioSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final tags = s.document.tags;
    final current = tags.any((t) => t.name == s.playTag.value)
        ? s.playTag.value
        : null;
    return PopupMenuButton<String>(
      tooltip: 'What Play plays',
      color: EditorTheme.panelRaised,
      padding: EdgeInsets.zero,
      onSelected: (v) => s.playTag.value = v.isEmpty ? null : v,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: '',
          height: 28,
          child: Text('All frames', style: _bodyStyle),
        ),
        for (final t in tags)
          PopupMenuItem(
            value: t.name,
            height: 28,
            child: Text(t.name, style: _bodyStyle),
          ),
      ],
      child: Container(
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: EditorTheme.surfaceDarker,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: EditorTheme.borderStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(current ?? 'All frames', style: _labelStyle),
            Icon(Icons.arrow_drop_down, size: 14, color: EditorTheme.textMuted),
          ],
        ),
      ),
    );
  }
}

class _DurationField extends StatelessWidget {
  const _DurationField({super.key, required this.ms, required this.onChanged});

  final int ms;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'How long this frame shows, in milliseconds',
    waitDuration: const Duration(milliseconds: 400),
    child: SizedBox(
      width: 64,
      height: 22,
      // Kept on Enter or on leaving the field — Tab, a click elsewhere. What
      // is not a whole number above 0 puts back the one it had; so does Esc.
      child: CommitTextField(
        value: '$ms',
        accept: (text) => (int.tryParse(text.trim()) ?? 0) > 0,
        onCommit: (text) {
          final v = int.parse(text.trim());
          if (v != ms) onChanged(v);
        },
        textAlign: TextAlign.right,
        keyboardType: TextInputType.number,
        style: _bodyStyle,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: EditorTheme.surfaceDarker,
          suffixText: ' ms',
          suffixStyle: _labelStyle,
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          border: OutlineInputBorder(
            borderSide: BorderSide(color: EditorTheme.borderStrong),
          ),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: EditorTheme.borderStrong),
          ),
        ),
      ),
    ),
  );
}

// The text this file draws, in the editor's theme.
TextStyle get _labelStyle =>
    TextStyle(color: EditorTheme.textMuted, fontSize: EditorMetrics.fontLabel);
TextStyle get _bodyStyle =>
    TextStyle(color: EditorTheme.textPrimary, fontSize: EditorMetrics.fontBody);

/// Builds [builder] again when the cursor — the layer and frame selected —
/// moves in a way [look] sees, not on every move: playback moves the frame
/// every few dozen milliseconds, and of a row of cells only the two
/// columns it left and reached look different.
class _OnCursor extends StatefulWidget {
  const _OnCursor({
    required this.session,
    required this.look,
    required this.builder,
  });

  final SpriteStudioSession session;

  /// What a cell shows of the cursor at layer index `layer` and frame
  /// index `frame`, as a number: a change of it is a rebuild.
  final int Function(int layer, int frame) look;

  final WidgetBuilder builder;

  @override
  State<_OnCursor> createState() => _OnCursorState();
}

class _OnCursorState extends State<_OnCursor> {
  late int _look;
  late List<VoidCallback> _stop;

  @override
  void initState() {
    super.initState();
    _look = _now();
    _stop = _watch();
  }

  int _now() => widget.look(
    widget.session.layerIndex.value,
    widget.session.frameIndex.value,
  );

  List<VoidCallback> _watch() => [
    widget.session.frameIndex.watch(_check),
    widget.session.layerIndex.watch(_check),
  ];

  void _check() {
    final now = _now();
    if (now != _look && mounted) setState(() => _look = now);
  }

  @override
  void didUpdateWidget(_OnCursor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      for (final stop in _stop) {
        stop();
      }
      _stop = _watch();
    }
    _look = _now();
  }

  @override
  void dispose() {
    for (final stop in _stop) {
      stop();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
