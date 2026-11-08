import 'package:flutter/material.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_game_engine/just_game_engine.dart' as jge;
import 'package:meta/meta.dart' show internal;

/// Where the studio's prefabs sit in the Level Designer's palette.
@internal
const PrefabCategory spritePrefabCategory = PrefabCategory(
  label: 'Sprites',
  order: 60,
);

/// "Animated sprite" and "Animated character": what the studio saves, put
/// in a level.
@internal
List<PrefabDefinition> get spritePrefabs => [
  PrefabDefinition(
    id: 'sprite_studio.animated_sprite',
    name: 'Animated sprite',
    category: spritePrefabCategory.label,
    icon: Icons.movie_filter_outlined,
    color: const Color(0xFF7DE6B1),
    placement: PrefabPlacement.point,
    defaultSize: const Size(32, 32),
    description:
        'Plays a clip from a sprite atlas. Pick the atlas JSON the studio '
        'saved beside your sprite, then a clip.',
    namePrefix: 'Sprite',
    build: (position, size) => [
      jge.TransformComponent(
        position: jge.Vector3(position.dx, position.dy, 0),
      ),
      jge.SpriteAnimationComponent(),
    ],
  ),
  PrefabDefinition(
    id: 'sprite_studio.animated_character',
    name: 'Animated character',
    category: spritePrefabCategory.label,
    icon: Icons.directions_run,
    color: const Color(0xFFFFCA28),
    placement: PrefabPlacement.point,
    defaultSize: const Size(32, 32),
    description:
        'A sprite whose clip is chosen by an animator graph: states, '
        'transitions and parameters.',
    namePrefix: 'Character',
    build: (position, size) => [
      jge.TransformComponent(
        position: jge.Vector3(position.dx, position.dy, 0),
      ),
      jge.SpriteAnimationComponent(),
      jge.AnimatorComponent(faceVelocity: true),
    ],
  ),
];
