import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/data/vault/storage_scanner.dart';
import 'package:prompt_forge/data/vault/vault_fs.dart';
import 'package:prompt_forge/data/vault/vault_repository.dart';
import 'package:prompt_forge/domain/engines/storage.dart';
import 'package:prompt_forge/domain/models.dart';
import 'package:prompt_forge/state/device_settings.dart';
import 'package:prompt_forge/state/storage_policy.dart';
import 'package:prompt_forge/state/vault_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _chars(int n) => List.filled(n, 'x').join();

void main() {
  late ProviderContainer c;
  late MemoryVaultFs fs;
  late VaultNotifier n;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    fs = MemoryVaultFs();
    n = c.read(vaultProvider.notifier);
    await n.openWithFs(fs);
  });

  test('every store is measured on its own', () async {
    fs.files['$kPromptsDir/a.md'] = _chars(100);
    fs.files['$kPromptsDir/b.md'] = _chars(50);
    fs.files['$kTemplatesDir/t.md'] = _chars(30);
    fs.files['$kVersionsDir/p1/v00001.md'] = _chars(40);
    fs.files['$kVersionsDir/p1/v00002.md'] = _chars(40);
    fs.files['$kVersionsDir/p2/v00001.md'] = _chars(10);
    fs.files['$kTrashDir/e1/item.md'] = _chars(70);
    fs.files['$kTrashDir/e1/meta.json'] = '{"deletedAt": 5}';
    fs.files['$kTrashDir/e2/item.md'] = _chars(20);

    final r = await scanStorage(fs, prefsBytes: 25);
    expect(r.bytesOf('prompts'), 150);
    expect(r.filesOf('prompts'), 2);
    expect(r.bytesOf('templates'), 30);
    expect(r.bytesOf('history'), 90);
    expect(r.filesOf('history'), 3);
    expect(r.filesOf('trash'), 2, reason: 'the trash counts items, not files');
    expect(r.bytesOf('trash'), 70 + '{"deletedAt": 5}'.length + 20);
    expect(r.bytesOf('prefs'), 25);
    expect(r.bytesOf('backups'), 0);
    expect(r.total, greaterThanOrEqualTo(150 + 30 + 90));
  });

  test('measureStorage publishes the report and the biggest items are listed', () async {
    await n.savePrompt(Prompt(title: 'Small', body: _chars(10)));
    await n.savePrompt(Prompt(title: 'Large', body: _chars(900)));
    final r = await n.measureStorage();
    expect(r, isNotNull);
    expect(c.read(storageReportProvider)!.bytesOf('prompts'), greaterThan(900));
    final big = await n.largestInStore('prompts');
    expect(big.first.path, contains('Large'));
    expect(big.first.bytes, greaterThan(big.last.bytes));
  });

  test('old versions and deleted items can be reclaimed, and the newest versions stay', () async {
    for (var i = 1; i <= 5; i++) {
      fs.files['$kVersionsDir/p1/v${i.toString().padLeft(5, '0')}.md'] = _chars(100);
    }
    fs.files['$kTrashDir/old/item.md'] = _chars(300);
    fs.files['$kTrashDir/old/meta.json'] = '{"deletedAt": 1000}';
    fs.files['$kTrashDir/new/item.md'] = _chars(300);
    fs.files['$kTrashDir/new/meta.json'] = '{"deletedAt": ${DateTime.now().millisecondsSinceEpoch}}';

    final freedVersions = await reclaimVersions(fs, keepPerPrompt: 2);
    expect(freedVersions, 300);
    expect(fs.files.keys.where((k) => k.startsWith('$kVersionsDir/p1/')).toList()..sort(), ['$kVersionsDir/p1/v00004.md', '$kVersionsDir/p1/v00005.md']);

    final freedOld = await reclaimTrash(fs, olderThanMs: DateTime.now().millisecondsSinceEpoch - 86400000);
    expect(freedOld, greaterThan(300));
    expect(fs.files.keys.any((k) => k.startsWith('$kTrashDir/old/')), isFalse);
    expect(fs.files.keys.any((k) => k.startsWith('$kTrashDir/new/')), isTrue);

    final freedAll = await n.reclaimStorage('trash');
    expect(freedAll, greaterThan(300));
    expect(c.read(storageReportProvider)!.bytesOf('trash'), 0);
  });

  test('"Stop new items" blocks a new prompt once the store is full, but never an edit', () async {
    c.read(storagePolicyProvider.notifier).set(const StoragePolicy(limits: {'prompts': 2000}, modes: {'prompts': kModeBlock}));
    await n.measureStorage();
    final first = await n.savePrompt(Prompt(title: 'First', body: 'short'));
    await n.measureStorage();

    await expectLater(n.savePrompt(Prompt(title: 'Huge', body: _chars(3000))), throwsA(isA<StorageFullException>()));
    expect(c.read(vaultProvider).data.prompts.values.any((p) => p.title == 'Huge'), isFalse);
    expect(c.read(storageNoticeProvider)?.message, contains('Prompts'));

    // editing the prompt that already exists still works, even past the limit
    first.body = _chars(3000);
    final edited = await n.savePrompt(first);
    expect(edited.body.length, 3000);
  });

  test('nothing is blocked or cleaned without limits', () async {
    for (var i = 0; i < 5; i++) {
      await n.savePrompt(Prompt(title: 'P$i', body: _chars(5000)));
    }
    expect(c.read(vaultProvider).data.prompts.length, 5);
    expect(c.read(storageNoticeProvider), isNull);
  });

  test('"Auto-clean" trims old versions to stay under the limit and tells the user', () async {
    for (var i = 1; i <= 6; i++) {
      fs.files['$kVersionsDir/p1/v${i.toString().padLeft(5, '0')}.md'] = _chars(200);
    }
    c.read(storagePolicyProvider.notifier).set(const StoragePolicy(limits: {'history': 600}, modes: {'history': kModeClean}));
    final r = await n.measureStorage();
    expect(r!.bytesOf('history'), lessThanOrEqualTo(600));
    expect(fs.files.keys.where((k) => k.startsWith('$kVersionsDir/p1/')).length, lessThan(6));
    expect(c.read(storageNoticeProvider)?.message, contains('freed'));
  });

  test('a whole-app cap in clean mode empties the trash first', () async {
    fs.files['$kPromptsDir/keep.md'] = _chars(400);
    fs.files['$kTrashDir/a/item.md'] = _chars(1000);
    fs.files['$kTrashDir/a/meta.json'] = '{"deletedAt": 1}';
    c.read(storagePolicyProvider.notifier).set(const StoragePolicy(totalLimit: 800, totalMode: kModeClean));
    final r = await n.measureStorage();
    expect(r!.bytesOf('trash'), 0);
    expect(r.bytesOf('prompts'), 400, reason: 'prompts are never cleaned');
  });
}
