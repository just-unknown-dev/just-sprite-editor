import 'package:just_game_engine/just_game_engine.dart';

/// What is selected in an animator graph: a state, a transition, or —
/// as null — nothing.
///
/// A transition is known by the two states it joins, not by its place in
/// the list: an undo that brings back a transition before it puts the
/// selection on the same arrow, not on whichever now has its index.
class AnimatorGraphSelection {
  /// The state called [name].
  const AnimatorGraphSelection.state(String name)
    : state = name,
      from = null,
      to = null;

  /// The transition from [from] — [AnimatorTransition.anyState] for Any
  /// State — to [to].
  const AnimatorGraphSelection.transition(String this.from, String this.to)
    : state = null;

  /// The selection of [transition].
  AnimatorGraphSelection.of(AnimatorTransition transition)
    : this.transition(transition.from, transition.to);

  /// The selected state's name; null when a transition is selected.
  final String? state;

  /// The state the selected transition leaves; null when a state is
  /// selected.
  final String? from;

  /// The state the selected transition goes to; null when a state is
  /// selected.
  final String? to;

  /// Whether a transition is selected rather than a state.
  bool get isTransition => from != null;

  /// The selected transition's index in [graph] — the first that joins
  /// [from] to [to] — or null when it has none, or a state is selected.
  int? transitionIn(AnimatorGraph graph) {
    if (!isTransition) return null;
    final i = graph.transitions.indexWhere((t) => t.from == from && t.to == to);
    return i < 0 ? null : i;
  }

  /// Whether this selection is still there in [graph]: its state, or its
  /// transition.
  bool isIn(AnimatorGraph graph) => isTransition
      ? transitionIn(graph) != null
      : graph.stateNamed(state!) != null;

  @override
  bool operator ==(Object other) =>
      other is AnimatorGraphSelection &&
      other.state == state &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(state, from, to);
}
