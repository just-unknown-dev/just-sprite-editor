import 'package:flutter/material.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:meta/meta.dart' show internal;

import '../studio/studio.dart';

/// What a workspace of this module was opened on: a file to edit, or — a
/// path ending in `/`, which is how "New sprite" opens one on a folder —
/// the folder a new file goes in. Both null when it was opened on nothing
/// (the toolbar button).
@internal
({String? file, String? folder}) workspaceTarget(String? path) {
  if (path == null) return (file: null, folder: null);
  if (path.endsWith('/')) {
    return (file: null, folder: path.substring(0, path.length - 1));
  }
  return (file: path, folder: null);
}

/// "Edit in Sprite Studio", and "New sprite" on `assets`, [spriteFolder]
/// or a folder in it: each opens the [studio] workspace on what it was
/// chosen on.
@internal
List<AssetAction> spriteAssetActions({
  required String spriteFolder,
  required String studio,
}) {
  bool inSpriteFolder(String path) =>
      path == spriteFolder || path.startsWith('$spriteFolder/');
  return [
    AssetAction(
      id: 'sprite_studio.edit',
      label: 'Edit in Sprite Studio',
      icon: Icons.brush,
      appliesTo: (path, {required isDirectory}) {
        final lower = path.toLowerCase();
        return !isDirectory &&
            SpriteStudioSession.fileExtensions.any(
              (ext) => lower.endsWith('.$ext'),
            ) &&
            // A first save keeps what was there as `.original.png`: art to
            // keep, not a sprite to open.
            !lower.endsWith('.original.png');
      },
      run: (scope, path) => scope.openWorkspace(studio, path: path),
    ),
    AssetAction(
      id: 'sprite_studio.new',
      label: 'New sprite',
      icon: Icons.add_photo_alternate_outlined,
      order: 110,
      appliesTo: (path, {required isDirectory}) =>
          isDirectory && (path == 'assets' || inSpriteFolder(path)),
      run: (scope, path) => scope.openWorkspace(studio, path: '$path/'),
    ),
  ];
}
