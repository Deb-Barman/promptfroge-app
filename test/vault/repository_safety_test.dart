import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/data/vault/vault_fs.dart';
import 'package:prompt_forge/data/vault/vault_repository.dart';
import 'package:prompt_forge/domain/models.dart';

/// A memory file system that counts how many files were actually read.
class _CountingFs extends MemoryVaultFs {
  int reads = 0;

  @override
  Future<String?> readString(String rel) {
    reads++;
    return super.readString(rel);
  }
}

void main() {
  late _CountingFs fs;
  late VaultRepository repo;

  setUp(() async {
    fs = _CountingFs();
    repo = VaultRepository(fs);
    await repo.init();
  });

  test('a rescan re-reads only the files that changed', () async {
    for (var i = 0; i < 40; i++) {
      await repo.writePrompt(Prompt(id: 'p$i', title: 'Prompt $i', body: 'body $i'));
    }
    final fresh = VaultRepository(fs);
    await fresh.loadAll();
    final first = fs.reads;
    expect(first, greaterThan(39), reason: 'a cold load reads every file');

    fs.reads = 0;
    final again = await fresh.loadAll();
    expect(again.prompts.length, 40);
    expect(fs.reads < 8, isTrue, reason: 'an unchanged vault must not be read again (settings and meta files only), read ${fs.reads}');

    fs.files['$kPromptsDir/Prompt 7.md'] = fs.files['$kPromptsDir/Prompt 7.md']!.replaceFirst('body 7', 'edited elsewhere');
    fs.files['$kPromptsDir/Added outside.md'] = 'created in another app';
    fs.reads = 0;
    final changed = await fresh.loadAll();
    expect(changed.prompts['p7']!.body, 'edited elsewhere');
    expect(changed.prompts.values.any((p) => p.title == 'Added outside'), isTrue);
    expect(fs.reads < 12, isTrue, reason: 'only the 2 changed files plus meta, read ${fs.reads}');

    fs.files.remove('$kPromptsDir/Prompt 3.md');
    final removed = await fresh.loadAll();
    expect(removed.prompts.containsKey('p3'), isFalse);
  });

  test('loading many files in parallel keeps a stable, sorted result', () async {
    for (var i = 0; i < 120; i++) {
      fs.files['$kPromptsDir/n${i.toString().padLeft(3, '0')}.md'] = 'text $i';
    }
    final data = await VaultRepository(fs).loadAll();
    expect(data.prompts.length, 120);
    final titles = data.prompts.values.map((p) => p.title).toList();
    final sorted = [...titles]..sort();
    expect(titles, sorted);
  });

  test('versions are cached until the folder changes', () async {
    for (final n in [1, 2, 3]) {
      await repo.writeVersion(PromptVersion(promptId: 'p1', versionNum: n, title: 'T', body: 'body $n'));
    }
    expect((await repo.listVersions('p1')).length, 3);
    fs.reads = 0;
    final again = await repo.listVersions('p1');
    expect(again.length, 3);
    expect(fs.reads, 0, reason: 'second call must come from the cache');

    again.first.note = 'mutating a returned copy must not poison the cache';
    expect((await repo.listVersions('p1')).first.note, '');

    await repo.writeVersion(PromptVersion(promptId: 'p1', versionNum: 4, title: 'T', body: 'body 4'));
    expect((await repo.listVersions('p1')).length, 4);

    await repo.removeVersion('p1', 1);
    expect((await repo.listVersions('p1')).map((v) => v.versionNum).toList(), [2, 3, 4]);

    // an edit made outside the app is noticed too
    final path = fs.files.keys.firstWhere((k) => k.endsWith('v00002.md'));
    fs.files[path] = fs.files[path]!.replaceFirst('body 2', 'edited elsewhere');
    expect((await repo.listVersions('p1')).first.body, 'edited elsewhere');
  });

  test('prompts with the same title written at the same time still get distinct files', () async {
    await Future.wait([for (var i = 0; i < 25; i++) repo.writePrompt(Prompt(id: 'c$i', title: 'Same title', body: 'body $i'))]);
    final names = fs.files.keys.where((k) => k.startsWith('$kPromptsDir/')).toList();
    expect(names.length, 25);
    final data = await VaultRepository(fs).loadAll();
    expect(data.prompts.length, 25);
    expect(data.prompts.values.map((p) => p.body).toSet().length, 25);
  });

  test('overlapping saves of one prompt end with the last one', () async {
    final p = Prompt(id: 'one', title: 'Race', body: '0');
    await repo.writePrompt(p);
    final futures = <Future<Prompt>>[];
    for (var i = 1; i <= 12; i++) {
      futures.add(repo.writePrompt(p.clone()..body = 'v$i'));
    }
    await Future.wait(futures);
    final data = await VaultRepository(fs).loadAll();
    expect(data.prompts.length, 1);
    expect(data.prompts['one']!.body, 'v12');
  });

  test('a rename racing a save leaves exactly one file', () async {
    final p = Prompt(id: 'r', title: 'Before', body: 'x');
    await repo.writePrompt(p);
    await Future.wait([
      repo.writePrompt(p.clone()..title = 'After'),
      repo.writePrompt(p.clone()..title = 'After'..body = 'y'),
    ]);
    final names = fs.files.keys.where((k) => k.startsWith('$kPromptsDir/')).toList();
    expect(names.length, 1);
  });

  test('trash keeps the prompt and its history, and restore brings both back', () async {
    final p = Prompt(id: 'p1', title: 'Precious', body: 'do not lose me');
    await repo.writePrompt(p);
    await repo.writeVersion(PromptVersion(promptId: 'p1', versionNum: 1, title: 'Precious', body: 'old', note: 'first'));
    await repo.writeVersion(PromptVersion(promptId: 'p1', versionNum: 2, title: 'Precious', body: 'older', note: 'second'));
    await VaultRepository(fs).loadAll();
    final r = VaultRepository(fs);
    await r.loadAll();

    expect(await r.trashEntity('p1', 'prompt'), isTrue);
    expect(fs.files.keys.where((k) => k.startsWith('$kPromptsDir/')), isEmpty);
    expect(fs.files.keys.where((k) => k.startsWith(kVersionsDir)), isEmpty);

    final items = await r.listTrash();
    expect(items.length, 1);
    expect(items.first.title, 'Precious');
    expect(items.first.kind, 'prompt');
    expect(items.first.versionCount, 2);

    final title = await r.restoreTrash(items.first.entryId);
    expect(title, 'Precious');
    final data = await VaultRepository(fs).loadAll();
    expect(data.prompts['p1']!.body, 'do not lose me');
    expect((await VaultRepository(fs).listVersions('p1')).length, 2);
    expect((await r.listTrash()), isEmpty);
  });

  test('restoring never overwrites a file that exists now', () async {
    await repo.writePrompt(Prompt(id: 'a', title: 'Same name', body: 'original'));
    final r = VaultRepository(fs);
    await r.loadAll();
    await r.trashEntity('a', 'prompt');
    await r.writePrompt(Prompt(id: 'b', title: 'Same name', body: 'new one'));
    final entry = (await r.listTrash()).single.entryId;
    await r.restoreTrash(entry);
    final data = await VaultRepository(fs).loadAll();
    expect(data.prompts.length, 2);
    expect(data.prompts.values.map((p) => p.body).toSet(), {'original', 'new one'});
  });

  test('every kind of entity can be trashed and restored', () async {
    await repo.writeTemplate(Template(id: 't1', name: 'Email', body: 'Hi {{name}}'));
    await repo.writeSnippet(Snippet(id: 's1', trigger: '/sig', body: 'Best, Me'));
    await repo.writePattern(PromptPattern(id: 'c1', name: 'My pattern', template: 'T {{x}}'));
    await repo.writeChain(Chain(id: 'ch1', name: 'Flow', description: 'desc', steps: [ChainStep(promptId: 'p1', note: 'first')]));
    final r = VaultRepository(fs);
    await r.loadAll();
    expect(await r.trashEntity('t1', 'template'), isTrue);
    expect(await r.trashEntity('s1', 'snippet'), isTrue);
    expect(await r.trashEntity('c1', 'pattern'), isTrue);
    expect(await r.trashEntity('ch1', 'chain'), isTrue);
    expect(await r.trashEntity('ghost', 'chain'), isFalse);
    final items = await r.listTrash();
    expect(items.map((i) => i.kind).toSet(), {'template', 'snippet', 'pattern', 'chain'});
    for (final i in items) {
      await r.restoreTrash(i.entryId);
    }
    final d = await VaultRepository(fs).loadAll();
    expect(d.templates['t1']!.body, 'Hi {{name}}');
    expect(d.snippets['s1']!.trigger, '/sig');
    expect(d.customPatterns['c1']!.template, 'T {{x}}');
    expect(d.chains['ch1']!.steps.single.note, 'first');
  });

  test('trashEntities moves many at once; purge and empty remove for good', () async {
    for (var i = 0; i < 30; i++) {
      await repo.writePrompt(Prompt(id: 'p$i', title: 'Item $i', body: 'b$i'));
    }
    final r = VaultRepository(fs);
    await r.loadAll();
    expect(await r.trashEntities('prompt', [for (var i = 0; i < 30; i++) 'p$i']), 30);
    expect((await r.listTrash()).length, 30);
    expect(fs.files.keys.where((k) => k.startsWith('$kPromptsDir/')), isEmpty);

    // age half of them past the retention limit
    final old = (await r.listTrash()).take(10).toList();
    for (final t in old) {
      final path = '$kTrashDir/${t.entryId}/meta.json';
      fs.files[path] = fs.files[path]!.replaceFirst('"deletedAt":${t.deletedAt}', '"deletedAt":1000');
    }
    expect(await r.purgeTrash(olderThanDays: 30), 10);
    expect((await r.listTrash()).length, 20);
    expect(await r.emptyTrash(), 20);
    expect((await r.listTrash()), isEmpty);
  });

  test('leftover temp files are cleaned up', () async {
    fs.files['$kPromptsDir/Half written.md.123_1.pftmp'] = 'partial';
    fs.files['$kMetaDir/settings.json.9_2.pftmp'] = 'partial';
    await repo.maintenance();
    expect(fs.files.keys.where((k) => k.endsWith('.pftmp')), isEmpty);
  });

  group('on a real folder', () {
    late Directory dir;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pf_vault_test_');
    });

    test('overlapping writes to one file never corrupt it or leave temp files', () async {
      final io = IoVaultFs(dir.path);
      final r = VaultRepository(io);
      await r.init();
      final p = Prompt(id: 'x', title: 'Shared', body: 'start');
      await r.writePrompt(p);
      await Future.wait([for (var i = 0; i < 30; i++) r.writePrompt(p.clone()..body = 'version $i of the text')]);
      final data = await VaultRepository(IoVaultFs(dir.path)).loadAll();
      expect(data.prompts.length, 1);
      expect(data.prompts['x']!.body, 'version 29 of the text');
      final leftovers = dir.listSync(recursive: true).where((e) => e.path.endsWith('.pftmp')).toList();
      expect(leftovers, isEmpty);
    });

    test('listEntries reports size and time, and skips temp and hidden files', () async {
      final io = IoVaultFs(dir.path);
      await io.writeString('Prompts/a.md', 'hello');
      await io.writeString('Prompts/b.md', 'hello world');
      File('${dir.path}/Prompts/ghost.md.1_1.pftmp').writeAsStringSync('x');
      File('${dir.path}/Prompts/.hidden.md').writeAsStringSync('x');
      final entries = await io.listEntries('Prompts');
      expect(entries.map((e) => e.path).toList(), ['Prompts/a.md', 'Prompts/b.md']);
      expect(entries.first.size, 5);
      expect(entries.last.size, 11);
      expect(entries.first.modifiedMs > 0, isTrue);
      expect(await io.listEntries('Nope'), isEmpty);
    });

    test('cleanTemp removes only old temp files', () async {
      final io = IoVaultFs(dir.path);
      await io.writeString('Prompts/keep.md', 'x');
      final stale = File('${dir.path}/Prompts/old.md.1_1.pftmp')..writeAsStringSync('x');
      stale.setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 2)));
      File('${dir.path}/Prompts/fresh.md.2_2.pftmp').writeAsStringSync('x');
      final n = await io.cleanTemp('Prompts');
      expect(n, 1);
      expect(stale.existsSync(), isFalse);
      expect(File('${dir.path}/Prompts/fresh.md.2_2.pftmp').existsSync(), isTrue);
      expect(File('${dir.path}/Prompts/keep.md').existsSync(), isTrue);
    });

    test('trash round-trips on disk', () async {
      final io = IoVaultFs(dir.path);
      final r = VaultRepository(io);
      await r.init();
      await r.writePrompt(Prompt(id: 'd1', title: 'On disk', body: 'persisted'));
      await r.writeVersion(PromptVersion(promptId: 'd1', versionNum: 1, title: 'On disk', body: 'older'));
      final loaded = VaultRepository(io);
      await loaded.loadAll();
      expect(await loaded.trashEntity('d1', 'prompt'), isTrue);
      expect(Directory('${dir.path}/Prompts').listSync(), isEmpty);
      expect(Directory('${dir.path}/.promptforge/versions/d1').existsSync(), isFalse);
      final item = (await loaded.listTrash()).single;
      await loaded.restoreTrash(item.entryId);
      final data = await VaultRepository(io).loadAll();
      expect(data.prompts['d1']!.body, 'persisted');
      expect((await VaultRepository(io).listVersions('d1')).single.body, 'older');
    });
  });
}
