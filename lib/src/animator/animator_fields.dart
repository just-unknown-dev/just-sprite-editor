/// The fields the animator's panels are built from: a typed field, a
/// choice, a labelled row — in the editor's look.
library;

import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:meta/meta.dart' show internal;

/// Whether [text] reads as a number a file can hold — not `Infinity`,
/// `NaN` or `1e400`, which read as numbers but no JSON can store — and,
/// with [atLeastZero], not below 0.
@internal
bool isFiniteNumber(String text, {bool atLeastZero = false}) {
  final v = double.tryParse(text.trim());
  return v != null && v.isFinite && (!atLeastZero || v >= 0);
}

/// A one-line field, kept on Enter or on leaving it — Tab, a click
/// elsewhere — as every typed field in the editor is; Esc puts back what
/// was there. Text [accept] refuses is not kept: the field shows what it
/// had again.
@internal
class AnimatorTextField extends StatelessWidget {
  const AnimatorTextField({
    super.key,
    required this.value,
    required this.onSubmitted,
    this.hint,
    this.accept,
  });

  /// The text shown.
  final String value;

  /// What the field says while empty.
  final String? hint;

  /// Called with the text kept.
  final ValueChanged<String> onSubmitted;

  /// Whether typed text may be kept; any text when null.
  final bool Function(String text)? accept;

  /// A field for a number a file can hold ([isFiniteNumber]): what is not
  /// one puts back the number that was there.
  factory AnimatorTextField.number({
    Key? key,
    required String value,
    required ValueChanged<double> onNumber,
    bool atLeastZero = false,
  }) => AnimatorTextField(
    key: key,
    value: value,
    accept: (t) => isFiniteNumber(t, atLeastZero: atLeastZero),
    onSubmitted: (t) => onNumber(double.parse(t.trim())),
  );

  @override
  Widget build(BuildContext context) => CommitTextField(
    value: value,
    onCommit: onSubmitted,
    accept: accept,
    style: animatorBodyStyle,
    decoration: editorFieldDecoration(
      hint: hint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    ),
  );
}

/// A drop-down of [options], showing [value].
@internal
class AnimatorChoice<T> extends StatelessWidget {
  const AnimatorChoice({
    super.key,
    required this.value,
    required this.options,
    required this.label,
    required this.onChanged,
  });

  /// The option shown.
  final T value;

  /// What can be picked, in order.
  final List<T> options;

  /// How an option reads.
  final String Function(T) label;

  /// Called with the option picked.
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: '',
    color: EditorTheme.panelRaised,
    padding: EdgeInsets.zero,
    onSelected: onChanged,
    itemBuilder: (context) => [
      for (final o in options)
        PopupMenuItem(
          value: o,
          height: 28,
          child: Text(label(o), style: animatorBodyStyle),
        ),
    ],
    child: Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: EditorTheme.surfaceDarker,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: EditorTheme.borderStrong),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label(value),
              overflow: TextOverflow.ellipsis,
              style: animatorBodyStyle,
            ),
          ),
          Icon(Icons.arrow_drop_down, size: 14, color: EditorTheme.textMuted),
        ],
      ),
    ),
  );
}

/// [child] with [label] before it, in a column of such rows.
@internal
Widget animatorLabelled(String label, Widget child) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: Row(
    children: [
      SizedBox(width: 76, child: Text(label, style: animatorLabelStyle)),
      Expanded(child: child),
    ],
  ),
);

/// A caption over a group in a panel: `BLEND TREE`, `CONDITIONS`.
@internal
TextStyle get animatorHeadingStyle => TextStyle(
  color: EditorTheme.textMuted,
  fontSize: EditorMetrics.fontCaption,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.6,
);

/// A label, a hint: text that stays in the background.
@internal
TextStyle get animatorLabelStyle =>
    TextStyle(color: EditorTheme.textMuted, fontSize: EditorMetrics.fontLabel);

/// A name, a value.
@internal
TextStyle get animatorBodyStyle =>
    TextStyle(color: EditorTheme.textPrimary, fontSize: EditorMetrics.fontBody);
