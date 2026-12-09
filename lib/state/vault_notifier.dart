import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/async_queue.dart';
import '../core/util.dart';
import '../data/vault/frontmatter.dart' show ParsedNote;
import '../domain/engines/dna_registry.dart';
import '../data/vault/vault_fs.dart';
import '../data/vault/safety_backup.dart';
import '../data/vault/storage_scanner.dart';
import '../data/vault/vault_copy.dart';
import '../data/vault/vault_location.dart';
import '../data/vault/vault_repository.dart';
import '../domain/engines/exporter.dart';
import '../domain/engines/importer.dart';
import '../domain/engines/search_engine.dart';
import '../domain/engines/storage.dart';
import '../domain/models.dart';
import 'device_settings.dart';
import 'storage_policy.dart';

enum VaultStatus { none, loading, ready, error }

class VaultState {
  final VaultStatus status;
  final VaultData data;
  final String? rootPath;
  final String? error;

  /// Bumped on every change so cheap "did anything change" checks are possible.
  final int revision;

  VaultState({this.status = VaultStatus.none, VaultData? data, this.rootPath, this.error, this.revision = 0}) : data = data ?? VaultData();

  bool get isReady => status == VaultStatus.ready;
}

class RestoreSummary {
  final Map<String, int> counts;
  const RestoreSummary(this.counts);
}

/// Single source of truth for everything stored in the vault folder.
class VaultNotifier extends Notifier<VaultState> {
  VaultRepository? _repo;

  /// Every change to prompts (and the full rescan / restore) goes through this queue, one at a time, so overlapping
  /// actions can never read a prompt, change it and then overwrite a newer change.
  final AsyncQueue _q = AsyncQueue();

  Timer? _measureTimer;
  bool _measuring = false;
  bool _measureAgain = false;

  @override
  VaultState build() {
    ref.onDispose(() => _measureTimer?.cancel());
    return VaultState();
  }

  VaultLocationService get location => VaultLocationService(ref.read(sharedPrefsProvider));

  VaultData get _d => state.data;

  void _emit(VaultData d) {
    DnaRegistry.apply(d.settings.dnaElements);
    state = VaultState(status: VaultStatus.ready, data: d, rootPath: state.rootPath, revision: state.revision + 1);
    _scheduleMeasure();
  }

  // ----------------------------------------------------------- open / close

  /// Opens the previously used vault, if there is one and it is still accessible.
  Future<void> bootstrap() async {
    final path = location.savedPath;
    if (path == null) return;
    await openVault(path, remember: false);
  }

  Future<void> createDefaultVault() async {
    final path = await location.defaultVaultPath();
    await openVault(path);
  }

  /// Returns false if the user cancelled the picker. Throws [VaultAccessException] when access is denied.
  Future<bool> pickAndOpen() async {
    final path = await location.pickFolder();
    if (path == null) return false;
    await openVault(path);
    return true;
  }

  Future<void> openVault(String path, {bool remember = true}) async {
    state = VaultState(status: VaultStatus.loading, rootPath: path, revision: state.revision);
    try {
      if (!await location.isUsable(path)) {
        throw VaultAccessException('Cannot write to "$path". Pick the folder again or create a new vault.');
      }
      final repo = VaultRepository(IoVaultFs(path));
      final data = await repo.loadAll();
      _repo = repo;
      if (remember) await location.savePath(path);
      state = VaultState(status: VaultStatus.ready, data: data, rootPath: path, revision: state.revision + 1);
      // Never delays opening: removes interrupted-write leftovers and trash older than 30 days.
      unawaited(repo.maintenance(trashDays: _trashDays()));
    } catch (e) {
      _repo = null;
      state = VaultState(status: VaultStatus.error, rootPath: path, error: e.toString(), revision: state.revision + 1);
    }
  }

  /// Test hook: use an in-memory file system.
  Future<void> openWithFs(VaultFs fs) async {
    final repo = VaultRepository(fs);
    final data = await repo.loadAll();
    _repo = repo;
    state = VaultState(status: VaultStatus.ready, data: data, rootPath: fs.rootPath, revision: state.revision + 1);
    _scheduleMeasure();
  }

  /// Re-reads the folder (picks up files changed outside the app, like Obsidian does).
  Future<void> rescan() => _q.run(() async {
        final repo = _repo;
        if (repo == null) return;
        final data = await repo.loadAll();
        _emit(data);
      });

  Future<void> closeVault() async {
    await location.forget();
    _repo = null;
    state = VaultState(revision: state.revision + 1);
  }

  VaultRepository get _r {
    final r = _repo;
    if (r == null) throw StateError('No vault is open');
    return r;
  }

