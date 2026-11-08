/// How a tag's frames play.
enum TagDirection {
  /// First frame to last.
  forward,

  /// Last frame to first.
  reverse,

  /// First to last, then back.
  pingpong,
}

/// Something the artist wants the game to hear at a moment in a clip.
class SpriteEvent {
  /// An event called [name], [timeMs] into the tag.
  const SpriteEvent({required this.timeMs, required this.name});

  /// Milliseconds from the start of the tag's playback.
  final int timeMs;

  /// What the game hears: "step", "land".
  final String name;
}

/// A named run of frames: a clip. Frames are by index, as in Aseprite, so a
/// tag follows its place in the timeline.
class SpriteTag {
  /// A tag called [name] over frames [from] to [to], inclusive.
  SpriteTag({
    required this.name,
    required this.from,
    required this.to,
    this.direction = TagDirection.forward,
    this.loop = true,
    this.color = 0xFF7DE6B1,
    List<SpriteEvent>? events,
  }) : events = events ?? [];

  /// The clip the game plays it as.
  String name;

  /// Its first frame, by index.
  int from;

  /// Its last frame, by index, inclusive.
  int to;

  /// Which way its frames play.
  TagDirection direction;

  /// Whether it starts again at the end, or plays once and holds.
  bool loop;

  /// Its bar's colour on the timeline, as `0xAARRGGBB`.
  int color;

  /// What the game hears while it plays, in time order.
  List<SpriteEvent> events;

  /// A copy, events included.
  SpriteTag clone() => SpriteTag(
    name: name,
    from: from,
    to: to,
    direction: direction,
    loop: loop,
    color: color,
    events: List.of(events),
  );

  /// The frame indices in playing order, as the engine's atlas loader plays
  /// an Aseprite tag: a ping-pong comes back without repeating either end.
  List<int> get playOrder {
    final forward = [for (var i = from; i <= to; i++) i];
    return switch (direction) {
      TagDirection.forward => forward,
      TagDirection.reverse => forward.reversed.toList(),
      TagDirection.pingpong => [
        ...forward,
        if (forward.length > 2)
          ...forward.reversed.skip(1).take(forward.length - 2),
      ],
    };
  }
}
