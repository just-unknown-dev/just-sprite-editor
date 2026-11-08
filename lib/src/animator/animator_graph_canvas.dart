import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:meta/meta.dart' show internal;

import 'animator_fields.dart';
import 'animator_graph_selection.dart';
import 'animator_graph_session.dart';

/// The graph itself: states as nodes, transitions as arrows. Drag the
/// background to pan, drag a node to arrange it, double-click to add a
/// state, and the arrow button on a node starts a transition.
@internal
class AnimatorGraphCanvas extends StatefulWidget {
  const AnimatorGraphCanvas({
    super.key,
    required this.session,
    this.live,
    this.toast,
  });

  /// The graph shown.
  final AnimatorGraphSession session;

  /// The state a running game is in, lit; null when none is running.
  final String? live;

  /// A message shown over the foot of the canvas for a moment.
  final String? toast;

  /// A state's node.
  static const Size nodeSize = Size(132, 44);

  @override
  State<AnimatorGraphCanvas> createState() => AnimatorGraphCanvasState();
}

/// The canvas's state: the pan, and a transition being drawn.
@internal
class AnimatorGraphCanvasState extends State<AnimatorGraphCanvas> {
  /// A transition being drawn: the node it starts from.
  String? _linkFrom;
  Offset _pan = const Offset(40, 30);

  static const String _entry = AnimatorGraphSession.entryNode;

  /// Stops drawing a transition. False when none was being drawn.
  bool cancelLink() {
    if (_linkFrom == null) return false;
    setState(() => _linkFrom = null);
    return true;
  }

  /// Where a node sits on the canvas, before panning. Entry and Any State
  /// are fixed at the left; states are where the author put them.
  Rect rectOf(String node, AnimatorGraph g) {
    if (node == _entry) return const Offset(16, 24) & const Size(84, 30);
    if (node == AnimatorTransition.anyState) {
      return const Offset(16, 96) & const Size(84, 30);
    }
    final s = g.stateNamed(node);
    return Offset(s?.x ?? 0, s?.y ?? 0) & AnimatorGraphCanvas.nodeSize;
  }