  // ---------------------------------------------------------------- prompts

  Prompt newPrompt({String title = '', String body = '', String category = 'custom', List<String>? tags, String format = 'text', List<PromptBlock>? blocks}) =>
      Prompt(title: title, body: body, category: category, tags: tags, format: format, blocks: blocks);

  Prompt? prompt(String id) => _d.prompts[id];

  /// Writes the prompt file and returns the stored copy. [touch] updates `updatedAt`.
  Future<Prompt> savePrompt(Prompt p, {bool touch = true}) => _q.run(() => _savePromptNow(p, touch: touch));

  Future<Prompt> _savePromptNow(Prompt p, {bool touch = true}) async {
    if (!_d.prompts.containsKey(p.id)) _guardNew('prompts', p.body.length + p.title.length + 600);
    final copy = p.clone();
    copy.title = Utils.truncate(copy.title, 200);
    if (touch) copy.updatedAt = Utils.nowMs();
    await _r.writePrompt(copy);
    final map = Map<String, Prompt>.of(_d.prompts)..[copy.id] = copy;
    _emit(_d.copyWith(prompts: map));
    return copy;
  }

  /// Saves many prompts as one step: one write each, but the app state changes (and screens rebuild) only once.
  Future<List<Prompt>> savePrompts(Iterable<Prompt> prompts) => _q.run(() async {
        final fresh = prompts.where((x) => !_d.prompts.containsKey(x.id)).toList();
        if (fresh.isNotEmpty) _guardNew('prompts', fresh.fold<int>(0, (a, x) => a + x.body.length + x.title.length + 600));
        final map = Map<String, Prompt>.of(_d.prompts);
        final saved = <Prompt>[];
        try {
          for (final p in prompts) {
            final copy = p.clone();
            copy.title = Utils.truncate(copy.title, 200);
            copy.updatedAt = Utils.nowMs();
            await _r.writePrompt(copy);
            map[copy.id] = copy;
            saved.add(copy);
          }
        } finally {
          if (saved.isNotEmpty) _emit(_d.copyWith(prompts: map));
        }
        return saved;
      });

  /// Moves prompts (with their version history) to the Trash. Restore them from there.
  Future<void> deletePrompt(String id) => _q.run(() => _trashPromptsNow([id]));

  Future<int> _trashPromptsNow(Iterable<String> ids) async {
    final list = ids.where((id) => _d.prompts.containsKey(id)).toList();
    if (list.isEmpty) return 0;
    await _r.trashEntities('prompt', list);
    final gone = list.toSet();
    final map = Map<String, Prompt>.of(_d.prompts)..removeWhere((k, _) => gone.contains(k));
    final groups = _stripFromGroups(gone);
    _emit(_d.copyWith(prompts: map, groups: groups));
    await _r.writeGroups(groups.values);
    return list.length;
  }

  Map<String, Group> _stripFromGroups(Set<String> ids) {
    final out = <String, Group>{};
    for (final g in _d.groups.values) {
      final c = g.clone()..memberIds.removeWhere(ids.contains);
      out[c.id] = c;
    }
    return out;
  }

  Future<Prompt> duplicatePrompt(String id) async {
    final src = _d.prompts[id];
    if (src == null) throw StateError('Prompt not found');
    final c = src.clone()
      ..id = Utils.uid('pr')
      ..title = '${src.displayTitle} (copy)'
      ..path = null
      ..currentVersion = 1
      ..useCount = 0
      ..favorite = false
      ..pinned = false
      ..bestOf = false
      ..createdAt = Utils.nowMs();
    return savePrompt(c);
  }

  /// Changes one prompt. The prompt is read when its turn comes, not when the call was made, so a change that landed
  /// in between (an autosave, another toggle) is never lost.
  Future<void> _mutate(String id, void Function(Prompt p) fn, {bool touch = false}) => _mutateMany([id], fn, touch: touch);

  /// [_mutate] for many prompts: one queue turn, one state update at the end.
  Future<void> _mutateMany(Iterable<String> ids, void Function(Prompt p) fn, {bool touch = false}) => _q.run(() async {
        final map = Map<String, Prompt>.of(_d.prompts);
        var changed = false;
        try {
          for (final id in ids) {
            final p = map[id];
            if (p == null) continue;
            final c = p.clone();
            fn(c);
            c.title = Utils.truncate(c.title, 200);
            if (touch) c.updatedAt = Utils.nowMs();
            await _r.writePrompt(c);
            map[id] = c;
            changed = true;
          }
        } finally {
          if (changed) _emit(_d.copyWith(prompts: map));
        }
      });

