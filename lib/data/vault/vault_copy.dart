import 'dart:io';

import 'package:path/path.dart' as p;

/// What [copyVaultFiles] did.
class CopyResult {
  final int copied;

  /// Files left alone because the destination already had a file at that path.
  final int skipped;
  const CopyResult(this.copied, this.skipped);
}

/// Copies a whole vault folder (notes, history, settings, trash) into another folder.
///
/// Nothing is ever overwritten: a file that already exists at the destination is skipped, so pointing this at a folder
/// that already holds notes cannot damage them. The source is left untouched, so it stays as a safety copy.
Future<CopyResult> copyVaultFiles(String from, String to) async {
  final src = Directory(from);
  if (!await src.exists()) return const CopyResult(0, 0);
  final a = p.canonicalize(from);
  final b = p.canonicalize(to);
  if (a == b) throw ArgumentError('The new folder is the same as the current one.');
  if (p.isWithin(a, b)) throw ArgumentError('Choose a folder outside the current vault.');
  await Directory(to).create(recursive: true);
  final files = <File>[];
  await for (final e in src.list(recursive: true, followLinks: false)) {
    if (e is File && !e.path.endsWith('.pftmp')) files.add(e);
  }
  var copied = 0;
  var skipped = 0;
  for (final f in files) {
    final target = File(p.join(to, p.relative(f.path, from: from)));
    if (await target.exists()) {
      skipped++;
      continue;
    }
    await target.parent.create(recursive: true);
    await f.copy(target.path);
    copied++;
  }
  return CopyResult(copied, skipped);
}
