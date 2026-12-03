import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

/// A file seen in a directory listing, with the cheap facts needed to tell whether it changed since it was last read.
class FsEntry {
  final String path;
  final int modifiedMs;
  final int size;
  const FsEntry(this.path, this.modifiedMs, this.size);
}

/// Minimal file-system abstraction over the vault folder. All paths are
/// relative to the vault root and use forward slashes.
abstract class VaultFs {
  String get rootPath;
  Future<bool> exists(String rel);
  Future<String?> readString(String rel);
  Future<void> writeString(String rel, String content);
  Future<void> delete(String rel);
  Future<void> deleteDir(String rel);
  Future<void> rename(String from, String to);

  /// Lists files (not directories) directly inside [dir]. Returns relative paths.
  Future<List<String>> listFiles(String dir);

  /// Lists sub-directory names directly inside [dir].
  Future<List<String>> listDirs(String dir);
  Future<void> ensureDir(String rel);
  Future<int> modifiedMs(String rel);

  /// Like [listFiles] (same order, same filtering) but with modification time and size, so callers can skip files that
  /// did not change since the last read.
  Future<List<FsEntry>> listEntries(String dir);

  /// Deletes leftover `.pftmp` files (from an interrupted write) under [dir], recursively, that are older than
  /// [olderThan]. Returns how many were removed.
  Future<int> cleanTemp(String dir, {Duration olderThan = const Duration(minutes: 10)});
}

class IoVaultFs implements VaultFs {
  @override
  final String rootPath;
  IoVaultFs(this.rootPath);

  String _abs(String rel) => p.joinAll([rootPath, ...rel.split('/').where((e) => e.isNotEmpty)]);

  @override
  Future<bool> exists(String rel) async {
    final path = _abs(rel);
    return await File(path).exists() || await Directory(path).exists();
  }

  @override
  Future<String?> readString(String rel) async {
    final f = File(_abs(rel));
    if (!await f.exists()) return null;
    return f.readAsString();
  }

  static int _tmpSeq = 0;

  /// Atomic-ish write: write to a temp file next to the target, then rename over it. The temp name is unique per call,
  /// so two overlapping writes to the same file can never trample each other's temp file.
  @override
  Future<void> writeString(String rel, String content) async {
    final target = File(_abs(rel));
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.${DateTime.now().microsecondsSinceEpoch}_${_tmpSeq++}.pftmp');
    try {
      await tmp.writeAsString(content, flush: true);
      try {
        await tmp.rename(target.path);
      } on FileSystemException {
        // Some providers can't rename over an existing file: fall back to delete + rename.
        if (await target.exists()) await target.delete();
        await tmp.rename(target.path);
      }
    } catch (_) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      rethrow;
    }
  }

  @override
  Future<void> delete(String rel) async {
    final f = File(_abs(rel));
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> deleteDir(String rel) async {
    final d = Directory(_abs(rel));
    if (await d.exists()) await d.delete(recursive: true);
  }

  @override
  Future<void> rename(String from, String to) async {
    final src = File(_abs(from));
    if (!await src.exists()) return;
    await File(_abs(to)).parent.create(recursive: true);
    await src.rename(_abs(to));
  }

  @override
  Future<List<String>> listFiles(String dir) async {
    final d = Directory(_abs(dir));
    if (!await d.exists()) return <String>[];
    final out = <String>[];
    await for (final e in d.list(followLinks: false)) {
      if (e is File) {
        final name = p.basename(e.path);
        if (name.endsWith('.pftmp') || name.startsWith('.')) continue;
        out.add(dir.isEmpty ? name : '$dir/$name');
      }
    }
    out.sort();
    return out;
  }

  @override
  Future<List<String>> listDirs(String dir) async {
    final d = Directory(_abs(dir));
    if (!await d.exists()) return <String>[];
    final out = <String>[];
    await for (final e in d.list(followLinks: false)) {
      if (e is Directory) out.add(p.basename(e.path));
    }
    out.sort();
    return out;
  }

  @override
  Future<void> ensureDir(String rel) async {
    await Directory(_abs(rel)).create(recursive: true);
  }

  @override
  Future<int> modifiedMs(String rel) async {
    final f = File(_abs(rel));
    if (!await f.exists()) return 0;
    return (await f.lastModified()).millisecondsSinceEpoch;
  }

  @override
  Future<List<FsEntry>> listEntries(String dir) async {
    final d = Directory(_abs(dir));
    if (!await d.exists()) return <FsEntry>[];
    final files = <File>[];
    await for (final e in d.list(followLinks: false)) {
      if (e is! File) continue;
      final name = p.basename(e.path);
      if (name.endsWith('.pftmp') || name.startsWith('.')) continue;
      files.add(e);
    }
    final out = <FsEntry>[];
    const batch = 48;
    for (var i = 0; i < files.length; i += batch) {
      final chunk = files.sublist(i, math.min(i + batch, files.length));
      final stats = await Future.wait(chunk.map((f) async {
        try {
          return await f.stat();
        } on FileSystemException {
          return null; // vanished between list and stat
        }
      }));
      for (var k = 0; k < chunk.length; k++) {
        final st = stats[k];
        if (st == null || st.type != FileSystemEntityType.file) continue;
        final name = p.basename(chunk[k].path);
        out.add(FsEntry(dir.isEmpty ? name : '$dir/$name', st.modified.millisecondsSinceEpoch, st.size));
      }
    }
    out.sort((a, b) => a.path.compareTo(b.path));
    return out;
  }

  @override
  Future<int> cleanTemp(String dir, {Duration olderThan = const Duration(minutes: 10)}) async {
    final d = Directory(_abs(dir));
    if (!await d.exists()) return 0;
    var n = 0;
    final cutoff = DateTime.now().subtract(olderThan);
    try {
      await for (final e in d.list(recursive: true, followLinks: false)) {
        if (e is! File || !e.path.endsWith('.pftmp')) continue;
        try {
          if ((await e.lastModified()).isBefore(cutoff)) {
            await e.delete();
            n++;
          }
        } on FileSystemException {
          // already gone
        }
      }
    } on FileSystemException {
      // a folder vanished mid-walk; nothing else to do
    }
    return n;
  }
}