  Future<void> toggleFavorite(String id) => _mutate(id, (p) => p.favorite = !p.favorite);
  Future<void> togglePinned(String id) => _mutate(id, (p) => p.pinned = !p.pinned);
  Future<void> toggleBestOf(String id) => _mutate(id, (p) => p.bestOf = !p.bestOf);
  Future<void> setArchived(String id, bool v) => _mutate(id, (p) => p.archived = v);
  Future<void> setStatus(String id, String status) => _mutate(id, (p) => p.status = status);
  Future<void> incrementUse(String id) => _mutate(id, (p) => p.useCount++);
  Future<void> flagRevisit(String id, String note) => _mutate(id, (p) => p.needsRevisit = NeedsRevisit(note: note, flaggedAt: Utils.nowMs()));
  Future<void> clearRevisit(String id) => _mutate(id, (p) => p.needsRevisit = null);
  Future<void> setEdgeCheck(String id, String checkId, bool on) => _mutate(id, (p) {
        if (on) {
          p.edgeCaseChecks[checkId] = true;
        } else {
          p.edgeCaseChecks.remove(checkId);
        }
      });

  Future<void> bulkSetArchived(Iterable<String> ids, bool v) => _mutateMany(ids, (p) => p.archived = v);

  Future<void> bulkDelete(Iterable<String> ids) => _q.run(() => _trashPromptsNow(ids));

  Future<void> bulkAddTag(Iterable<String> ids, String tag) async {
    final t = tag.trim().replaceFirst('#', '');
    if (t.isEmpty) return;
    await _mutateMany(ids, (p) {
      if (!p.tags.contains(t)) p.tags.add(t);
    });
  }

  Future<void> bulkSetCategory(Iterable<String> ids, String category) => _mutateMany(ids, (p) => p.category = category);

  Future<void> bulkSetStatus(Iterable<String> ids, String status) => _mutateMany(ids, (p) => p.status = status);

  // --------------------------------------------------------------- versions

  Future<List<PromptVersion>> versionsOf(String promptId) => _r.listVersions(promptId);

  /// Snapshots the stored prompt as the next version (same rules as the HTML app).
  Future<PromptVersion?> createVersion(String promptId, {String note = ''}) async {
    final p = _d.prompts[promptId];
    if (p == null) return null;
    _guardNew('history', p.body.length + 500);
    final existing = await _r.listVersions(promptId);
    final next = existing.isEmpty ? 1 : existing.last.versionNum + 1;
    final v = PromptVersion(promptId: promptId, versionNum: next, title: p.title, body: p.body, note: note.trim());
    await _r.writeVersion(v);
    await _mutate(promptId, (x) => x.currentVersion = next, touch: true);
    final all = [...existing, v];
    final limit = _d.settings.versionRetention;
    if (limit > 0 && all.length > limit) {
      for (final old in all.sublist(0, all.length - limit)) {
        await _r.removeVersion(promptId, old.versionNum);
      }
    }
    return v;
  }

  Future<Prompt?> restoreVersion(String promptId, int versionNum) async {
    final versions = await _r.listVersions(promptId);
    PromptVersion? v;
    for (final x in versions) {
      if (x.versionNum == versionNum) v = x;
    }
    final p = _d.prompts[promptId];
    if (v == null || p == null) return null;
    // Never lose the current text: snapshot it first unless it already equals the latest version.
    if (versions.isEmpty || versions.last.body != p.body) {
      await createVersion(promptId, note: 'Before restoring v$versionNum');
    }
    final restored = v;
    await _mutate(promptId, (x) {
      x.body = restored.body;
      x.title = restored.title;
    }, touch: true);
    await createVersion(promptId, note: 'Restored from v$versionNum');
    return _d.prompts[promptId];
  }

  Future<void> deleteVersion(String promptId, int versionNum) => _r.removeVersion(promptId, versionNum);

  /// Edits the note of one saved version ("Before the big rewrite").
  Future<void> updateVersionNote(String promptId, int versionNum, String note) async {
    for (final v in await _r.listVersions(promptId)) {
      if (v.versionNum == versionNum) {
        v.note = note.trim();
        await _r.writeVersion(v);
        return;
      }
    }
  }

  // -------------------------------------------------------------- templates

  Future<Template> saveTemplate(Template t) async {
    if (!_d.templates.containsKey(t.id)) _guardNew('templates', t.body.length + 400);
    final c = t.clone()..updatedAt = Utils.nowMs();
    await _r.writeTemplate(c);
    _emit(_d.copyWith(templates: Map<String, Template>.of(_d.templates)..[c.id] = c));
    return c;
  }

