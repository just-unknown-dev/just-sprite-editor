import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:meta/meta.dart' show internal;

import 'animator_fields.dart';
import 'animator_graph_session.dart';

/// The graph's parameters: each one's name, type, default and binding.
@internal
class AnimatorParametersPanel extends StatelessWidget {
  const AnimatorParametersPanel({super.key, required this.session});

  /// The graph whose parameters these are.
  final AnimatorGraphSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final parameters = s.graph.value.parameters;
    return ColoredBox(
      color: EditorTheme.menuBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorSectionHeader(
            'Parameters',
            padding: const EdgeInsets.fromLTRB(8, 6, 4, 2),
            trailing: EditorIconButton(
              icon: Icons.add,
              tooltip: 'New parameter',
              onTap: s.addParameter,
            ),
          ),
          Expanded(
            child: parameters.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      'Parameters are what transitions test: a speed, '
                      'whether the character is on the ground, a "jumped" '
                      'trigger. Bind one to the entity and it fills itself '
                      'in; otherwise the game sets it.',
                      style: animatorLabelStyle,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      for (final p in parameters)
                        _ParameterCard(session: s, parameter: p),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ParameterCard extends StatelessWidget {
  const _ParameterCard({required this.session, required this.parameter});

  final AnimatorGraphSession session;
  final AnimatorParameter parameter;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final p = parameter;
    final bindings = ['', ...s.bindings.ids];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: EditorTheme.panelRaised,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 26,
                  child: AnimatorTextField(
                    key: ValueKey('p:${p.name}'),
                    value: p.name,
                    onSubmitted: (v) =>
                        s.updateParameter(p.name, p.copyWith(name: v.trim())),
                  ),
                ),
              ),
              EditorIconButton(
                icon: Icons.close,
                tooltip: 'Remove (and its conditions)',
                onTap: () => s.removeParameter(p.name),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: AnimatorChoice<AnimatorParameterType>(
                  value: p.type,
                  options: AnimatorParameterType.values,
                  label: (t) => t.name,
                  onChanged: (t) => s.changeParameterType(p.name, t),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: AnimatorChoice<String>(
                  value: p.binding ?? '',
                  options: bindings,
                  label: (b) => b.isEmpty ? 'set by the game' : '⇠ $b',
                  onChanged: (b) => s.updateParameter(
                    p.name,
                    b.isEmpty
                        ? p.copyWith(clearBinding: true)
                        : p.copyWith(binding: b),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          animatorLabelled(
            'Starts at',
            _DefaultField(session: s, parameter: p),
          ),
        ],
      ),
    );
  }
}

/// What a parameter starts at: a number for a number, true or false for a
/// bool or a trigger.
class _DefaultField extends StatelessWidget {
  const _DefaultField({required this.session, required this.parameter});

  final AnimatorGraphSession session;
  final AnimatorParameter parameter;

  @override
  Widget build(BuildContext context) {
    final p = parameter;
    final start = p.initialValue;
    if (start is bool) {
      return AnimatorChoice<bool>(
        value: start,
        options: const [false, true],
        label: (v) => v ? 'true' : 'false',
        onChanged: (v) => session.setParameterDefault(p.name, v ? true : null),
      );
    }
    return SizedBox(
      height: 26,
      child: AnimatorTextField.number(
        key: ValueKey('d:${p.name}:$start'),
        value: '$start',
        onNumber: (v) => session.setParameterDefault(
          p.name,
          v == 0
              ? null
              : p.type == AnimatorParameterType.int
              ? v.truncate()
              : v,
        ),
      ),
    );
  }
}
