import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_signals/just_signals.dart';
import 'package:meta/meta.dart' show internal;

import '../sprite_studio_session.dart';

@internal
IconData toolIcon(StudioTool tool) => switch (tool) {
  StudioTool.pencil => Icons.edit,
  StudioTool.eraser => Icons.auto_fix_normal,
  StudioTool.fill => Icons.format_color_fill,
  StudioTool.picker => Icons.colorize,
  StudioTool.line => Icons.show_chart,
  StudioTool.rectangle => Icons.crop_square,
  StudioTool.ellipse => Icons.circle_outlined,
  StudioTool.select => Icons.highlight_alt,
  StudioTool.move => Icons.open_with,
};

/// The tools, in a column down the left edge.
@internal
class ToolStrip extends StatelessWidget {
  const ToolStrip({super.key, required this.session});

  final SpriteStudioSession session;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    color: EditorTheme.menuBg,
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: SignalBuilder<StudioTool>(
      signal: session.tool,
      builder: (context, current, _) => Column(
        children: [
          for (final tool in StudioTool.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: EditorIconButton(
                icon: toolIcon(tool),
                tooltip: '${tool.label}  (${tool.key})',
                isActive: tool == current,
                size: 30,
                onTap: () => session.tool.value = tool,
              ),
            ),
        ],
      ),
    ),
  );
}