  Future<void> deleteTemplate(String id) async {
    await _r.trashEntity(id, 'template');
    final groups = _stripFromGroups({id});
    _emit(_d.copyWith(templates: Map<String, Template>.of(_d.templates)..remove(id), groups: groups));
    await _r.writeGroups(groups.values);
  }

  Future<void> incrementTemplateUse(String id) async {
    final t = _d.templates[id];
    if (t == null) return;
    final c = t.clone();
    c.useCount++;
    await _r.writeTemplate(c);
    _emit(_d.copyWith(templates: Map<String, Template>.of(_d.templates)..[c.id] = c));
  }

  // --------------------------------------------------------------- snippets

  Future<Snippet> saveSnippet(Snippet s) async {
    if (!_d.snippets.containsKey(s.id)) _guardNew('shortcuts', s.body.length + 300);
    final c = s.clone()..updatedAt = Utils.nowMs();
    if (!c.trigger.startsWith('/')) c.trigger = '/${c.trigger}';
    await _r.writeSnippet(c);
    _emit(_d.copyWith(snippets: Map<String, Snippet>.of(_d.snippets)..[c.id] = c));
    return c;
  }

  Future<void> deleteSnippet(String id) async {
    await _r.trashEntity(id, 'snippet');
    _emit(_d.copyWith(snippets: Map<String, Snippet>.of(_d.snippets)..remove(id)));
  }

  // --------------------------------------------------------------- patterns

  Future<PromptPattern> savePattern(PromptPattern p) async {
    if (!_d.customPatterns.containsKey(p.id)) _guardNew('patterns', p.template.length + 500);
    final c = p.clone()
      ..builtin = false
      ..updatedAt = Utils.nowMs();
    await _r.writePattern(c);
    _emit(_d.copyWith(customPatterns: Map<String, PromptPattern>.of(_d.customPatterns)..[c.id] = c));
    return c;
  }

  Future<void> deletePattern(String id) async {
    await _r.trashEntity(id, 'pattern');
    final groups = _stripFromGroups({id});
    _emit(_d.copyWith(customPatterns: Map<String, PromptPattern>.of(_d.customPatterns)..remove(id), groups: groups));
    await _r.writeGroups(groups.values);
  }

  // ----------------------------------------------------------------- chains

  Future<Chain> saveChain(Chain c) async {
    if (!_d.chains.containsKey(c.id)) _guardNew('chains', c.steps.length * 120 + 400);
    final copy = c.clone()..updatedAt = Utils.nowMs();
    await _r.writeChain(copy);
    _emit(_d.copyWith(chains: Map<String, Chain>.of(_d.chains)..[copy.id] = copy));
    return copy;
  }

  Future<void> deleteChain(String id) async {
    await _r.trashEntity(id, 'chain');
    _emit(_d.copyWith(chains: Map<String, Chain>.of(_d.chains)..remove(id)));
  }

  // ----------------------------------------------------------------- groups

  Future<Group> saveGroup(Group g) async {
    final c = g.clone()..updatedAt = Utils.nowMs();
    final map = Map<String, Group>.of(_d.groups)..[c.id] = c;
    _emit(_d.copyWith(groups: map));
    await _r.writeGroups(map.values);
    return c;
  }

  Future<void> deleteGroup(String id) async {
    final map = Map<String, Group>.of(_d.groups)..remove(id);
    _emit(_d.copyWith(groups: map));
    await _r.writeGroups(map.values);
  }

  Future<void> setGroupMembership(String groupId, String itemId, bool member) async {
    final g = _d.groups[groupId];
    if (g == null) return;
    final c = g.clone();
    if (member) {
      if (!c.memberIds.contains(itemId)) c.memberIds.add(itemId);
    } else {
      c.memberIds.remove(itemId);
    }
    await saveGroup(c);
  }

  // --------------------------------------------------------- saved searches

  Future<SavedSearch> saveSearch(SavedSearch s) async {
    final map = Map<String, SavedSearch>.of(_d.savedSearches)..[s.id] = s;
    _emit(_d.copyWith(savedSearches: map));
    await _r.writeSavedSearches(map.values);
    return s;
  }

  Future<void> deleteSearch(String id) async {
    final map = Map<String, SavedSearch>.of(_d.savedSearches)..remove(id);
    _emit(_d.copyWith(savedSearches: map));
    await _r.writeSavedSearches(map.values);
  }

  // ----------------------------------------------------- builder structures

  Future<BuilderStructure> saveStructure(BuilderStructure s) async {
    s.updatedAt = Utils.nowMs();
    final map = Map<String, BuilderStructure>.of(_d.builderStructures)..[s.id] = s;
    _emit(_d.copyWith(builderStructures: map));
    await _r.writeBuilderStructures(map.values);
    return s;
  }

