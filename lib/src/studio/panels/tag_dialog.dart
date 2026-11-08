import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:meta/meta.dart' show internal;

import '../../document/document.dart';
import '../sprite_studio_session.dart';

/// The tag editor: name, range, direction, whether it loops, and its events.
@internal
Future<void> editTag(
  BuildContext context,
  SpriteStudioSession s,
  int index,
) async {
  final tag = s.document.tags[index];
  final result = await showDialog<_TagEdit>(
    context: context,
    builder: (context) => _TagDialog(tag: tag),
  );
  if (result == null) return;
  if (result.delete) {
    s.structural('Delete tag', (d) => d.tags.removeAt(index));
    return;
  }

  final last = s.document.frames.length - 1;
  final a = ((int.tryParse(result.from.trim()) ?? tag.from + 1) - 1).clamp(
    0,
    last,
  );
  final b = ((int.tryParse(result.to.trim()) ?? tag.to + 1) - 1).clamp(0, last);
  final parsed = <SpriteEvent>[
    for (final part in result.events.split(','))
      if (part.contains(':'))
        SpriteEvent(
          timeMs: int.tryParse(part.split(':').first.trim()) ?? 0,
          name: part.substring(part.indexOf(':') + 1).trim(),
        ),
  ]..sort((x, y) => x.timeMs.compareTo(y.timeMs));
  final wanted = result.name.trim().isEmpty ? tag.name : result.name.trim();
  final taken = s.document.tags.any((t) => t != tag && t.name == wanted);
  if (taken) s.say('Another tag is already called "$wanted".');
  s.structural('Edit tag', (d) {
    d.tags[index]
      ..name = taken ? tag.name : wanted
      ..from = a < b ? a : b
      ..to = a < b ? b : a
      ..direction = result.direction
      ..loop = result.loop
      ..events = parsed.where((e) => e.name.isNotEmpty).toList();
  });
}

/// What the tag dialog was left with: its fields as typed, or Delete.
class _TagEdit {
  const _TagEdit({
    this.delete = false,
    this.name = '',
    this.from = '',
    this.to = '',
    this.events = '',
    this.direction = TagDirection.forward,
    this.loop = true,
  });

  final bool delete;
  final String name;
  final String from;
  final String to;
  final String events;
  final TagDirection direction;
  final bool loop;
}

/// The tag dialog. It owns its fields' controllers, so they go when it
/// does — after its closing animation, not before.
class _TagDialog extends StatefulWidget {
  const _TagDialog({required this.tag});

  final SpriteTag tag;

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.tag.name,
  );
  late final TextEditingController _from = TextEditingController(
    text: '${widget.tag.from + 1}',
  );
  late final TextEditingController _to = TextEditingController(
    text: '${widget.tag.to + 1}',
  );
  late final TextEditingController _events = TextEditingController(
    text: [
      for (final e in widget.tag.events) '${e.timeMs}:${e.name}',
    ].join(', '),
  );
  late TagDirection _direction = widget.tag.direction;
  late bool _loop = widget.tag.loop;

  @override
  void dispose() {
    _name.dispose();
    _from.dispose();
    _to.dispose();
    _events.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: EditorTheme.menuBg,
    title: Text('Tag', style: _bodyStyle.copyWith(fontSize: 13)),
    content: SizedBox(
      width: 300,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field('Name — the clip the game plays', _name),
          Row(
            children: [
              Expanded(child: _field('From frame', _from)),
              const SizedBox(width: 8),
              Expanded(child: _field('To frame', _to)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final d in TagDirection.values)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: ChoiceChip(
                    label: Text(d.name, style: _labelStyle),
                    selected: _direction == d,
                    onSelected: (_) => setState(() => _direction = d),
                  ),
                ),
            ],
          ),
          CheckboxListTile(
            value: _loop,
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text('Loops', style: _bodyStyle),
            subtitle: Text(
              'Off for a jump or a hit: it plays once and holds.',
              style: _labelStyle,
            ),
            onChanged: (v) => setState(() => _loop = v ?? true),
          ),
          _field('Events — "120:step, 300:land" (ms:name)', _events),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () =>
            Navigator.of(context).pop(const _TagEdit(delete: true)),
        child: Text('Delete tag', style: TextStyle(color: EditorTheme.error)),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(
          _TagEdit(
            name: _name.text,
            from: _from.text,
            to: _to.text,
            events: _events.text,
            direction: _direction,
            loop: _loop,
          ),
        ),
        child: const Text('OK'),
      ),
    ],
  );
}

Widget _field(String label, TextEditingController controller) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: TextField(
    controller: controller,
    style: _bodyStyle,
    decoration: InputDecoration(
      labelText: label,
      labelStyle: _labelStyle,
      isDense: true,
    ),
  ),
);

// The text this file draws, in the editor's theme.
TextStyle get _labelStyle =>
    TextStyle(color: EditorTheme.textMuted, fontSize: EditorMetrics.fontLabel);
TextStyle get _bodyStyle =>
    TextStyle(color: EditorTheme.textPrimary, fontSize: EditorMetrics.fontBody);
