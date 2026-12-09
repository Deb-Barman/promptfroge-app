import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

import '../../domain/engines/storage.dart';
import 'safety_backup.dart';
import 'vault_fs.dart';
import 'vault_repository.dart';

/// Measures how much space each store takes inside the vault folder, and removes leftovers (old versions, deleted
/// items, old backups) when the user asks or a limit says so. Nothing here ever touches the user's own prompts,
/// templates, patterns, shortcuts or chains.

class _Tally {
  int bytes = 0;
  int files = 0;
}

const int _kBatch = 16;
const int _kMaxDepth = 8;

Future<_Tally> _walk(VaultFs fs, String dir, {bool skipHidden = true, int depth = 0}) async {
  final t = _Tally();
  for (final e in await fs.listEntries(dir)) {
    t.bytes += e.size;
    t.files++;
  }
  if (depth >= _kMaxDepth) return t;
  for (final d in await fs.listDirs(dir)) {
    if (skipHidden && d.startsWith('.')) continue;
    final sub = await _walk(fs, dir.isEmpty ? d : '$dir/$d', skipHidden: skipHidden, depth: depth + 1);
    t.bytes += sub.bytes;
    t.files += sub.files;
  }
  return t;
}

Future<void> _collect(VaultFs fs, String dir, List<FsEntry> out, {int depth = 0}) async {
  out.addAll(await fs.listEntries(dir));
  if (depth >= _kMaxDepth) return;
  for (final d in await fs.listDirs(dir)) {
    if (d.startsWith('.')) continue;
    await _collect(fs, '$dir/$d', out, depth: depth + 1);
  }
}

/// The folder of safety backups when it exists on this device (it lives outside the app).
Directory? findBackupsDir() {
  try {
    for (final base in SafetyBackup.sharedCandidates()) {
      final dir = Directory(p.join(base, SafetyBackup.folderName));
      if (dir.existsSync()) return dir;
    }
  } catch (_) {
    // not readable: treat as absent
  }
  return null;
}

Future<List<File>> _backupFiles(Directory dir) async {
  final out = <File>[];
  try {
    await for (final e in dir.list(followLinks: false)) {
      final name = p.basename(e.path);
      if (e is File && name.startsWith(SafetyBackup.prefix) && name.endsWith('.json')) out.add(e);
    }
  } catch (_) {
    // unreadable folder: nothing to report
  }
  out.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path))); // newest first
  return out;
}

/// Measures every store. [prefsBytes] is the size of the app's own preferences (the vault cannot know it).
Future<StorageReport> scanStorage(VaultFs fs, {int prefsBytes = 0, Directory? backupsDir, int? nowMs}) async {
  final stores = <String, StoreUsage>{};

  Future<void> content(String id, String dir) async {
    final t = await _walk(fs, dir);
    stores[id] = StoreUsage(id, t.bytes, t.files);
  }

  await Future.wait([
    content('prompts', kPromptsDir),
    content('templates', kTemplatesDir),
    content('patterns', kPatternsDir),
    content('shortcuts', kSnippetsDir),
    content('chains', kChainsDir),
  ]);

  // version history: one folder per prompt
  {
    final dirs = await fs.listDirs(kVersionsDir);
    var bytes = 0;
    var files = 0;
    for (var s = 0; s < dirs.length; s += _kBatch) {
      final end = math.min(s + _kBatch, dirs.length);
      final parts = await Future.wait([for (var k = s; k < end; k++) _walk(fs, '$kVersionsDir/${dirs[k]}', skipHidden: false)]);
      for (final t in parts) {
        bytes += t.bytes;
        files += t.files;
      }
    }
    stores['history'] = StoreUsage('history', bytes, files);
  }

  // trash: one folder per deleted item (the count is items, not files)
  {
    final dirs = await fs.listDirs(kTrashDir);
    var bytes = 0;
    for (var s = 0; s < dirs.length; s += _kBatch) {
      final end = math.min(s + _kBatch, dirs.length);
      final parts = await Future.wait([for (var k = s; k < end; k++) _walk(fs, '$kTrashDir/${dirs[k]}', skipHidden: false)]);
      for (final t in parts) {
        bytes += t.bytes;
      }
    }
    stores['trash'] = StoreUsage('trash', bytes, dirs.length);
  }

  // groups, saved searches, settings, vault.json, and any other file inside .promptforge
  {
    final t = await _walk(fs, kMetaDir, skipHidden: false, depth: _kMaxDepth); // files directly inside only
    var bytes = t.bytes;
    var files = t.files;
    for (final d in await fs.listDirs(kMetaDir)) {
      if (d == 'versions' || d == 'trash') continue;
      final sub = await _walk(fs, '$kMetaDir/$d', skipHidden: false);
      bytes += sub.bytes;
      files += sub.files;
    }
    stores['meta'] = StoreUsage('meta', bytes, files);
  }

  stores['prefs'] = StoreUsage('prefs', prefsBytes, prefsBytes > 0 ? 1 : 0);

  var backupBytes = 0;
  var backupFiles = 0;
  if (backupsDir != null) {
    for (final f in await _backupFiles(backupsDir)) {
      try {
        backupBytes += await f.length();
        backupFiles++;
      } catch (_) {
        // vanished while measuring
      }
    }
  }
  stores['backups'] = StoreUsage('backups', backupBytes, backupFiles);

  return StorageReport(stores, nowMs ?? DateTime.now().millisecondsSinceEpoch);
}