  Future<void> deleteStructure(String id) async {
    final map = Map<String, BuilderStructure>.of(_d.builderStructures)..remove(id);
    _emit(_d.copyWith(builderStructures: map));
    await _r.writeBuilderStructures(map.values);
  }

  // --------------------------------------------------------------- settings

  Future<void> updateSettings(VaultSettings s) async {
    _emit(_d.copyWith(settings: s));
    await _r.writeSettings(s);
  }

  // ------------------------------------------------------------- clear data

  /// Deletes everything of one kind (the original's "Clear …" buttons). Returns how many items were removed.
  /// kind: prompts | templates | patterns | snippets | chains | groups | history | searches | structures
  Future<int> clearData(String kind) async {
    switch (kind) {
      case 'prompts':
        final ids = _d.prompts.keys.toList();
        await bulkDelete(ids);
        return ids.length;
      case 'templates':
        return _q.run(() async {
          final ids = _d.templates.keys.toList();
          await _r.trashEntities('template', ids);
          final groups = _stripFromGroups(ids.toSet());
          _emit(_d.copyWith(templates: <String, Template>{}, groups: groups));
          await _r.writeGroups(groups.values);
          return ids.length;
        });
      case 'patterns':
        return _q.run(() async {
          final ids = _d.customPatterns.keys.toList();
          await _r.trashEntities('pattern', ids);
          final groups = _stripFromGroups(ids.toSet());
          _emit(_d.copyWith(customPatterns: <String, PromptPattern>{}, groups: groups));
          await _r.writeGroups(groups.values);
          return ids.length;
        });
      case 'snippets':
        return _q.run(() async {
          final ids = _d.snippets.keys.toList();
          await _r.trashEntities('snippet', ids);
          _emit(_d.copyWith(snippets: <String, Snippet>{}));
          return ids.length;
        });
      case 'chains':
        return _q.run(() async {
          final ids = _d.chains.keys.toList();
          await _r.trashEntities('chain', ids);
          _emit(_d.copyWith(chains: <String, Chain>{}));
          return ids.length;
        });
      case 'groups':
        final ids = _d.groups.keys.toList();
        for (final id in ids) {
          await deleteGroup(id);
        }
        return ids.length;
      case 'searches':
        final ids = _d.savedSearches.keys.toList();
        for (final id in ids) {
          await deleteSearch(id);
        }
        return ids.length;
      case 'structures':
        final ids = _d.builderStructures.keys.toList();
        for (final id in ids) {
          await deleteStructure(id);
        }
        return ids.length;
      case 'history':
        var n = 0;
        for (final e in (await allVersions()).entries) {
          for (final v in e.value) {
            await deleteVersion(e.key, v.versionNum);
            n++;
          }
        }
        return n;
    }
    return 0;
  }

  /// Everything above plus Learn progress. The folder itself and your settings stay.
  Future<int> clearEverything() async {
    var n = 0;
    // History first: it is keyed by prompt id, which disappears once prompts are deleted.
    for (final k in const ['history', 'prompts', 'templates', 'patterns', 'snippets', 'chains', 'groups', 'searches', 'structures']) {
      n += await clearData(k);
    }
    await updateSettings(_d.settings.clone()
      ..challengeProgress = <String, bool>{}
      ..challengeAttempts = <String, ChallengeAttempt>{});
    return n;
  }

  // ------------------------------------------------------- backup / restore

  Future<String> exportFullBackup() async {
    final versions = <PromptVersion>[];
    for (final list in (await allVersions()).values) {
      versions.addAll(list);
    }
    return Exporter.fullBackupJson(_d, versions);
  }

  /// Every prompt's saved versions. Read a few prompts at a time, and served from the repository's cache when
  /// nothing changed, so opening History twice does not read the whole history twice.
  Future<Map<String, List<PromptVersion>>> allVersions() async {
    final ids = _d.prompts.keys.toList();
    final out = <String, List<PromptVersion>>{};
    const batch = 12;
    for (var s = 0; s < ids.length; s += batch) {
      final end = math.min(s + batch, ids.length);
      final lists = await Future.wait([for (var k = s; k < end; k++) _r.listVersions(ids[k])]);
      for (var k = 0; k < lists.length; k++) {
        out[ids[s + k]] = lists[k];
      }
    }
    return out;
  }

  /// Restores a parsed backup into the vault folder as real files.
  /// [replace] deletes all existing prompts, templates, patterns, snippets and chains first.
  Future<RestoreSummary> restoreBackup(BackupContents c, {required bool replace}) => _q.run(() => _restoreBackupNow(c, replace: replace));

