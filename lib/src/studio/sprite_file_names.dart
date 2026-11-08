/// Names for the files the studio writes: free ones, and safe ones.
library;

import 'dart:io';

import 'package:meta/meta.dart' show internal;

/// [stem], or `stem_2`, `stem_3`… — the first name for which no
/// `<dir>/<name><suffix>` exists, for any of [suffixes].
@internal
String freeStem(String dir, String stem, List<String> suffixes) {
  bool taken(String name) =>
      suffixes.any((suffix) => File('$dir/$name$suffix').existsSync());
  if (!taken(stem)) return stem;
  for (var i = 2; i < 10000; i++) {
    if (!taken('${stem}_$i')) return '${stem}_$i';
  }
  return '${stem}_${DateTime.now().millisecondsSinceEpoch}';
}

/// A file name made safe for any file system: what is not a letter, a
/// digit, `_` or `-` becomes `_`.
@internal
String safeFileName(String name) =>
    name.replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_');
