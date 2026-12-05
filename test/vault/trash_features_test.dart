import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/data/vault/vault_fs.dart';
import 'package:prompt_forge/data/vault/vault_repository.dart';
import 'package:prompt_forge/domain/models.dart';

void main() {
  late MemoryVaultFs fs;
  late VaultRepository r;

  setUp(() async {
    fs = MemoryVaultFs();
    r = VaultRepository(fs);
    await r.init();
  });

  test('a trashed item remembers its id, a short preview and its word count', () async {
    await r.writePrompt(Prompt(id: 'p1', title: 'Long one', body: 'You are a   helpful\n\nassistant. ' * 30));
    await r.writePrompt(Prompt(id: 'p2', title: 'Short', body: 'short body'));
    await r.loadAll();
    await r.trashEntity('p1', 'prompt');
    await r.trashEntity('p2', 'prompt');
    final items = await r.listTrash();
    final long = items.firstWhere((t) => t.title == 'Long one');
    expect(long.itemId, 'p1');
    expect(long.preview.length, lessThanOrEqualTo(201));
    expect(long.preview.contains('\n'), isFalse);
    expect(long.preview.contains('  '), isFalse);
    expect(long.words, greaterThan(50));
    final short = items.firstWhere((t) => t.title == 'Short');
    expect(short.preview, 'short body');
    expect(short.words, 2);
  });

  test('the saved text of a trashed item can be read for the preview', () async {
    await r.writePrompt(Prompt(id: 'p1', title: 'Peek', body: 'secret sauce'));
    await r.loadAll();
    await r.trashEntity('p1', 'prompt');
    final entry = (await r.listTrash()).single.entryId;
    final note = await r.readTrashNote(entry);
    expect(note, isNotNull);
    expect(note!.body, contains('secret sauce'));
    expect(await r.readTrashNote('missing'), isNull);
  });

  test('daysLeft counts down to the automatic clean-up', () {
    const day = 86400000;
    const t = TrashItem(entryId: 'e', kind: 'prompt', title: 'x', originalName: 'x.md', deletedAt: 1000000, chars: 1, versionCount: 0);
    expect(t.daysLeft(30, now: t.deletedAt + 1000), 30);
    expect(t.daysLeft(30, now: t.deletedAt + 29 * day + 1000), 1);
    expect(t.daysLeft(30, now: t.deletedAt + 31 * day), 0);
    expect(t.daysLeft(0), isNull, reason: 'auto-delete off');
  });

  test('restore many and delete many skip broken entries and keep going', () async {
    await r.writePrompt(Prompt(id: 'a', title: 'Alpha', body: 'a'));
    await r.writePrompt(Prompt(id: 'b', title: 'Beta', body: 'b'));
    await r.loadAll();
    await r.trashEntity('a', 'prompt');
    await r.trashEntity('b', 'prompt');
    final ids = (await r.listTrash()).map((t) => t.entryId).toList();

    final titles = await r.restoreTrashMany([ids.first, 'ghost', ids.last]);
    expect(titles.length, 2);
    expect(await r.listTrash(), isEmpty);
    expect((await r.loadAll()).prompts.length, 2);

    await r.trashEntity('a', 'prompt');
    await r.trashEntity('b', 'prompt');
    final gone = await r.deleteTrashMany((await r.listTrash()).map((t) => t.entryId));
    expect(gone, 2);
    expect(await r.listTrash(), isEmpty);
  });

  test('entries written by an older version still list', () async {
    fs.files['$kTrashDir/1__prompt__old/meta.json'] = '{"kind":"prompt","id":"old","name":"Old.md","title":"Old","deletedAt":1,"chars":3,"versions":0}';
    fs.files['$kTrashDir/1__prompt__old/item.md'] = 'hello';
    final t = (await r.listTrash()).single;
    expect(t.title, 'Old');
    expect(t.itemId, 'old');
    expect(t.preview, '');
    expect(t.words, 0);
  });
}
