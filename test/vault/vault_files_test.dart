import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/data/vault/safety_backup.dart';
import 'package:prompt_forge/data/vault/vault_copy.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('pf_files_test_');
  });

  test('copyVaultFiles copies everything, keeps the source, and never overwrites', () async {
    final a = Directory('${tmp.path}/a')..createSync();
    File('${a.path}/Prompts/one.md')
      ..createSync(recursive: true)
      ..writeAsStringSync('one');
    File('${a.path}/.promptforge/versions/p1/v00001.md')
      ..createSync(recursive: true)
      ..writeAsStringSync('v1');
    File('${a.path}/Prompts/half.md.1_1.pftmp')
      ..createSync(recursive: true)
      ..writeAsStringSync('temp');
    final b = '${tmp.path}/b';

    final r = await copyVaultFiles(a.path, b);
    expect(r.copied, 2);
    expect(r.skipped, 0);
    expect(File('$b/Prompts/one.md').readAsStringSync(), 'one');
    expect(File('$b/.promptforge/versions/p1/v00001.md').readAsStringSync(), 'v1');
    expect(File('$b/Prompts/half.md.1_1.pftmp').existsSync(), isFalse);
    expect(File('${a.path}/Prompts/one.md').existsSync(), isTrue, reason: 'the source stays as a safety copy');

    File('$b/Prompts/one.md').writeAsStringSync('changed in the new folder');
    final again = await copyVaultFiles(a.path, b);
    expect(again.copied, 0);
    expect(again.skipped, 2);
    expect(File('$b/Prompts/one.md').readAsStringSync(), 'changed in the new folder');
  });

  test('copyVaultFiles refuses the same folder or a folder inside the vault', () async {
    final a = Directory('${tmp.path}/vault')..createSync();
    var same = false;
    var inside = false;
    try {
      await copyVaultFiles(a.path, a.path);
    } on ArgumentError {
      same = true;
    }
    try {
      await copyVaultFiles(a.path, '${a.path}/sub');
    } on ArgumentError {
      inside = true;
    }
    expect(same, isTrue);
    expect(inside, isTrue);
  });

  test('safety backups rotate and only the newest few are kept', () async {
    final dir = Directory('${tmp.path}/Backups');
    final base = DateTime(2026, 12, 1, 10, 0, 0);
    for (var i = 0; i < 8; i++) {
      await SafetyBackup.writeRotating(dir, '{"n":$i}', now: base.add(Duration(hours: i * 7)));
    }
    final names = dir.listSync().map((e) => e.path.split('/').last).toList()..sort();
    expect(names.length, SafetyBackup.keep);
    expect(names.last, 'prompt-forge-auto-20261203-110000.json'); // 8th backup: 10:00 + 49 h
    expect(File('${dir.path}/${names.last}').readAsStringSync(), '{"n":7}');
    expect(names.any((n) => n.endsWith('.pftmp')), isFalse);
  });

  test('findWritableDir picks the first usable base folder', () async {
    final good = Directory('${tmp.path}/Documents')..createSync();
    // A path below a regular file can never be created, whoever runs the test.
    final blocker = File('${tmp.path}/blocker')..writeAsStringSync('x');
    final dir = await SafetyBackup.findWritableDir(candidates: ['${blocker.path}/inside', good.path]);
    expect(dir, isNotNull);
    expect(dir!.path, '${good.path}/${SafetyBackup.folderName}');
    expect(await SafetyBackup.findWritableDir(candidates: const []), isNull);
  });
}