/// A big file (or folder) inside a store, for the "largest items" list.
class BigItem {
  /// Relative path of the file, or the folder name for version history and trash.
  final String path;
  final int bytes;
  const BigItem(this.path, this.bytes);
}

/// The biggest items in a store, largest first. Content stores list files; history lists prompts (by id); trash lists
/// deleted items (by entry id). The other stores have nothing worth listing.
Future<List<BigItem>> largestItems(VaultFs fs, String store, {int count = 8}) async {
  final out = <BigItem>[];
  const dirs = {'prompts': kPromptsDir, 'templates': kTemplatesDir, 'patterns': kPatternsDir, 'shortcuts': kSnippetsDir, 'chains': kChainsDir};
  final dir = dirs[store];
  if (dir != null) {
    final all = <FsEntry>[];
    await _collect(fs, dir, all);
    for (final e in all) {
      out.add(BigItem(e.path, e.size));
    }
  } else if (store == 'history' || store == 'trash') {
    final base = store == 'history' ? kVersionsDir : kTrashDir;
    final names = await fs.listDirs(base);
    for (var s = 0; s < names.length; s += _kBatch) {
      final end = math.min(s + _kBatch, names.length);
      final parts = await Future.wait([for (var k = s; k < end; k++) _walk(fs, '$base/${names[k]}', skipHidden: false)]);
      for (var k = 0; k < parts.length; k++) {
        out.add(BigItem(names[s + k], parts[k].bytes));
      }
    }
  }
  out.sort((a, b) => b.bytes.compareTo(a.bytes));
  return out.take(count).toList();
}

// ---------------------------------------------------------------------------------------------------------------------
// Clean-up
// ---------------------------------------------------------------------------------------------------------------------

/// Removes deleted items from the trash, oldest first. Stops once [bytesToFree] is reached; with [olderThanMs] only
/// entries deleted before that moment go. With neither, everything goes. Returns the bytes freed.
Future<int> reclaimTrash(VaultFs fs, {int? bytesToFree, int? olderThanMs}) async {
  final names = await fs.listDirs(kTrashDir);
  final items = <Reclaimable>[];
  for (final name in names) {
    final base = '$kTrashDir/$name';
    var at = 0;
    try {
      final raw = await fs.readString('$base/meta.json');
      if (raw != null) {
        final m = jsonDecode(raw);
        if (m is Map && m['deletedAt'] is num) at = (m['deletedAt'] as num).toInt();
      }
    } catch (_) {
      // unreadable meta: age unknown, treated as oldest
    }
    final t = await _walk(fs, base, skipHidden: false);
    items.add(Reclaimable(name, t.bytes, at));
  }
  var pool = items;
  if (olderThanMs != null) pool = [for (final r in items) if (r.at > 0 && r.at < olderThanMs) r];
  var freed = 0;
  for (final r in pickOldest(pool, bytesToFree)) {
    try {
      await fs.deleteDir('$kTrashDir/${r.path}');
      freed += r.bytes;
    } catch (_) {
      // keep going
    }
  }
  return freed;
}

/// Removes the oldest saved versions, keeping the newest [keepPerPrompt] of every prompt. Stops once [bytesToFree] is
/// reached (everything older than the kept ones when it is null). Returns the bytes freed.
Future<int> reclaimVersions(VaultFs fs, {required int keepPerPrompt, int? bytesToFree}) async {
  final keep = math.max(0, keepPerPrompt);
  final items = <Reclaimable>[];
  final names = await fs.listDirs(kVersionsDir);
  for (var s = 0; s < names.length; s += _kBatch) {
    final end = math.min(s + _kBatch, names.length);
    final lists = await Future.wait([for (var k = s; k < end; k++) fs.listEntries('$kVersionsDir/${names[k]}')]);
    for (final entries in lists) {
      final md = entries.where((e) => e.path.endsWith('.md')).toList()..sort((a, b) => a.path.compareTo(b.path));
      final extra = md.length - keep;
      if (extra <= 0) continue;
      for (final e in md.take(extra)) {
        items.add(Reclaimable(e.path, e.size, e.modifiedMs));
      }
    }
  }
  var freed = 0;
  for (final r in pickOldest(items, bytesToFree)) {
    try {
      await fs.delete(r.path);
      freed += r.bytes;
    } catch (_) {
      // keep going
    }
  }
  return freed;
}

/// Removes old safety backups, keeping the newest [keepNewest]. Returns the bytes freed.
Future<int> reclaimBackups(Directory dir, {required int keepNewest}) async {
  var freed = 0;
  final files = await _backupFiles(dir);
  for (final f in files.skip(math.max(0, keepNewest))) {
    try {
      final len = await f.length();
      await f.delete();
      freed += len;
    } catch (_) {
      // keep going
    }
  }
  return freed;
}