  void _tapNode(String node) {
    final s = widget.session;
    final from = _linkFrom;
    if (from != null) {
      setState(() => _linkFrom = null);
      if (node != _entry && node != AnimatorTransition.anyState) {
        if (from == _entry) {
          s.setEntry(node);
        } else {
          s.addTransition(from, node);
        }
      }
      return;
    }
    if (node != _entry && node != AnimatorTransition.anyState) {
      s.selection.value = AnimatorGraphSelection.state(node);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final g = s.graph.value;
    final nodes = [
      _entry,
      AnimatorTransition.anyState,
      for (final state in g.states) state.name,
    ];
    final toast = widget.toast;
    return ClipRect(
      child: Stack(
        children: [
          // The background: pans the graph, and a double-click adds a state.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => setState(() => _pan += d.delta),
              onTapUp: (d) {
                final hit = _transitionAt(d.localPosition - _pan, g);
                setState(() => _linkFrom = null);
                s.selection.value = hit == null
                    ? null
                    : AnimatorGraphSelection.of(g.transitions[hit]);
              },
              onDoubleTapDown: (d) {
                final at = d.localPosition - _pan;
                s.addState(
                  at.dx - AnimatorGraphCanvas.nodeSize.width / 2,
                  at.dy - AnimatorGraphCanvas.nodeSize.height / 2,
                );
              },
              child: CustomPaint(
                painter: _ArrowPainter(
                  graph: g,
                  pan: _pan,
                  rectOf: (n) => rectOf(n, g),
                  selected: s.selection.value?.transitionIn(g),
                ),
              ),
            ),
          ),
          for (final node in nodes) _node(s, node),
          Positioned(
            left: 12,
            bottom: 10,
            child: Text(
              _linkFrom != null
                  ? 'Click the state this leads to  ·  Esc to cancel'
                  : 'Double-click to add a state  ·  drag to arrange  ·  '
                        'the arrow button on a node starts a transition',
              style: animatorLabelStyle,
            ),
          ),
          if (toast != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 34,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: EditorTheme.panelRaised,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: EditorTheme.borderStrong),
                  ),
                  child: Text(toast, style: animatorBodyStyle),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _node(AnimatorGraphSession s, String node) {
    final g = s.graph.value;
    final rect = rectOf(node, g).shift(_pan);
    final isSpecial = node == _entry || node == AnimatorTransition.anyState;
    final state = isSpecial ? null : g.stateNamed(node);
    final selected = s.selection.value?.state == node;
    final live = widget.live != null && widget.live == node;
    final linking = _linkFrom == node;
    final color = node == _entry
        ? const Color(0xFF7DE6B1)
        : node == AnimatorTransition.anyState
        ? const Color(0xFF6FA8F5)
        : EditorTheme.primaryBright;
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: GestureDetector(
        onTap: () => _tapNode(node),
        // From where the node is now, not where it was at the last build:
        // several moves can arrive before the next one.
        onPanUpdate: state == null
            ? null
            : (d) {
                final now = s.graph.value.stateNamed(node);
                if (now == null) return;
                s.moveState(
                  node,
                  now.x + d.delta.dx,
                  now.y + d.delta.dy,
                  commit: false,
                );
              },
        onPanEnd: state == null
            ? null
            : (_) {
                final now = s.graph.value.stateNamed(node);
                if (now != null) s.moveState(node, now.x, now.y, commit: true);
              },
        onPanCancel: state == null ? null : () => s.endMove(node),
        child: Container(
          decoration: BoxDecoration(
            color: live
                ? const Color(0xFF1F4A36)
                : selected
                ? EditorTheme.selectionBg
                : EditorTheme.panelRaised,
            borderRadius: BorderRadius.circular(isSpecial ? 15 : 7),
            border: Border.all(
              color: live
                  ? const Color(0xFF7DE6B1)
                  : selected || linking
                  ? color
                  : EditorTheme.borderStrong,
              width: live || selected || linking ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.only(left: 10, right: 2),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      node == _entry
                          ? 'Entry'
                          : node == AnimatorTransition.anyState
                          ? 'Any State'
                          : node,
                      overflow: TextOverflow.ellipsis,
                      style: animatorBodyStyle.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isSpecial ? color : EditorTheme.textPrimary,
                      ),
                    ),
                    if (state != null && state.clip.isNotEmpty)
                      Text(
                        '▶ ${state.clip}',
                        overflow: TextOverflow.ellipsis,
                        style: animatorLabelStyle,
                      ),
                  ],
                ),
              ),
              EditorIconButton(
                icon: Icons.arrow_right_alt,
                tooltip: node == _entry
                    ? 'Choose the entry state'
                    : 'Start a transition from here',
                size: 22,
                isActive: linking,
                onTap: () => setState(() => _linkFrom = linking ? null : node),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The transition whose arrow passes within a few pixels of [at].
  int? _transitionAt(Offset at, AnimatorGraph g) {
    for (var i = g.transitions.length - 1; i >= 0; i--) {
      final t = g.transitions[i];
      if (g.stateNamed(t.to) == null) continue;
      if (!t.isFromAny && g.stateNamed(t.from) == null) continue;
      final line = _arrowBetween(rectOf(t.from, g), rectOf(t.to, g));
      if (_distanceToSegment(at, line.$1, line.$2) <= 7) return i;
    }
    return null;
  }

  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(
      0.0,
      1.0,
    );
    return (p - (a + ab * t)).distance;
  }
}

/// The line an arrow follows between two nodes: edge to edge, nudged to one
/// side so A→B and B→A do not lie on top of each other.
(Offset, Offset) _arrowBetween(Rect from, Rect to) {
  final d = to.center - from.center;
  final length = d.distance;
  if (length < 1) return (from.center, to.center);
  final unit = d / length;
  final side = Offset(-unit.dy, unit.dx) * 7;
  Offset edge(Rect r, Offset towards) {
    final sx = towards.dx == 0
        ? double.infinity
        : (r.width / 2) / towards.dx.abs();
    final sy = towards.dy == 0
        ? double.infinity
        : (r.height / 2) / towards.dy.abs();
    return r.center + towards * math.min(sx, sy);
  }

  return (edge(from, unit) + side, edge(to, -unit) + side);
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter({
    required this.graph,
    required this.pan,
    required this.rectOf,
    required this.selected,
  });

  final AnimatorGraph graph;
  final Offset pan;
  final Rect Function(String node) rectOf;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    // A dotted ground, so panning can be felt.
    final dot = Paint()..color = const Color(0x22FFFFFF);
    for (var x = pan.dx % 24; x < size.width; x += 24) {
      for (var y = pan.dy % 24; y < size.height; y += 24) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
    canvas.translate(pan.dx, pan.dy);

    final entry = graph.entryState;
    if (entry != null) {
      _arrow(
        canvas,
        rectOf(AnimatorGraphSession.entryNode),
        rectOf(entry.name),
        const Color(0xFF7DE6B1),
        2,
      );
    }
    for (var i = 0; i < graph.transitions.length; i++) {
      final t = graph.transitions[i];
      if (graph.stateNamed(t.to) == null) continue;
      if (!t.isFromAny && graph.stateNamed(t.from) == null) continue;
      final isSelected = i == selected;
      _arrow(
        canvas,
        rectOf(t.from),
        rectOf(t.to),
        isSelected
            ? EditorTheme.primaryBright
            : t.isFromAny
            ? const Color(0xFF6FA8F5)
            : EditorTheme.textMuted,
        isSelected ? 2.5 : 1.5,
        // A badge for "waits for the clip" and for how many conditions.
        label: [
          if (t.hasExitTime) '⏱',
          if (t.conditions.isNotEmpty) '${t.conditions.length}',
        ].join(' '),
      );
    }
  }

  void _arrow(
    Canvas canvas,
    Rect from,
    Rect to,
    Color color,
    double width, {
    String label = '',
  }) {
    final (a, b) = _arrowBetween(from, to);
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    canvas.drawLine(a, b, paint);
    final d = b - a;
    if (d.distance < 1) return;
    final unit = d / d.distance;
    final normal = Offset(-unit.dy, unit.dx);
    final head = Path()
      ..moveTo(b.dx, b.dy)
      ..lineTo(
        (b - unit * 9 + normal * 4.5).dx,
        (b - unit * 9 + normal * 4.5).dy,
      )
      ..lineTo(
        (b - unit * 9 - normal * 4.5).dx,
        (b - unit * 9 - normal * 4.5).dy,
      )
      ..close();
    canvas.drawPath(head, Paint()..color = color);
    if (label.isEmpty) return;
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final mid = (a + b) / 2 + normal * 9;
    text
      ..paint(canvas, mid - Offset(text.width / 2, text.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.graph != graph || old.pan != pan || old.selected != selected;
}
