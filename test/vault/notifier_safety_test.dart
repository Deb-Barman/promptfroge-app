import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/core/async_queue.dart';
import 'package:prompt_forge/data/vault/vault_fs.dart';
import 'package:prompt_forge/data/vault/vault_repository.dart';
import 'package:prompt_forge/domain/models.dart';
import 'package:prompt_forge/state/vault_notifier.dart';

void main() {
  late ProviderContainer c;
  late MemoryVaultFs fs;
  late VaultNotifier n;

  setUp(() async {
    c = ProviderContainer();
    addTearDown(c.dispose);
    fs = MemoryVaultFs();
    n = c.read(vaultProvider.notifier);
    await n.openWithFs(fs);
  });

  VaultState s() => c.read(vaultProvider);

  test('AsyncQueue runs operations in order and survives a failing one', () async {
    final q = AsyncQueue();
    final order = <int>[];
    final a = q.run(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      order.add(1);
      return 1;
    });
    final b = q.run<int>(() async {
      order.add(2);
      throw StateError('boom');
    });
    final d = q.run(() async {
      order.add(3);
      return 3;
    });
    expect(await a, 1);
    var failed = false;
    try {
      await b;
    } catch (_) {
      failed = true;
    }
    expect(failed, isTrue);
    expect(await d, 3);
    expect(order, [1, 2, 3]);
  });

  test('overlapping changes to one prompt are all kept (no lost updates)', () async {
    final p = await n.savePrompt(Prompt(title: 'Counter', body: 'x'));
    await Future.wait([for (var i = 0; i < 20; i++) n.incrementUse(p.id)]);
    expect(s().data.prompts[p.id]!.useCount, 20);

    await Future.wait([n.toggleFavorite(p.id), n.togglePinned(p.id), n.toggleBestOf(p.id), n.incrementUse(p.id)]);
    final now = s().data.prompts[p.id]!;
    expect(now.favorite, isTrue);
    expect(now.pinned, isTrue);
    expect(now.bestOf, isTrue);
    expect(now.useCount, 21);

    // and the file on disk agrees with the state
    final disk = await VaultRepository(fs).loadAll();
    expect(disk.prompts[p.id]!.useCount, 21);
    expect(disk.prompts[p.id]!.favorite, isTrue);
  });

  test('a bulk edit changes the app state once, not once per prompt', () async {
    final ids = <String>[];
    for (var i = 0; i < 40; i++) {
      ids.add((await n.savePrompt(Prompt(title: 'P$i', body: 'b'))).id);
    }
    final before = s().revision;
    await n.bulkAddTag(ids, 'batch');
    expect(s().revision, before + 1);
    expect(ids.every((id) => s().data.prompts[id]!.tags.contains('batch')), isTrue);
    final disk = await VaultRepository(fs).loadAll();
    expect(disk.prompts.values.every((p) => p.tags.contains('batch')), isTrue);

    final r2 = s().revision;
    await n.bulkSetArchived(ids, true);
    expect(s().revision, r2 + 1);
    final r3 = s().revision;
    await n.bulkDelete(ids);
    expect(s().revision, r3 + 1);
    expect(s().data.prompts, isEmpty);
  });

  test('deleting goes to the Trash and can be restored with its history', () async {
    final p = await n.savePrompt(Prompt(title: 'Keep me', body: 'version one'));
    await n.createVersion(p.id, note: 'first');
    await n.deletePrompt(p.id);
    expect(s().data.prompts, isEmpty);
    expect(fs.files.keys.where((k) => k.startsWith('$kPromptsDir/')), isEmpty);

    final items = await n.trashItems();
    expect(items.length, 1);
    expect(items.first.title, 'Keep me');
    expect(items.first.versionCount, 1);

    expect(await n.restoreFromTrash(items.first.entryId), 'Keep me');
    expect(s().data.prompts.values.single.body, 'version one');
    expect((await n.allVersions()).values.single.length, 1);
    expect(await n.trashItems(), isEmpty);
  });

  test('bulk delete, clear data and backup-replace all land in the Trash', () async {
    for (var i = 0; i < 5; i++) {
      await n.savePrompt(Prompt(title: 'P$i', body: 'b'));
    }
    await n.saveTemplate(Template(name: 'T1', body: 'x'));
    await n.saveSnippet(Snippet(trigger: '/a', body: 'x'));
    await n.bulkDelete(s().data.prompts.keys.toList());
    await n.clearData('templates');
    await n.clearData('snippets');
    final kinds = (await n.trashItems()).map((t) => t.kind).toList();
    expect(kinds.where((k) => k == 'prompt').length, 5);
    expect(kinds, contains('template'));
    expect(kinds, contains('snippet'));
    expect(s().data.templates, isEmpty);

    // restoring everything brings the vault back
    for (final t in await n.trashItems()) {
      await n.restoreFromTrash(t.entryId);
    }
    expect(s().data.prompts.length, 5);
    expect(s().data.templates.length, 1);
    expect(s().data.snippets.length, 1);

    expect(await n.emptyTrash(), 0);
  });

  test('importRecords saves a batch as one state change', () async {
    final before = s().revision;
    final made = await n.importRecords(prompts: [for (var i = 0; i < 30; i++) Prompt(title: 'Imp $i', body: 'b')]);
    expect(made, 30);
    expect(s().revision, before + 1);
    expect(s().data.prompts.length, 30);
  });

  test('restoring a version while other changes happen keeps both', () async {
    final p = await n.savePrompt(Prompt(title: 'V', body: 'one'));
    await n.createVersion(p.id, note: 'v1');
    await n.savePrompt(s().data.prompts[p.id]!.clone()..body = 'two');
    await Future.wait([n.restoreVersion(p.id, 1), n.toggleFavorite(p.id)]);
    final now = s().data.prompts[p.id]!;
    expect(now.body, 'one');
    expect(now.favorite, isTrue);
  });
}
