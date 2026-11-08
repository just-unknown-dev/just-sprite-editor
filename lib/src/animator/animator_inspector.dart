import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:meta/meta.dart' show internal;

import 'animator_fields.dart';
import 'animator_graph_session.dart';

/// The side panel that edits what is selected: a state — its name, clip,
/// speed, looping, timeline and blend tree — or a transition — its
/// conditions, exit time, blend and priority.
@internal
class AnimatorInspector extends StatelessWidget {
  const AnimatorInspector({
    super.key,
    required this.session,
    required this.clips,
  });

  /// The graph being edited.
  final AnimatorGraphSession session;

  /// The clips a state can play: the clip source's.
  final List<String> clips;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final g = s.graph.value;
    final sel = s.selection.value;
    final state = sel?.state == null ? null : g.stateNamed(sel!.state!);
    final index = sel?.transitionIn(g);
    final transition = index == null ? null : g.transitions[index];
    return ColoredBox(
      color: EditorTheme.menuBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorSectionHeader(
            state != null
                ? 'State'
                : transition != null
                ? 'Transition'
                : 'Inspector',
            padding: const EdgeInsets.fromLTRB(8, 6, 4, 2),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(10),
              child: state != null
                  ? _state(s, state)
                  : transition != null
                  ? _transition(s, index!, transition)
                  : Text(
                      'Select a state or an arrow.\n\nA state plays one clip. '
                      'An arrow is a way out of it, taken when all its '
                      'conditions hold. Any State leads somewhere from '
                      'wherever the machine is — a hit, a death.',
                      style: animatorLabelStyle,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _state(AnimatorGraphSession s, AnimatorState state) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      animatorLabelled(
        'Name',
        SizedBox(
          height: 26,
          child: AnimatorTextField(
            value: state.name,
            onSubmitted: (v) =>
                s.updateState(state.name, state.copyWith(name: v.trim())),
          ),
        ),
      ),
      animatorLabelled(
        'Clip',
        AnimatorChoice<String>(
          value: state.clip,
          options: ['', ...clips],
          label: (c) => c.isEmpty ? 'same as the name' : c,
          onChanged: (c) => s.updateState(state.name, state.copyWith(clip: c)),
        ),
      ),
      animatorLabelled(
        'Speed',
        SizedBox(
          height: 26,
          child: AnimatorTextField.number(
            value: '${state.speed}',
            atLeastZero: true,
            onNumber: (speed) =>
                s.updateState(state.name, state.copyWith(speed: speed)),
          ),
        ),
      ),
      animatorLabelled(
        'Loops',
        AnimatorChoice<bool?>(
          value: state.loop,
          options: const [null, true, false],
          label: (v) => v == null
              ? "the clip's own"
              : v
              ? 'yes'
              : 'no — play once',
          onChanged: (v) => s.updateState(
            state.name,
            v == null
                ? state.copyWith(clearLoop: true)
                : state.copyWith(loop: v),
          ),
        ),
      ),
      animatorLabelled(
        'Timeline',
        SizedBox(
          height: 26,
          child: Tooltip(
            message:
                'A .timeline.json the Timeline Player of the entity plays on '
                'entering this state. Exit time then waits for the timeline.',
            waitDuration: const Duration(milliseconds: 600),
            child: AnimatorTextField(
              value: state.timeline,
              onSubmitted: (v) =>
                  s.updateState(state.name, state.copyWith(timeline: v.trim())),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      _blendTree(s, state),
      const SizedBox(height: 8),
      // A Wrap, not a Row: with a large text scale the two do not fit side
      // by side, and wrapping is better than clipping.
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (s.graph.value.entryState?.name != state.name)
            TextButton(
              onPressed: () => s.setEntry(state.name),
              child: const Text('Make entry'),
            )
          else
            Text('The entry state', style: animatorLabelStyle),
          TextButton(
            onPressed: () => s.removeState(state.name),
            child: Text('Delete', style: TextStyle(color: EditorTheme.error)),
          ),
        ],
      ),
    ],
  );

  /// A state's blend tree: none (a button to add one), or its parameters
  /// and motions.
  Widget _blendTree(AnimatorGraphSession s, AnimatorState state) {
    final tree = state.blend;
    if (tree == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message:
              'Play several clips weighted by a parameter: walk to run by '
              'speed. A sprite plays the heaviest; a 3-D model blends them.',
          waitDuration: const Duration(milliseconds: 600),
          child: TextButton(
            onPressed: () => s.addBlendTree(state),
            child: const Text('Blend by a parameter'),
          ),
        ),
      );
    }
    final numbers = [
      for (final p in s.graph.value.parameters)
        if (p.type == AnimatorParameterType.float ||
            p.type == AnimatorParameterType.int)
          p.name,
    ];
    void update(AnimatorBlendTree next) =>
        s.updateState(state.name, state.copyWith(blend: next));
    Widget number(String value, void Function(double) onValue) => SizedBox(
      height: 26,
      width: 54,
      child: AnimatorTextField.number(value: value, onNumber: onValue),
    );
    final twoD = tree.type == AnimatorBlendType.twoD;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('BLEND TREE', style: animatorHeadingStyle),
        animatorLabelled(
          'Axes',
          AnimatorChoice<AnimatorBlendType>(
            value: tree.type,
            options: AnimatorBlendType.values,
            label: (t) => t == AnimatorBlendType.oneD
                ? 'one parameter'
                : 'two parameters',
            onChanged: (t) => update(
              tree.copyWith(
                type: t,
                parameterY: tree.parameterY.isEmpty ? tree.parameter : null,
              ),
            ),
          ),
        ),
        animatorLabelled(
          twoD ? 'Across' : 'By',
          AnimatorChoice<String>(
            value: tree.parameter,
            options: {...numbers, tree.parameter}.toList(),
            label: (p) => p,
            onChanged: (p) => update(tree.copyWith(parameter: p)),
          ),
        ),
        if (twoD)
          animatorLabelled(
            'Up',
            AnimatorChoice<String>(
              value: tree.parameterY,
              options: {...numbers, tree.parameterY}.toList(),
              label: (p) => p,
              onChanged: (p) => update(tree.copyWith(parameterY: p)),
            ),
          ),
        for (var i = 0; i < tree.motions.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Expanded(
                  child: AnimatorChoice<String>(
                    value: tree.motions[i].clip,
                    options: {...clips, tree.motions[i].clip}.toList(),
                    label: (c) => c.isEmpty ? '(no clip)' : c,
                    onChanged: (c) => update(
                      tree.copyWith(
                        motions: [
                          for (var k = 0; k < tree.motions.length; k++)
                            k == i
                                ? _motion(tree.motions[k], clip: c)
                                : tree.motions[k],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                if (!twoD)
                  number(
                    '${tree.motions[i].threshold}',
                    (x) => update(_withMotion(tree, i, threshold: x)),
                  )
                else ...[
                  number(
                    '${tree.motions[i].x}',
                    (x) => update(_withMotion(tree, i, x: x)),
                  ),
                  const SizedBox(width: 2),
                  number(
                    '${tree.motions[i].y}',
                    (y) => update(_withMotion(tree, i, y: y)),
                  ),
                ],
                EditorIconButton(
                  icon: Icons.close,
                  tooltip: 'Remove this motion',
                  onTap: () => update(
                    tree.copyWith(
                      motions: [
                        for (var k = 0; k < tree.motions.length; k++)
                          if (k != i) tree.motions[k],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () => update(
                tree.copyWith(
                  motions: [
                    ...tree.motions,
                    AnimatorBlendMotion(clip: state.clipName),
                  ],
                ),
              ),
              child: const Text('Add motion'),
            ),
            TextButton(
              onPressed: () =>
                  s.updateState(state.name, state.copyWith(clearBlend: true)),
              child: Text(
                'Remove blend',
                style: TextStyle(color: EditorTheme.error),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static AnimatorBlendMotion _motion(
    AnimatorBlendMotion m, {
    String? clip,
    double? threshold,
    double? x,
    double? y,
  }) => AnimatorBlendMotion(
    clip: clip ?? m.clip,
    threshold: threshold ?? m.threshold,
    x: x ?? m.x,
    y: y ?? m.y,
    speed: m.speed,
  );

  static AnimatorBlendTree _withMotion(
    AnimatorBlendTree tree,
    int i, {
    double? threshold,
    double? x,
    double? y,
  }) => tree.copyWith(
    motions: [
      for (var k = 0; k < tree.motions.length; k++)
        k == i
            ? _motion(tree.motions[k], threshold: threshold, x: x, y: y)
            : tree.motions[k],
    ],
  );

  Widget _transition(AnimatorGraphSession s, int index, AnimatorTransition t) {
    final params = s.graph.value.parameters;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${t.isFromAny ? 'Any State' : t.from}  →  ${t.to}',
          style: animatorBodyStyle.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'CONDITIONS — all must hold',
                style: animatorHeadingStyle,
              ),
            ),
            EditorIconButton(
              icon: Icons.add,
              tooltip: params.isEmpty
                  ? 'Add a parameter first'
                  : 'Add a condition',
              onTap: params.isEmpty
                  ? null
                  : () => s.updateTransition(
                      index,
                      t.copyWith(
                        conditions: [
                          ...t.conditions,
                          s.defaultConditionFor(params.first),
                        ],
                      ),
                    ),
            ),
          ],
        ),
        for (var i = 0; i < t.conditions.length; i++)
          _condition(s, index, t, i),
        if (t.conditions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('None.', style: animatorLabelStyle),
          ),
        const SizedBox(height: 10),
        InkWell(
          onTap: () => s.updateTransition(
            index,
            t.copyWith(hasExitTime: !t.hasExitTime),
          ),
          child: Row(
            children: [
              Icon(
                t.hasExitTime ? Icons.check_box : Icons.check_box_outline_blank,
                size: 14,
                color: t.hasExitTime
                    ? EditorTheme.primaryBright
                    : EditorTheme.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Wait for the clip (exit time)',
                  style: animatorBodyStyle,
                ),
              ),
            ],
          ),
        ),
        if (t.hasExitTime)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: animatorLabelled(
              'How far, 0–1',
              SizedBox(
                height: 26,
                child: AnimatorTextField.number(
                  value: '${t.exitTime}',
                  onNumber: (x) => s.updateTransition(
                    index,
                    t.copyWith(exitTime: x.clamp(0.0, 1.0)),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 6),
        animatorLabelled(
          'Blend (s)',
          SizedBox(
            height: 26,
            child: Tooltip(
              message:
                  'Seconds the old state fades into the new one. A 3-D model '
                  'crossfades; a sprite always cuts.',
              waitDuration: const Duration(milliseconds: 600),
              child: AnimatorTextField.number(
                value: '${t.duration}',
                atLeastZero: true,
                onNumber: (d) =>
                    s.updateTransition(index, t.copyWith(duration: d)),
              ),
            ),
          ),
        ),
        animatorLabelled(
          'Priority',
          SizedBox(
            height: 26,
            child: AnimatorTextField(
              value: '${t.priority}',
              accept: (v) => int.tryParse(v.trim()) != null,
              onSubmitted: (v) => s.updateTransition(
                index,
                t.copyWith(priority: int.parse(v.trim())),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => s.removeTransition(index),
            child: Text('Delete', style: TextStyle(color: EditorTheme.error)),
          ),
        ),
      ],
    );
  }

  Widget _condition(
    AnimatorGraphSession s,
    int index,
    AnimatorTransition t,
    int i,
  ) {
    final g = s.graph.value;
    final c = t.conditions[i];
    final type = g.parameterNamed(c.parameter)?.type;
    void replace(AnimatorCondition? next) => s.updateTransition(
      index,
      t.copyWith(
        conditions: [
          for (var k = 0; k < t.conditions.length; k++)
            if (k != i) t.conditions[k] else ?next,
        ],
      ),
    );
    final isNumber =
        type == AnimatorParameterType.float ||
        type == AnimatorParameterType.int;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: AnimatorChoice<String>(
              value: c.parameter,
              options: [for (final p in g.parameters) p.name],
              label: (n) => n,
              onChanged: (n) =>
                  replace(s.defaultConditionFor(g.parameterNamed(n)!)),
            ),
          ),
          if (isNumber) ...[
            const SizedBox(width: 4),
            SizedBox(
              width: 48,
              child: AnimatorChoice<AnimatorOp>(
                value: c.op,
                options: AnimatorOp.values,
                label: (o) => o.symbol,
                onChanged: (o) => replace(
                  AnimatorCondition(
                    parameter: c.parameter,
                    op: o,
                    value: c.value,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              flex: 3,
              child: SizedBox(
                height: 26,
                child: AnimatorTextField(
                  key: ValueKey('c:$index:$i:${c.value}'),
                  value: '${c.value}',
                  // A whole number stays one; what is not a number a file
                  // can hold puts back the value that was there.
                  accept: isFiniteNumber,
                  onSubmitted: (v) => replace(
                    AnimatorCondition(
                      parameter: c.parameter,
                      op: c.op,
                      value: num.parse(v.trim()),
                    ),
                  ),
                ),
              ),
            ),
          ] else if (type == AnimatorParameterType.bool) ...[
            const SizedBox(width: 4),
            Expanded(
              flex: 3,
              child: AnimatorChoice<bool>(
                value: c.value == true,
                options: const [true, false],
                label: (v) => v ? 'is true' : 'is false',
                onChanged: (v) => replace(
                  AnimatorCondition(parameter: c.parameter, value: v),
                ),
              ),
            ),
          ] else
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text('is set', style: animatorLabelStyle),
              ),
            ),
          EditorIconButton(
            icon: Icons.close,
            tooltip: 'Remove',
            onTap: () => replace(null),
          ),
        ],
      ),
    );
  }
}