  Future<RestoreSummary> _restoreBackupNow(BackupContents c, {required bool replace}) async {
    if (replace) {
      // Replaced items go to the Trash, so a restore of the wrong backup can still be undone.
      await _r.trashEntities('prompt', _d.prompts.keys.toList());
      await _r.trashEntities('template', _d.templates.keys.toList());
      await _r.trashEntities('pattern', _d.customPatterns.keys.toList());
      await _r.trashEntities('snippet', _d.snippets.keys.toList());
      await _r.trashEntities('chain', _d.chains.keys.toList());
    }
    final base = replace ? VaultData(settings: _d.settings) : _d;
    final prompts = Map<String, Prompt>.of(base.prompts);
    final templates = Map<String, Template>.of(base.templates);
    final snippets = Map<String, Snippet>.of(base.snippets);
    final patterns = Map<String, PromptPattern>.of(base.customPatterns);
    final chains = Map<String, Chain>.of(base.chains);
    final groups = Map<String, Group>.of(replace ? <String, Group>{} : base.groups);
    final searches = Map<String, SavedSearch>.of(replace ? <String, SavedSearch>{} : base.savedSearches);
    final structs = Map<String, BuilderStructure>.of(replace ? <String, BuilderStructure>{} : base.builderStructures);

    for (final p in c.data.prompts.values) {
      final existing = prompts[p.id];
      if (existing != null) p.path = existing.path;
      await _r.writePrompt(p);
      prompts[p.id] = p;
    }
    for (final t in c.data.templates.values) {
      await _r.writeTemplate(t);
      templates[t.id] = t;
    }
    for (final s in c.data.snippets.values) {
      await _r.writeSnippet(s);
      snippets[s.id] = s;
    }
    for (final p in c.data.customPatterns.values) {
      await _r.writePattern(p);
      patterns[p.id] = p;
    }
    for (final ch in c.data.chains.values) {
      await _r.writeChain(ch);
      chains[ch.id] = ch;
    }
    groups.addAll(c.data.groups);
    searches.addAll(c.data.savedSearches);
    structs.addAll(c.data.builderStructures);
    for (final v in c.versions) {
      await _r.writeVersion(v);
    }

    // settings: custom models merge by id, scalars come from the backup, progress merges.
    final cur = _d.settings.clone();
    final byId = <String, CustomModel>{for (final m in replace ? <CustomModel>[] : cur.customModels) m.id: m};
    for (final m in c.data.settings.customModels) {
      byId[m.id] = m;
    }
    cur.customModels = byId.values.toList();
    cur.selectedModel = c.data.settings.selectedModel;
    cur.scoringProfile = c.data.settings.scoringProfile;
    cur.challengeProgress = {...(replace ? <String, bool>{} : cur.challengeProgress), ...c.data.settings.challengeProgress};
    cur.challengeAttempts = {...(replace ? <String, ChallengeAttempt>{} : cur.challengeAttempts), ...c.data.settings.challengeAttempts};
    cur.volumeCallsPerMonth = c.data.settings.volumeCallsPerMonth;
    cur.defaultCategory = c.data.settings.defaultCategory;

    await _r.writeGroups(groups.values);
    await _r.writeSavedSearches(searches.values);
    await _r.writeBuilderStructures(structs.values);
    await _r.writeSettings(cur);

    _emit(VaultData(
      prompts: prompts,
      templates: templates,
      snippets: snippets,
      customPatterns: patterns,
      chains: chains,
      groups: groups,
      savedSearches: searches,
      builderStructures: structs,
      settings: cur,
    ));
    return RestoreSummary(c.counts);
  }

  /// Imports parsed JSON records (prompts / templates / patterns) as new files.
  Future<int> importRecords({List<Prompt> prompts = const [], List<Template> templates = const [], List<PromptPattern> patterns = const []}) async {
    if (prompts.isNotEmpty) await savePrompts(prompts);
    for (final t in templates) {
      await saveTemplate(t);
    }
    for (final p in patterns) {
      await savePattern(p);
    }
    return prompts.length + templates.length + patterns.length;
  }

  // ---------------------------------------------------------------- storage

  StoragePolicy _policy() {
    try {
      return ref.read(storagePolicyProvider);
    } catch (_) {
      return const StoragePolicy();
    }
  }

  StorageReport? _lastReport() {
    try {
      return ref.read(storageReportProvider);
    } catch (_) {
      return null;
    }
  }

  SharedPreferences? _prefsOrNull() {
    try {
      return ref.read(sharedPrefsProvider);
    } catch (_) {
      return null;
    }
  }

