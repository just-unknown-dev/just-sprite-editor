import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_signals/just_signals.dart';
import 'package:meta/meta.dart' show internal;

import '../../document/document.dart';
import '../sprite_studio_session.dart';
import '../studio_canvas.dart';

/// Primary and secondary colour, an HSV picker for the primary, and the
/// sprite's palette.
@internal
class ColorPanel extends StatelessWidget {
  const ColorPanel({super.key, required this.session});

  final SpriteStudioSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return SignalConsumer(
      signals: [s.primary, s.secondary, s.structureRevision],
      builder: (context, _) {
        final hsv = HSVColor.fromColor(Color(s.primary.value));
        void set(HSVColor next) => s.primary.value = next.toColor().toARGB32();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EditorSectionHeader(
              'Colour',
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 2),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EditorIconButton(
                    icon: Icons.swap_horiz,
                    tooltip: 'Swap colours  (X)',
                    onTap: s.swapColors,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _Swatch(
                        color: s.primary.value,
                        size: 30,
                        tooltip: 'Primary',
                      ),
                      const SizedBox(width: 4),
                      _Swatch(
                        color: s.secondary.value,
                        size: 22,
                        tooltip: 'Secondary (right button)',
                        onTap: s.swapColors,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HexField(
                          key: ValueKey(s.primary.value),
                          color: s.primary.value,
                          onChanged: (c) => s.primary.value = c,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _GradientSlider(
                    label: 'H',
                    value: hsv.hue / 360,
                    colors: [
                      for (var h = 0; h <= 360; h += 60)
                        HSVColor.fromAHSV(
                          1,
                          h.toDouble() % 360,
                          1,
                          1,
                        ).toColor(),
                    ],
                    onChanged: (v) =>
                        set(hsv.withHue((v * 360).clamp(0, 359.9))),
                  ),
                  _GradientSlider(
                    label: 'S',
                    value: hsv.saturation,
                    colors: [
                      hsv.withSaturation(0).withAlpha(1).toColor(),
                      hsv.withSaturation(1).withAlpha(1).toColor(),
                    ],
                    onChanged: (v) => set(hsv.withSaturation(v)),
                  ),
                  _GradientSlider(
                    label: 'V',
                    value: hsv.value,
                    colors: [
                      Colors.black,
                      hsv.withValue(1).withAlpha(1).toColor(),
                    ],
                    onChanged: (v) => set(hsv.withValue(v)),
                  ),
                  _GradientSlider(
                    label: 'A',
                    value: hsv.alpha,
                    colors: [
                      hsv.withAlpha(0).toColor(),
                      hsv.withAlpha(1).toColor(),
                    ],
                    onChanged: (v) => set(hsv.withAlpha(v)),
                  ),
                ],
              ),
            ),
            EditorSectionHeader(
              'Palette',
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 2),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PopupMenuButton<NamedPalette>(
                    tooltip: 'Load a preset palette',
                    color: EditorTheme.panelRaised,
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.palette_outlined,
                      size: 14,
                      color: EditorTheme.textPrimary,
                    ),
                    itemBuilder: (context) => [
                      for (final p in Palettes.presets)
                        PopupMenuItem(
                          value: p,
                          height: 28,
                          child: Text(
                            '${p.name}  (${p.colors.length})',
                            style: _bodyStyle,
                          ),
                        ),
                    ],
                    onSelected: (p) => s.structural(
                      'Load palette',
                      (d) => d.palette
                        ..clear()
                        ..addAll(p.colors),
                    ),
                  ),
                  EditorIconButton(
                    icon: Icons.add,
                    tooltip: 'Add the primary colour to the palette',
                    onTap: () {
                      if (s.document.palette.contains(s.primary.value)) return;
                      s.structural(
                        'Add colour',
                        (d) => d.palette.add(s.primary.value),
                      );
                    },
                  ),
                  EditorIconButton(
                    icon: Icons.auto_awesome_outlined,
                    tooltip: 'Palette from the colours in this sprite',
                    onTap: () => s.structural('Palette from sprite', (d) {
                      final used = Palettes.fromPixels([
                        for (final l in d.layers)
                          for (final f in d.frames) ?d.cel(l.id, f.id),
                      ]);
                      d.palette
                        ..clear()
                        ..addAll(used);
                    }),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: s.document.palette.isEmpty
                  ? Text(
                      'No colours yet. Load a preset, or add the ones you use.',
                      style: _labelStyle,
                    )
                  : Wrap(
                      spacing: 2,
                      runSpacing: 2,
                      children: [
                        for (final c in s.document.palette)
                          _Swatch(
                            color: c,
                            size: 18,
                            selected: c == s.primary.value,
                            tooltip: Argb.toHex(c),
                            onTap: () => s.primary.value = c,
                            onSecondaryTap: () => s.secondary.value = c,
                            onLongPress: () => s.structural(
                              'Remove colour',
                              (d) => d.palette.remove(c),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.size,
    required this.tooltip,
    this.selected = false,
    this.onTap,
    this.onSecondaryTap,
    this.onLongPress,
  });

  final int color;
  final double size;
  final String tooltip;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 500),
    child: GestureDetector(
      onTap: onTap,
      onSecondaryTap: onSecondaryTap,
      onLongPress: onLongPress,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          // A light ground shows a translucent colour for what it is.
          color: CanvasColors.checkerLight,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: selected ? Colors.white : EditorTheme.borderStrong,
            width: selected ? 2 : 1,
          ),
        ),
        foregroundDecoration: BoxDecoration(
          color: Color(color),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    ),
  );
}

class _HexField extends StatelessWidget {
  const _HexField({super.key, required this.color, required this.onChanged});

  final int color;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 26,
    // Kept on Enter or on leaving the field — Tab, a click elsewhere. What
    // is not a colour puts back the one it had; so does Esc.
    child: CommitTextField(
      value: Argb.toHex(color),
      accept: (text) => Argb.parseHex(text) != null,
      onCommit: (text) => onChanged(Argb.parseHex(text)!),
      style: TextStyle(
        color: EditorTheme.textPrimary,
        fontSize: 11,
        fontFamily: 'monospace',
      ),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: EditorTheme.surfaceDarker,
        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        border: OutlineInputBorder(
          borderSide: BorderSide(color: EditorTheme.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: EditorTheme.borderStrong),
        ),
      ),
    ),
  );
}

class _GradientSlider extends StatelessWidget {
  const _GradientSlider({
    required this.label,
    required this.value,
    required this.colors,
    required this.onChanged,
  });

  final String label;
  final double value;
  final List<Color> colors;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      children: [
        SizedBox(width: 12, child: Text(label, style: _labelStyle)),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              void at(Offset p) =>
                  onChanged((p.dx / box.maxWidth).clamp(0.0, 1.0));
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => at(d.localPosition),
                onHorizontalDragUpdate: (d) => at(d.localPosition),
                child: SizedBox(
                  height: 14,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: CanvasColors.checkerLight,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: EditorTheme.borderStrong),
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(3),
                              gradient: LinearGradient(colors: colors),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: (value.clamp(0.0, 1.0) * box.maxWidth) - 3,
                        top: -2,
                        bottom: -2,
                        child: Container(
                          width: 6,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(2),
                            border: Border.all(color: Colors.black54),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

// ── Layers ───────────────────────────────────────────────────────────────────

// The text this file draws, in the editor's theme.
TextStyle get _labelStyle =>
    TextStyle(color: EditorTheme.textMuted, fontSize: EditorMetrics.fontLabel);
TextStyle get _bodyStyle =>
    TextStyle(color: EditorTheme.textPrimary, fontSize: EditorMetrics.fontBody);
