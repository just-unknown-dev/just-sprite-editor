import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_signals/just_signals.dart';
import 'package:meta/meta.dart' show internal;

import '../../document/document.dart';
import 'tool_strip.dart';
import '../sprite_studio_session.dart';

/// What the active tool can be set to: brush size, pixel-perfect, symmetry,
/// filled shapes, contiguous fill.
@internal
class ToolOptionsBar extends StatelessWidget {
  const ToolOptionsBar({super.key, required this.session});

  final SpriteStudioSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return SignalConsumer(
      signals: [
        s.tool,
        s.brushSize,
        s.pixelPerfect,
        s.symmetry,
        s.filledShapes,
        s.contiguousFill,
        s.showGrid,
        s.zoom,
      ],
      builder: (context, _) {
        final tool = s.tool.value;
        final draws = switch (tool) {
          StudioTool.pencil ||
          StudioTool.eraser ||
          StudioTool.line ||
          StudioTool.rectangle ||
          StudioTool.ellipse => true,
          _ => false,
        };
        final isShape =
            tool == StudioTool.rectangle || tool == StudioTool.ellipse;
        return Container(
          height: 32,
          color: EditorTheme.panelRaised,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Icon(toolIcon(tool), size: 14, color: EditorTheme.primaryBright),
              const SizedBox(width: 6),
              Text(tool.label, style: _bodyStyle),
              const SizedBox(width: 14),
              if (draws) ...[
                Text('Size', style: _labelStyle),
                EditorIconButton(
                  icon: Icons.remove,
                  tooltip: 'Smaller brush  ([)',
                  onTap: () =>
                      s.brushSize.value = (s.brushSize.value - 1).clamp(1, 32),
                ),
                SizedBox(
                  width: 18,
                  child: Text(
                    '${s.brushSize.value}',
                    textAlign: TextAlign.center,
                    style: _bodyStyle,
                  ),
                ),
                EditorIconButton(
                  icon: Icons.add,
                  tooltip: 'Larger brush  (])',
                  onTap: () =>
                      s.brushSize.value = (s.brushSize.value + 1).clamp(1, 32),
                ),
                const SizedBox(width: 8),
              ],
              if (tool == StudioTool.pencil || tool == StudioTool.eraser)
                _Toggle(
                  label: 'Pixel-perfect',
                  tooltip: 'Keep one-pixel lines free of doubled corners',
                  value: s.pixelPerfect.value,
                  onChanged: (v) => s.pixelPerfect.value = v,
                ),
              if (isShape)
                _Toggle(
                  label: 'Filled',
                  tooltip: 'Fill the shape instead of outlining it',
                  value: s.filledShapes.value,
                  onChanged: (v) => s.filledShapes.value = v,
                ),
              if (tool == StudioTool.fill)
                _Toggle(
                  label: 'Contiguous',
                  tooltip: 'Off: fill every pixel of that colour in the cel',
                  value: s.contiguousFill.value,
                  onChanged: (v) => s.contiguousFill.value = v,
                ),
              if (draws) ...[
                const SizedBox(width: 8),
                Text('Mirror', style: _labelStyle),
                for (final (mode, icon, tip) in const [
                  (Symmetry.horizontal, Icons.flip, 'Mirror left–right'),
                  (
                    Symmetry.vertical,
                    Icons.flip_camera_android,
                    'Mirror top–bottom',
                  ),
                ])
                  EditorIconButton(
                    icon: icon,
                    tooltip: tip,
                    isActive:
                        s.symmetry.value == mode ||
                        s.symmetry.value == Symmetry.both,
                    onTap: () =>
                        s.symmetry.value = _toggleAxis(s.symmetry.value, mode),
                  ),
              ],
              const Spacer(),
              EditorIconButton(
                icon: Icons.grid_on,
                tooltip: 'Pixel grid',
                isActive: s.showGrid.value,
                onTap: () => s.showGrid.value = !s.showGrid.value,
              ),
              EditorIconButton(
                icon: Icons.zoom_out,
                tooltip: 'Zoom out  (-)',
                onTap: () => s.zoomBy(-1),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  '${(s.zoom.value * 100).round()}%',
                  textAlign: TextAlign.center,
                  style: _labelStyle,
                ),
              ),
              EditorIconButton(
                icon: Icons.zoom_in,
                tooltip: 'Zoom in  (+)',
                onTap: () => s.zoomBy(1),
              ),
            ],
          ),
        );
      },
    );
  }

  static Symmetry _toggleAxis(Symmetry now, Symmetry axis) {
    var h = now == Symmetry.horizontal || now == Symmetry.both;
    var v = now == Symmetry.vertical || now == Symmetry.both;
    if (axis == Symmetry.horizontal) h = !h;
    if (axis == Symmetry.vertical) v = !v;
    return h && v
        ? Symmetry.both
        : h
        ? Symmetry.horizontal
        : v
        ? Symmetry.vertical
        : Symmetry.none;
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.label,
    required this.tooltip,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String tooltip;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 400),
    child: InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              value ? Icons.check_box : Icons.check_box_outline_blank,
              size: 13,
              color: value ? EditorTheme.primaryBright : EditorTheme.textMuted,
            ),
            const SizedBox(width: 4),
            Text(label, style: _labelStyle),
          ],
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