  void _notify(String message) {
    try {
      ref.read(storageNoticeProvider.notifier).state = StorageNotice(message, DateTime.now().microsecondsSinceEpoch);
    } catch (_) {
      // nobody is listening
    }
  }

  /// Stops the creation of a new item when its store (or the whole app) is set to stop at its limit. Throws
  /// [StorageFullException] and tells the user why. Editing what already exists is never stopped.
  void _guardNew(String store, int extraBytes) {
    final policy = _policy();
    if (!policy.hasLimits) return;
    final reason = blockReasonFor(policy: policy, report: _lastReport(), store: store, extraBytes: extraBytes);
    if (reason == null) return;
    _notify(reason);
    throw StorageFullException(reason);
  }

  /// Keeps the numbers fresh a few seconds after the last change, but only while a limit is set (nothing else needs them).
  void _scheduleMeasure() {
    if (_repo == null || !_policy().hasLimits) return;
    _measureTimer?.cancel();
    _measureTimer = Timer(const Duration(seconds: 4), () {
      measureStorage();
    });
  }

  /// Measures every store, applies "Auto-clean" limits, records today's size for the growth chart and publishes the
  /// result in [storageReportProvider]. Returns null when no vault is open.
  Future<StorageReport?> measureStorage() async {
    final repo = _repo;
    if (repo == null) return null;
    if (_measuring) {
      _measureAgain = true;
      return _lastReport();
    }
    _measuring = true;
    try {
      final prefs = _prefsOrNull();
      var report = await scanStorage(repo.fs, prefsBytes: preferencesBytes(prefs), backupsDir: findBackupsDir());
      final policy = _policy();
      if (policy.hasLimits) {
        final freed = await _q.run(() => _autoClean(repo.fs, report, policy));
        if (freed > 0) {
          _notify('Storage tidied up: ${formatBytes(freed)} freed to stay within your limits.');
          report = await scanStorage(repo.fs, prefsBytes: preferencesBytes(prefs), backupsDir: findBackupsDir());
        }
      }
      try {
        ref.read(storageReportProvider.notifier).state = report;
      } catch (_) {
        // the notifier was disposed while measuring
      }
      if (prefs != null) saveStorageHistory(prefs, StorageTrend.record(loadStorageHistory(prefs), DateTime.now(), report.total));
      return report;
    } catch (_) {
      return _lastReport();
    } finally {
      _measuring = false;
      if (_measureAgain) {
        _measureAgain = false;
        unawaited(measureStorage());
      }
    }
  }

  /// Removes leftovers for the stores and the total cap that are set to "Auto-clean". Returns the bytes freed.
  Future<int> _autoClean(VaultFs fs, StorageReport report, StoragePolicy policy) async {
    var freed = 0;
    int excess(int used, int limit) => used - (limit * 0.9).round();

    final trashLimit = policy.limitOf('trash');
    if (policy.modeOf('trash') == kModeClean && trashLimit > 0 && report.bytesOf('trash') > trashLimit) {
      freed += await reclaimTrash(fs, bytesToFree: excess(report.bytesOf('trash'), trashLimit));
    }
    final historyLimit = policy.limitOf('history');
    if (policy.modeOf('history') == kModeClean && historyLimit > 0 && report.bytesOf('history') > historyLimit) {
      final need = excess(report.bytesOf('history'), historyLimit);
      var got = await reclaimVersions(fs, keepPerPrompt: 3, bytesToFree: need);
      if (got < need) got += await reclaimVersions(fs, keepPerPrompt: 1, bytesToFree: need - got);
      freed += got;
    }
    final backupLimit = policy.limitOf('backups');
    if (policy.modeOf('backups') == kModeClean && backupLimit > 0 && report.bytesOf('backups') > backupLimit) {
      final dir = findBackupsDir();
      if (dir != null) freed += await reclaimBackups(dir, keepNewest: 1);
    }
    if (policy.totalLimit > 0 && policy.totalMode == kModeClean) {
      final total = report.total - freed;
      if (total > policy.totalLimit) {
        var need = excess(total, policy.totalLimit);
        final t = await reclaimTrash(fs, bytesToFree: need);
        freed += t;
        need -= t;
        if (need > 0) {
          var v = await reclaimVersions(fs, keepPerPrompt: 3, bytesToFree: need);
          if (v < need) v += await reclaimVersions(fs, keepPerPrompt: 1, bytesToFree: need - v);
          freed += v;
        }
      }
    }
    return freed;
  }

