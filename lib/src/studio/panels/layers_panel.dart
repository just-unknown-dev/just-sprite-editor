import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_signals/just_signals.dart';
import 'package:meta/meta.dart' show internal;

import '../sprite_studio_session.dart';

/// The layers, top first as they are drawn, with visibility, lock, opacity
/// and order.
@internal
class LayersPanel extends StatefulWidget {
  const LayersPanel({super.key, required this.session});

  final SpriteStudioSession session;

  @override
  State<LayersPanel> createState() => _LayersPanelState();
}

class _LayersPanelState extends State<LayersPanel> {
  /// The opacity the layer had when the slider was grabbed: put back while
  /// the drag lasts, so the drag is one undo step from there. This panel's
  /// own — another panel's drag never sees it.
  int? _opacityBefore;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return SignalConsumer(
      signals: [s.structureRevision, s.layerIndex],
      builder: (context, _) {
        final layers = s.document.layers;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EditorSectionHeader(
              'Layers',
              padding: const EdgeInsets.fromLTRB(8, 6, 4, 2),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EditorIconButton(
                    icon: Icons.add,
                    tooltip: 'New layer',
                    onTap: s.addLayer,
                  ),
                  EditorIconButton(
                    icon: Icons.copy_all_outlined,
                    tooltip: 'Duplicate layer',
                    onTap: s.duplicateLayer,
                  ),
                  EditorIconButton(
                    icon: Icons.vertical_align_bottom,
                    tooltip: 'Merge down',
                    onTap: s.layerIndex.value > 0 ? s.mergeLayerDown : null,
                  ),
                  EditorIconButton(
                    icon: Icons.arrow_upward,
                    tooltip: 'Move up',
                    onTap: () => s.moveLayer(1),
                  ),
                  EditorIconButton(
                    icon: Icons.arrow_downward,
                    tooltip: 'Move down',
                    onTap: () => s.moveLayer(-1),
                  ),
                  EditorIconButton(
                    icon: Icons.delete_outline,
                    tooltip: 'Delete layer',
                    onTap: layers.length > 1 ? s.removeLayer : null,
                  ),
                ],
              ),
            ),
            for (var i = layers.length - 1; i >= 0; i--)
              _LayerRow(session: s, index: i),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(
                children: [
                  Text('Opacity', style: _labelStyle),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                        overlayShape: SliderComponentShape.noOverlay,
                        activeTrackColor: EditorTheme.primaryBright,
                        inactiveTrackColor: EditorTheme.borderStrong,
                        thumbColor: EditorTheme.primaryBright,
                      ),
                      child: Slider(
                        value: s.layer.opacity / 255,
                        // Live while dragging; one undo step when let go.
                        onChanged: (v) {
                          s.layer.opacity = (v * 255).round();
                          s.document.touch();
                          // No step yet, but the slider and its number
                          // follow.
                          s.changed(structure: true);
                        },
                        onChangeStart: (_) => _opacityBefore = s.layer.opacity,
                        onChangeEnd: (v) {
                          final after = (v * 255).round();
                          s.layer.opacity = _opacityBefore ?? after;
                          _opacityBefore = null;
                          final id = s.layer.id;
                          s.structural(
                            'Layer opacity',
                            (d) => d.layerById(id)?.opacity = after,
                          );
                        },
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${(s.layer.opacity / 2.55).round()}%',
                      textAlign: TextAlign.right,
                      style: _labelStyle,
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

class _LayerRow extends StatelessWidget {
  const _LayerRow({required this.session, required this.index});

  final SpriteStudioSession session;
  final int index;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final layer = s.document.layers[index];
    final active = index == s.layerIndex.value;
    return InkWell(
      onTap: () => s.layerIndex.value = index,
      onDoubleTap: () => _rename(context),
      child: Container(
        height: 26,
        color: active ? EditorTheme.selectionBg : null,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            EditorIconButton(
              icon: layer.visible ? Icons.visibility : Icons.visibility_off,
              tooltip: layer.visible ? 'Hide' : 'Show',
              onTap: () => s.structural(
                layer.visible ? 'Hide layer' : 'Show layer',
                (d) => d.layers[index].visible = !layer.visible,
              ),
            ),
            EditorIconButton(
              icon: layer.locked ? Icons.lock : Icons.lock_open,
              tooltip: layer.locked ? 'Unlock' : 'Lock',
              isActive: layer.locked,
              onTap: () => s.structural(
                layer.locked ? 'Unlock layer' : 'Lock layer',
                (d) => d.layers[index].locked = !layer.locked,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                layer.name,
                overflow: TextOverflow.ellipsis,
                style: _bodyStyle.copyWith(
                  color: layer.visible
                      ? EditorTheme.textPrimary
                      : EditorTheme.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context) async {
    final name = await showEditorPrompt(
      context,
      title: 'Rename layer',
      initial: session.document.layers[index].name,
      actionLabel: 'Rename',
    );
    if (name == null || name.isEmpty) return;
    session.structural('Rename layer', (d) => d.layers[index].name = name);
  }
}

// The text this file draws, in the editor's theme.
TextStyle get _labelStyle =>
    TextStyle(color: EditorTheme.textMuted, fontSize: EditorMetrics.fontLabel);
TextStyle get _bodyStyle =>
    TextStyle(color: EditorTheme.textPrimary, fontSize: EditorMetrics.fontBody);