/// In-memory implementation used by tests (no disk access).
class MemoryVaultFs implements VaultFs {
  final Map<String, String> files = <String, String>{};
  final Set<String> dirs = <String>{};

  @override
  String get rootPath => '/memory';

  @override
  Future<bool> exists(String rel) async => files.containsKey(rel) || dirs.contains(rel) || files.keys.any((k) => k.startsWith('$rel/'));

  @override
  Future<String?> readString(String rel) async => files[rel];

  @override
  Future<void> writeString(String rel, String content) async {
    files[rel] = content;
  }

  @override
  Future<void> delete(String rel) async {
    files.remove(rel);
  }

  @override
  Future<void> deleteDir(String rel) async {
    files.removeWhere((k, _) => k.startsWith('$rel/'));
    dirs.remove(rel);
  }

  @override
  Future<void> rename(String from, String to) async {
    final v = files.remove(from);
    if (v != null) files[to] = v;
  }

  @override
  Future<List<String>> listFiles(String dir) async {
    final prefix = dir.isEmpty ? '' : '$dir/';
    final out = files.keys.where((k) => k.startsWith(prefix) && !k.substring(prefix.length).contains('/') && !k.substring(prefix.length).startsWith('.')).toList();
    out.sort();
    return out;
  }

  @override
  Future<List<String>> listDirs(String dir) async {
    final prefix = dir.isEmpty ? '' : '$dir/';
    final names = <String>{};
    for (final k in files.keys) {
      if (!k.startsWith(prefix)) continue;
      final rest = k.substring(prefix.length);
      final i = rest.indexOf('/');
      if (i > 0) names.add(rest.substring(0, i));
    }
    final out = names.toList()..sort();
    return out;
  }

  @override
  Future<void> ensureDir(String rel) async {
    dirs.add(rel);
  }

  @override
  Future<int> modifiedMs(String rel) async => files.containsKey(rel) ? 1 : 0;

  /// The "modification time" is derived from the content, so a test that edits [files] directly (like an external
  /// editor would) is noticed by the repository's change detection.
  @override
  Future<List<FsEntry>> listEntries(String dir) async {
    final prefix = dir.isEmpty ? '' : '$dir/';
    final out = <FsEntry>[];
    files.forEach((k, v) {
      if (!k.startsWith(prefix)) return;
      final rest = k.substring(prefix.length);
      if (rest.contains('/') || rest.startsWith('.') || rest.endsWith('.pftmp')) return;
      out.add(FsEntry(k, v.hashCode, v.length));
    });
    out.sort((a, b) => a.path.compareTo(b.path));
    return out;
  }

  @override
  Future<int> cleanTemp(String dir, {Duration olderThan = const Duration(minutes: 10)}) async {
    final stale = files.keys.where((k) => k.startsWith('$dir/') && k.endsWith('.pftmp')).toList();
    for (final k in stale) {
      files.remove(k);
    }
    return stale.length;
  }
}