  /// Frees space on request. [action] is "trash" (everything, or only what was deleted more than [olderThanDays]
  /// days ago), "history" (keep the newest [keep] versions of every prompt) or "backups" (keep the newest [keep]).
  /// Returns the bytes freed and measures again.
  Future<int> reclaimStorage(String action, {int keep = 3, int? olderThanDays}) async {
    final repo = _r;
    final freed = await _q.run(() async {
      switch (action) {
        case 'trash':
          final cutoff = olderThanDays == null ? null : Utils.nowMs() - olderThanDays * 86400000;
          return await reclaimTrash(repo.fs, olderThanMs: cutoff);
        case 'history':
          return await reclaimVersions(repo.fs, keepPerPrompt: keep);
        case 'backups':
          final dir = findBackupsDir();
          return dir == null ? 0 : await reclaimBackups(dir, keepNewest: keep);
        default:
          return 0;
      }
    });
    await measureStorage();
    return freed;
  }

  /// The biggest items of a store (for the Storage screen).
  Future<List<BigItem>> largestInStore(String store) => largestItems(_r.fs, store);

  // ----------------------------------------------------------- safety nets

  /// Copies the whole vault to [path] (never overwriting files already there) and switches to it. The old folder is
  /// left as it was, so nothing can be lost by moving.
  Future<CopyResult> moveVaultTo(String path) async {
    final from = state.rootPath;
    if (from == null) throw StateError('No vault is open');
    if (!await location.isUsable(path)) throw VaultAccessException('Cannot write to "$path".');
    final result = await copyVaultFiles(from, path);
    await openVault(path);
    return result;
  }

  /// Writes a rolling JSON backup outside the app's storage (Documents/PromptForge Backups) when the device lets the
  /// app do so. Skipped when switched off, when the vault is empty, or when one was made in the last 6 hours (unless
  /// [force]). Returns the file written, or null.
  Future<String?> autoSafetyBackup({bool force = false}) async {
    try {
      if (!state.isReady) return null;
      final loc = location;
      if (!force) {
        if (!loc.autoBackupEnabled) return null;
        if (_d.prompts.isEmpty && _d.templates.isEmpty && _d.snippets.isEmpty) return null;
        if (Utils.nowMs() - loc.lastAutoBackupMs < 6 * 3600 * 1000) return null;
      }
      final dir = await SafetyBackup.findWritableDir();
      if (dir == null) return null;
      final path = await SafetyBackup.writeRotating(dir, await exportFullBackup());
      await loc.markAutoBackup(Utils.nowMs());
      return path;
    } catch (_) {
      return null; // a safety net must never become a crash
    }
  }

  // ------------------------------------------------------------------ trash

  Future<List<TrashItem>> trashItems() => _r.listTrash();

  /// Puts a trashed item back and reloads the vault. Returns its title, or null if the entry was incomplete.
  Future<String?> restoreFromTrash(String entryId) async {
    final title = await _r.restoreTrash(entryId);
    if (title != null) await rescan();
    return title;
  }

  /// Restores many trashed items and reloads the vault once. Returns the titles that came back.
  Future<List<String>> restoreManyFromTrash(Iterable<String> entryIds) async {
    final titles = await _r.restoreTrashMany(entryIds);
    if (titles.isNotEmpty) await rescan();
    return titles;
  }

  Future<void> deleteFromTrash(String entryId) => _r.deleteTrash(entryId);

  Future<int> deleteManyFromTrash(Iterable<String> entryIds) => _r.deleteTrashMany(entryIds);

  Future<int> emptyTrash() => _r.emptyTrash();

  /// The saved text of a trashed item (for the preview), or null when it is gone.
  Future<ParsedNote?> readTrashNote(String entryId) => _r.readTrashNote(entryId);

  /// Permanently removes trash older than [days] days. Returns how many entries went.
  Future<int> purgeTrashOlderThan(int days) => days <= 0 ? Future<int>.value(0) : _r.purgeTrash(olderThanDays: days);

  /// How long the Trash keeps things (device setting); 30 days when settings are not available.
  int _trashDays() {
    try {
      return ref.read(deviceSettingsProvider).trashDays;
    } catch (_) {
      return 30;
    }
  }
}

final vaultProvider = NotifierProvider<VaultNotifier, VaultState>(VaultNotifier.new);

/// Cheap, lazily rebuilt phrase-suggestion model over the current vault.
class SuggestionHub {
  final SuggestionEngine engine = SuggestionEngine();
  int _rev = -1;

  SuggestionEngine fresh(VaultState s) {
    if (_rev != s.revision) {
      engine.rebuild(s.data);
      _rev = s.revision;
    }
    return engine;
  }
}

final suggestionHubProvider = Provider<SuggestionHub>((ref) => SuggestionHub());
