import 'dart:io';

import 'package:path/path.dart' as p;

/// A rolling backup file kept OUTSIDE the app's own storage, so it survives an uninstall.
///
/// It is written to `Documents/PromptForge Backups` (or `Download/…`) on Android when the app is allowed to write
/// there. Where that is not possible nothing is written; the app then relies on manual backups.
class SafetyBackup {
  static const String folderName = 'PromptForge Backups';
  static const String prefix = 'prompt-forge-auto-';
  static const int keep = 5;

  /// Shared folders worth trying, in order. Empty off Android.
  static List<String> sharedCandidates() =>
      Platform.isAndroid ? const ['/storage/emulated/0/Documents', '/storage/emulated/0/Download'] : const <String>[];

  /// The first backup folder we can really write to, or null.
  static Future<Directory?> findWritableDir({List<String>? candidates}) async {
    for (final base in candidates ?? sharedCandidates()) {
      try {
        final dir = Directory(p.join(base, folderName));
        await dir.create(recursive: true);
        final probe = File(p.join(dir.path, '.write_test'));
        await probe.writeAsString('ok', flush: true);
        await probe.delete();
        return dir;
      } catch (_) {
        // not writable: try the next one
      }
    }
    return null;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String fileNameFor(DateTime t) => '$prefix${t.year}${_two(t.month)}${_two(t.day)}-${_two(t.hour)}${_two(t.minute)}${_two(t.second)}.json';

  /// Writes [json] as a new dated file and deletes the oldest ones beyond [keepCount]. Returns the new file's path.
  static Future<String> writeRotating(Directory dir, String json, {DateTime? now, int keepCount = keep}) async {
    await dir.create(recursive: true);
    final target = File(p.join(dir.path, fileNameFor(now ?? DateTime.now())));
    final tmp = File('${target.path}.pftmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(target.path);
    final all = <File>[];
    await for (final e in dir.list(followLinks: false)) {
      final name = p.basename(e.path);
      if (e is File && name.startsWith(prefix) && name.endsWith('.json')) all.add(e);
    }
    all.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path))); // newest first (names sort by time)
    for (final old in all.skip(keepCount)) {
      try {
        await old.delete();
      } catch (_) {}
    }
    return target.path;
  }
}
