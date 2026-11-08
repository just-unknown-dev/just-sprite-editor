/// The project's sprites, and the way in for one from outside it.
///
/// The studio opens whatever it is handed — from the Assets dock, or a
/// path on the command line — which is no use when what you want is
/// *another* sprite in the same project. This lists them.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:file_selector/file_selector.dart';
import 'package:meta/meta.dart' show internal;

import '../document/document.dart';
import 'sprite_file_names.dart';
import 'sprite_studio_session.dart';

/// One sprite file in the project.
@internal
class SpriteAsset {
  const SpriteAsset({required this.path, required this.bytes});

  /// Project-relative, with forward slashes — what the studio opens by.
  final String path;

  /// Size on disk, for the line under the name.
  final int bytes;

  String get name => path.split('/').last;
  String get folder {
    final cut = path.lastIndexOf('/');
    return cut < 0 ? '' : path.substring(0, cut);
  }
}

/// Finds the sprites in a project, and brings new ones into it.
@internal
class SpriteLibrary {
  SpriteLibrary({required this.root, this.folder = 'assets'});

  /// The project root, absolute.
  final String root;

  /// Where under it to look. Everything else — `build`, `.dart_tool` and
  /// the rest — is somebody else's business and slow to walk.
  final String folder;

  /// Every sprite under [folder], by path.
  ///
  /// Hidden folders and the editor's own trash are skipped, so a deleted
  /// sprite does not come back as something to open.
  List<SpriteAsset> scan() {
    final dir = Directory('$root/$folder');
    final List<FileSystemEntity> found;
    try {
      if (!dir.existsSync()) return const [];
      found = dir.listSync(recursive: true, followLinks: false);
    } on FileSystemException {
      // No sprites to offer, which is not a reason to fail the studio.
      return const [];
    }
    final out = <SpriteAsset>[];
    for (final entity in found) {
      if (entity is! File) continue;
      final path = entity.path.replaceAll(r'\', '/');
      final relative = path.startsWith('$root/')
          ? path.substring(root.length + 1)
          : path;
      if (relative.split('/').any((part) => part.startsWith('.'))) continue;
      final dot = relative.lastIndexOf('.');
      if (dot < 0) continue;
      // Projects only: a `.png` beside a project is that project's
      // export, not a second sprite, and listing both said the same sprite
      // twice.
      if (relative.substring(dot + 1) != JspriteCodec.extension) continue;
      out.add(SpriteAsset(path: relative, bytes: entity.statSync().size));
    }
    out.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    return out;
  }

  /// [scan], away from the UI thread: a large `assets` folder takes a
  /// while to walk.
  Future<List<SpriteAsset>> scanInBackground() {
    final library = SpriteLibrary(root: root, folder: folder);
    return Isolate.run(library.scan);
  }

  /// Copies [from] into [into], under a name nothing else has, and gives
  /// back its project-relative path.
  ///
  /// Copied rather than opened where it lies: a sprite the project does
  /// not hold is one the game cannot load.
  Future<String> import(String from, {required String into}) async {
    final source = File(from);
    final folder = Directory('$root/$into');
    if (!folder.existsSync()) folder.createSync(recursive: true);
    final name = from.replaceAll(r'\', '/').split('/').last;
    final unique = _free(name, in_: '$root/$into');
    await source.copy('$root/$into/$unique');
    return '$into/$unique';
  }

  /// [name], or `name_2`, `name_3`… when it is taken — and taken means
  /// anything a sprite of that name is, or saves: a project beside an
  /// imported `hero.aseprite` is opened instead of it, and a sheet or atlas
  /// of that name is one saving it would write over.
  static String _free(String name, {required String in_}) {
    final dot = name.lastIndexOf('.');
    final stem = dot < 0 ? name : name.substring(0, dot);
    final ext = dot < 0 ? '' : name.substring(dot);
    return '${freeStem(in_, stem, [ext, for (final e in _sprite) '.$e'])}$ext';
  }

  /// What a sprite of some name is, or saves: what it opens from, and its
  /// sheet's atlas.
  static const List<String> _sprite = [
    ...SpriteStudioSession.fileExtensions,
    'json',
  ];
}

/// Asks for a sprite anywhere on disk — anything the studio can open
/// ([SpriteStudioSession.fileExtensions]). Null when nothing was chosen.
@internal
Future<String?> pickSpriteFile() async {
  final file = await openFile(
    acceptedTypeGroups: [
      const XTypeGroup(
        label: 'Sprites',
        extensions: SpriteStudioSession.fileExtensions,
      ),
    ],
  );
  return file?.path;
}
