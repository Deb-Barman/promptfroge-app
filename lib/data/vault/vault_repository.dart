import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../../core/util.dart';
import '../../domain/models.dart';
import 'frontmatter.dart';
import 'vault_fs.dart';

const String kPromptsDir = 'Prompts';
const String kTemplatesDir = 'Templates';
const String kPatternsDir = 'Patterns';
const String kSnippetsDir = 'Snippets';
const String kChainsDir = 'Chains';
const String kMetaDir = '.promptforge';
const String kVersionsDir = '.promptforge/versions';
const String kTrashDir = '.promptforge/trash';

/// How many files are read at the same time while loading (parallel reads, but never an unbounded burst).
const int _kReadBatch = 24;

/// Upper bound for the in-memory version cache (characters of version text).
const int _kVersionCacheChars = 4000000;

/// Entity kinds that can be moved to the trash, and the folder each one lives in.
const Map<String, String> kTrashKinds = {
  'prompt': kPromptsDir,
  'template': kTemplatesDir,
  'pattern': kPatternsDir,
  'snippet': kSnippetsDir,
  'chain': kChainsDir,
};

/// One thing in the trash (a deleted prompt, template, pattern, shortcut or chain).
class TrashItem {
  /// Folder name inside `.promptforge/trash`; the handle for restore / delete.
  final String entryId;

  /// prompt | template | pattern | snippet | chain
  final String kind;
  final String title;
  final String originalName;
  final int deletedAt;
  final int chars;
  final int versionCount;

  /// Id the entity had in the vault (empty for entries written by older versions).
  final String itemId;

  /// First words of the content, so the list can show what was deleted without opening every file
  /// (empty for entries written by older versions; the preview sheet still loads the full text).
  final String preview;

  /// Word count of the content (0 for entries written by older versions).
  final int words;
  const TrashItem({
    required this.entryId,
    required this.kind,
    required this.title,
    required this.originalName,
    required this.deletedAt,
    required this.chars,
    required this.versionCount,
    this.itemId = '',
    this.preview = '',
    this.words = 0,
  });

  /// Whole days left before the automatic clean-up removes this entry, or null when auto-delete is off.
  int? daysLeft(int retentionDays, {int? now}) {
    if (retentionDays <= 0 || deletedAt <= 0) return null;
    final expires = deletedAt + retentionDays * 86400000;
    final left = expires - (now ?? Utils.nowMs());
    if (left <= 0) return 0;
    return (left / 86400000).ceil();
  }
}

class _NoteStamp {
  final int modifiedMs;
  final int size;
  final ParsedNote note;
  const _NoteStamp(this.modifiedMs, this.size, this.note);
}

class _Loaded {
  final String path;
  final ParsedNote note;
  const _Loaded(this.path, this.note);
}

class _VersionCache {
  final String signature;
  final List<PromptVersion> list;
  final int chars;
  const _VersionCache(this.signature, this.list, this.chars);
}

/// Everything loaded from a vault folder.
class VaultData {
  final Map<String, Prompt> prompts;
  final Map<String, Template> templates;
  final Map<String, Snippet> snippets;
  final Map<String, PromptPattern> customPatterns;
  final Map<String, Chain> chains;
  final Map<String, Group> groups;
  final Map<String, SavedSearch> savedSearches;
  final Map<String, BuilderStructure> builderStructures;
  final VaultSettings settings;

  VaultData({
    Map<String, Prompt>? prompts,
    Map<String, Template>? templates,
    Map<String, Snippet>? snippets,
    Map<String, PromptPattern>? customPatterns,
    Map<String, Chain>? chains,
    Map<String, Group>? groups,
    Map<String, SavedSearch>? savedSearches,
    Map<String, BuilderStructure>? builderStructures,
    VaultSettings? settings,
  })  : prompts = prompts ?? <String, Prompt>{},
        templates = templates ?? <String, Template>{},
        snippets = snippets ?? <String, Snippet>{},
        customPatterns = customPatterns ?? <String, PromptPattern>{},
        chains = chains ?? <String, Chain>{},
        groups = groups ?? <String, Group>{},
        savedSearches = savedSearches ?? <String, SavedSearch>{},
        builderStructures = builderStructures ?? <String, BuilderStructure>{},
        settings = settings ?? VaultSettings();

  VaultData copyWith({
    Map<String, Prompt>? prompts,
    Map<String, Template>? templates,
    Map<String, Snippet>? snippets,
    Map<String, PromptPattern>? customPatterns,
    Map<String, Chain>? chains,
    Map<String, Group>? groups,
    Map<String, SavedSearch>? savedSearches,
    Map<String, BuilderStructure>? builderStructures,
    VaultSettings? settings,
  }) =>
      VaultData(
        prompts: prompts ?? this.prompts,
        templates: templates ?? this.templates,
        snippets: snippets ?? this.snippets,
        customPatterns: customPatterns ?? this.customPatterns,
        chains: chains ?? this.chains,
        groups: groups ?? this.groups,
        savedSearches: savedSearches ?? this.savedSearches,
        builderStructures: builderStructures ?? this.builderStructures,
        settings: settings ?? this.settings,
      );
}

/// Reads and writes the vault folder. Every entity is a real file:
///
///   Prompts/<title>.md          frontmatter + prompt body
///   Templates/<name>.md
///   Patterns/<name>.md          user-defined patterns
///   Snippets/<trigger>.md
///   Chains/<name>.md            frontmatter holds the steps, body is the description
///   .promptforge/               app metadata (settings, groups, saved searches, versions)
class VaultRepository {
  final VaultFs fs;
  VaultRepository(this.fs);

  /// id -> relative file path for every loaded file entity (and the reverse, so "who owns this path" is O(1)).
  final Map<String, String> _pathById = <String, String>{};
  final Map<String, String> _idByPath = <String, String>{};

  /// path -> what was parsed the last time the file had this modification time and size. A rescan re-reads only the
  /// files that actually changed.
  final Map<String, _NoteStamp> _noteCache = <String, _NoteStamp>{};

  /// promptId -> parsed versions, valid while the version folder looks the same.
  final Map<String, _VersionCache> _versionCache = <String, _VersionCache>{};
  int _versionCacheChars = 0;

  /// Writes to one file never overlap: each path has a queue.
  final Map<String, Future<void>> _tails = <String, Future<void>>{};

  void _setPath(String id, String path) {
    final old = _pathById[id];
    if (old != null && old != path && _idByPath[old] == id) _idByPath.remove(old);
    _pathById[id] = path;
    _idByPath[path] = id;
  }

  String? _dropPath(String id) {
    final path = _pathById.remove(id);
    if (path != null && _idByPath[path] == id) _idByPath.remove(path);
    return path;
  }

  String get rootPath => fs.rootPath;

  Future<void> init() async {
    for (final d in [kPromptsDir, kTemplatesDir, kPatternsDir, kSnippetsDir, kChainsDir, kMetaDir]) {
      await fs.ensureDir(d);
    }
    if (!await fs.exists('$kMetaDir/vault.json')) {
      await fs.writeString(
          '$kMetaDir/vault.json', const JsonEncoder.withIndent('  ').convert({'app': 'prompt-forge', 'schemaVersion': 1, 'createdAt': Utils.nowMs()}));
    }
  }

  // ---------------------------------------------------------------- loading

  /// Lists a folder and parses its `.md` files. Files are read in parallel batches, and files whose modification time and
  /// size did not change since the last load are not read at all (a rescan only touches what changed).
  Future<List<_Loaded>> _readDir(String dir, Set<String> seenPaths) async {
    final entries = (await fs.listEntries(dir)).where((e) => e.path.endsWith('.md')).toList();
    final results = List<_Loaded?>.filled(entries.length, null);
    final todo = <int>[];
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      seenPaths.add(e.path);
      final c = _noteCache[e.path];
      if (c != null && c.modifiedMs == e.modifiedMs && c.size == e.size) {
        results[i] = _Loaded(e.path, c.note);
      } else {
        todo.add(i);
      }
    }
    for (var s = 0; s < todo.length; s += _kReadBatch) {
      final end = math.min(s + _kReadBatch, todo.length);
      await Future.wait([
        for (var k = s; k < end; k++) _readEntry(entries[todo[k]]).then((l) => results[todo[k]] = l),
      ]);
    }
    return [
      for (final r in results)
        if (r != null) r,
    ];
  }

  Future<_Loaded?> _readEntry(FsEntry e) async {
    final note = await _readNote(e.path);
    if (note == null) return null;
    _noteCache[e.path] = _NoteStamp(e.modifiedMs, e.size, note);
    return _Loaded(e.path, note);
  }

  Future<VaultData> loadAll() async {
    await init();
    _pathById.clear();
    _idByPath.clear();
    final data = VaultData();
    final seenPaths = <String>{};
    final seenIds = <String>{};

    for (final l in await _readDir(kPromptsDir, seenPaths)) {
      final path = l.path;
      final note = l.note;
      final fallbackTitle = _baseName(path);
      final meta = Map<String, dynamic>.from(note.meta);
      var needsWrite = false;
      if (meta['title'] == null) {
        meta['title'] = fallbackTitle;
        needsWrite = true;
      }
      final prompt = Prompt.fromMap(meta, bodyOverride: note.body, path: path);
      if (meta['id'] == null || seenIds.contains(prompt.id)) {
        if (seenIds.contains(prompt.id)) prompt.id = Utils.uid('pr');
        needsWrite = true;
      }
      seenIds.add(prompt.id);
      _setPath(prompt.id, path);
      data.prompts[prompt.id] = prompt;
      if (needsWrite) await _writeNote(path, prompt.metaMap(), prompt.body);
    }

    for (final l in await _readDir(kTemplatesDir, seenPaths)) {
      final path = l.path;
      final note = l.note;
      final meta = Map<String, dynamic>.from(note.meta);
      final noId = meta['id'] == null;
      meta['name'] ??= _baseName(path);
      final t = Template.fromMap(meta, bodyOverride: note.body, path: path);
      if (seenIds.contains(t.id)) t.id = Utils.uid('tpl');
      seenIds.add(t.id);
      _setPath(t.id, path);
      data.templates[t.id] = t;
      if (noId) await _writeNote(path, t.metaMap(), t.body);
    }

    for (final l in await _readDir(kPatternsDir, seenPaths)) {
      final path = l.path;
      final note = l.note;
      final meta = Map<String, dynamic>.from(note.meta);
      final noId = meta['id'] == null;
      meta['name'] ??= _baseName(path);
      final pat = PromptPattern.fromMap(meta, bodyOverride: note.body, path: path);
      if (seenIds.contains(pat.id)) pat.id = Utils.uid('cpat');
      seenIds.add(pat.id);
      _setPath(pat.id, path);
      data.customPatterns[pat.id] = pat;
      if (noId) await _writeNote(path, pat.metaMap(), pat.template);
    }

    for (final l in await _readDir(kSnippetsDir, seenPaths)) {
      final path = l.path;
      final note = l.note;
      final meta = Map<String, dynamic>.from(note.meta);
      final noId = meta['id'] == null;
      meta['trigger'] ??= '/${_baseName(path)}';
      final s = Snippet.fromMap(meta, bodyOverride: note.body, path: path);
      if (seenIds.contains(s.id)) s.id = Utils.uid('snip');
      seenIds.add(s.id);
      _setPath(s.id, path);
      data.snippets[s.id] = s;
      if (noId) await _writeNote(path, s.metaMap(), s.body);
    }

    for (final l in await _readDir(kChainsDir, seenPaths)) {
      final path = l.path;
      final note = l.note;
      final meta = Map<String, dynamic>.from(note.meta);
      final noId = meta['id'] == null;
      meta['name'] ??= _baseName(path);
      meta['description'] = note.body;
      final c = Chain.fromMap(meta, path: path);
      if (seenIds.contains(c.id)) c.id = Utils.uid('chain');
      seenIds.add(c.id);
      _setPath(c.id, path);
      data.chains[c.id] = c;
      if (noId) await _writeNote(path, _chainMeta(c), c.description);
    }

    // Forget cache entries of files that no longer exist (keeps the cache the size of the vault).
    _noteCache.removeWhere((k, _) => !seenPaths.contains(k));

    for (final g in await _readJsonList('$kMetaDir/groups.json')) {
      final grp = Group.fromMap(g);
      data.groups[grp.id] = grp;
    }
    for (final s in await _readJsonList('$kMetaDir/saved-searches.json')) {
      final ss = SavedSearch.fromMap(s);
      data.savedSearches[ss.id] = ss;
    }
    for (final s in await _readJsonList('$kMetaDir/builder-structures.json')) {
      final bs = BuilderStructure.fromMap(s);
      data.builderStructures[bs.id] = bs;
    }
    final settingsRaw = await fs.readString('$kMetaDir/settings.json');
    VaultSettings settings = VaultSettings();
    if (settingsRaw != null) {
      try {
        settings = VaultSettings.fromMap(Map<String, dynamic>.from(jsonDecode(settingsRaw) as Map));
      } catch (_) {}
    }
    return data.copyWith(settings: settings);
  }

  /// Housekeeping that must never delay opening the vault: removes temp files left by an interrupted write and
  /// permanently deletes trash older than [trashDays] days (0 keeps the trash forever).
  Future<void> maintenance({int trashDays = 30}) async {
    try {
      for (final d in [kPromptsDir, kTemplatesDir, kPatternsDir, kSnippetsDir, kChainsDir, kMetaDir]) {
        await fs.cleanTemp(d);
      }
      if (trashDays > 0) await purgeTrash(olderThanDays: trashDays);
    } catch (_) {
      // best effort
    }
  }

  // --------------------------------------------------------------- prompts

  /// Allocates a free file name, writes the note and removes the file the entity used before a rename, one at a time
  /// per folder so two entities with the same title can never be given the same file.
  Future<String> _place(String dir, String base, String id, Map<String, dynamic> meta, String body) => _serial<String>('place:$dir', () async {
        final path = await _allocate(dir, base, id, '.md');
        await _writeNote(path, meta, body);
        await _moveIfRenamed(id, path);
        _setPath(id, path);
        return path;
      });

  Future<Prompt> writePrompt(Prompt p) async {
    p.path = await _place(kPromptsDir, Utils.fileSafe(p.title), p.id, p.metaMap(), p.body);
    return p;
  }

  /// Permanently deletes the file and the version history. The app itself uses [trashEntity] instead.
  Future<void> removePrompt(String id) async {
    await _removeFile(id);
    await fs.deleteDir('$kVersionsDir/$id');
    _dropVersionCache(id);
  }

  // ------------------------------------------------------------- templates

  Future<Template> writeTemplate(Template t) async {
    t.path = await _place(kTemplatesDir, Utils.fileSafe(t.name), t.id, t.metaMap(), t.body);
    return t;
  }

  Future<void> removeTemplate(String id) => _removeFile(id);

  // -------------------------------------------------------------- patterns

  Future<PromptPattern> writePattern(PromptPattern p) async {
    p.path = await _place(kPatternsDir, Utils.fileSafe(p.name), p.id, p.metaMap(), p.template);
    return p;
  }

  Future<void> removePattern(String id) => _removeFile(id);

  // -------------------------------------------------------------- snippets

  Future<Snippet> writeSnippet(Snippet s) async {
    final base = Utils.fileSafe(s.trigger.replaceFirst('/', ''), fallback: 'snippet');
    s.path = await _place(kSnippetsDir, base, s.id, s.metaMap(), s.body);
    return s;
  }

  Future<void> removeSnippet(String id) => _removeFile(id);

  // ---------------------------------------------------------------- chains

  Map<String, dynamic> _chainMeta(Chain c) => {
        'id': c.id,
        'name': c.name,
        'steps': c.steps.map((s) => s.toMap()).toList(),
        'createdAt': c.createdAt,
        'updatedAt': c.updatedAt,
      };

  Future<Chain> writeChain(Chain c) async {
    c.path = await _place(kChainsDir, Utils.fileSafe(c.name), c.id, _chainMeta(c), c.description);
    return c;
  }

  Future<void> removeChain(String id) => _removeFile(id);

  // ------------------------------------------------------------ meta files

  Future<void> writeGroups(Iterable<Group> groups) => _writeJson('$kMetaDir/groups.json', groups.map((g) => g.toMap()).toList());

  Future<void> writeSavedSearches(Iterable<SavedSearch> s) => _writeJson('$kMetaDir/saved-searches.json', s.map((e) => e.toMap()).toList());

  Future<void> writeBuilderStructures(Iterable<BuilderStructure> s) =>
      _writeJson('$kMetaDir/builder-structures.json', s.map((e) => e.toMap()).toList());

  Future<void> writeSettings(VaultSettings s) => _writeJson('$kMetaDir/settings.json', s.toMap());

  // -------------------------------------------------------------- versions

  String _versionPath(String promptId, int num) => '$kVersionsDir/$promptId/v${num.toString().padLeft(5, '0')}.md';

  PromptVersion _copyVersion(PromptVersion v) =>
      PromptVersion(id: v.id, promptId: v.promptId, versionNum: v.versionNum, title: v.title, body: v.body, note: v.note, createdAt: v.createdAt);

  void _dropVersionCache(String promptId) {
    final c = _versionCache.remove(promptId);
    if (c != null) _versionCacheChars -= c.chars;
  }

  void _storeVersionCache(String promptId, _VersionCache c) {
    _dropVersionCache(promptId);
    _versionCache[promptId] = c;
    _versionCacheChars += c.chars;
    while (_versionCacheChars > _kVersionCacheChars && _versionCache.length > 1) {
      _dropVersionCache(_versionCache.keys.first); // the least recently used
    }
  }

  /// All saved versions of one prompt, oldest first. The result is cached until the folder changes, so screens that
  /// ask again (History, Date search, export) cost one directory listing instead of re-reading every file.
  Future<List<PromptVersion>> listVersions(String promptId) async {
    final entries = (await fs.listEntries('$kVersionsDir/$promptId')).where((e) => e.path.endsWith('.md')).toList();
    if (entries.isEmpty) {
      _dropVersionCache(promptId);
      return <PromptVersion>[];
    }
    final signature = entries.map((e) => '${e.path}|${e.modifiedMs}|${e.size}').join(';');
    final hit = _versionCache[promptId];
    if (hit != null && hit.signature == signature) {
      _versionCache.remove(promptId); // re-insert: most recently used
      _versionCache[promptId] = hit;
      return hit.list.map(_copyVersion).toList();
    }
    final out = <PromptVersion>[];
    var chars = 0;
    for (var s = 0; s < entries.length; s += _kReadBatch) {
      final end = math.min(s + _kReadBatch, entries.length);
      final notes = await Future.wait([for (var k = s; k < end; k++) _readNote(entries[k].path)]);
      for (final note in notes) {
        if (note == null) continue;
        final v = PromptVersion.fromMap(note.meta, bodyOverride: note.body);
        chars += v.body.length;
        out.add(v);
      }
    }
    out.sort((a, b) => a.versionNum.compareTo(b.versionNum));
    _storeVersionCache(promptId, _VersionCache(signature, out, chars));
    return out.map(_copyVersion).toList();
  }

  Future<void> writeVersion(PromptVersion v) async {
    await _writeNote(_versionPath(v.promptId, v.versionNum), v.metaMap(), v.body);
    _dropVersionCache(v.promptId);
  }

  Future<void> removeVersion(String promptId, int versionNum) async {
    await fs.delete(_versionPath(promptId, versionNum));
    _dropVersionCache(promptId);
  }

  // ----------------------------------------------------------------- trash

  /// Moves one entity to `.promptforge/trash` instead of deleting it: the file, and for a prompt also its version
  /// history. Returns false when there was nothing on disk to move.
  Future<bool> trashEntity(String id, String kind) async {
    final path = _pathById[id];
    if (path == null || !kTrashKinds.containsKey(kind)) return false;
    final raw = await fs.readString(path);
    if (raw == null) {
      _dropPath(id);
      return false;
    }
    final now = Utils.nowMs();
    final entryId = '${now}__${kind}__${Utils.fileSafe(id)}';
    final base = '$kTrashDir/$entryId';
    final parsed = Frontmatter.parse(raw);
    final meta = parsed.meta;
    final title = '${meta['title'] ?? meta['name'] ?? meta['trigger'] ?? _baseName(path)}';
    final preview = Utils.truncate(parsed.body.replaceAll(RegExp(r'\s+'), ' ').trim(), 200);
    var versionCount = 0;
    if (kind == 'prompt') {
      final versions = (await fs.listEntries('$kVersionsDir/$id')).where((e) => e.path.endsWith('.md')).toList();
      for (var s = 0; s < versions.length; s += _kReadBatch) {
        final end = math.min(s + _kReadBatch, versions.length);
        await Future.wait([
          for (var k = s; k < end; k++) _copyOut(versions[k].path, '$base/versions/${versions[k].path.split('/').last}'),
        ]);
      }
      versionCount = versions.length;
    }
    await fs.writeString('$base/item.md', raw);
    await fs.writeString(
        '$base/meta.json',
        jsonEncode({
          'kind': kind,
          'id': id,
          'name': path.split('/').last,
          'title': title,
          'deletedAt': now,
          'chars': raw.length,
          'versions': versionCount,
          'preview': preview,
          'words': Utils.countWords(parsed.body),
        }));
    // Only now that the copy is safe is the original removed.
    await _removeFile(id);
    if (kind == 'prompt') {
      await fs.deleteDir('$kVersionsDir/$id');
      _dropVersionCache(id);
    }
    return true;
  }

  Future<void> _copyOut(String from, String to) async {
    final text = await fs.readString(from);
    if (text != null) await fs.writeString(to, text);
  }

  /// [trashEntity] for many ids at once (a few at a time). Returns how many were moved.
  Future<int> trashEntities(String kind, Iterable<String> ids) async {
    final list = ids.toList();
    var n = 0;
    const batch = 8;
    for (var s = 0; s < list.length; s += batch) {
      final end = math.min(s + batch, list.length);
      final res = await Future.wait([for (var k = s; k < end; k++) trashEntity(list[k], kind)]);
      n += res.where((x) => x).length;
    }
    return n;
  }

  Future<List<TrashItem>> listTrash() async {
    final dirs = await fs.listDirs(kTrashDir);
    final out = <TrashItem>[];
    for (var s = 0; s < dirs.length; s += _kReadBatch) {
      final end = math.min(s + _kReadBatch, dirs.length);
      final raws = await Future.wait([for (var k = s; k < end; k++) fs.readString('$kTrashDir/${dirs[k]}/meta.json')]);
      for (var k = 0; k < raws.length; k++) {
        final raw = raws[k];
        if (raw == null) continue;
        try {
          final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
          final kind = '${m['kind']}';
          if (!kTrashKinds.containsKey(kind)) continue;
          out.add(TrashItem(
            entryId: dirs[s + k],
            kind: kind,
            title: '${m['title'] ?? ''}',
            originalName: '${m['name'] ?? ''}',
            deletedAt: m['deletedAt'] is num ? (m['deletedAt'] as num).toInt() : 0,
            chars: m['chars'] is num ? (m['chars'] as num).toInt() : 0,
            versionCount: m['versions'] is num ? (m['versions'] as num).toInt() : 0,
            itemId: '${m['id'] ?? ''}',
            preview: '${m['preview'] ?? ''}',
            words: m['words'] is num ? (m['words'] as num).toInt() : 0,
          ));
        } catch (_) {
          // an unreadable entry is skipped, never fatal
        }
      }
    }
    out.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    return out;
  }

  /// Puts a trashed item back in its folder (never overwriting something that exists now) and returns its title,
  /// or null when the entry is incomplete. The caller rescans the vault afterwards.
  Future<String?> restoreTrash(String entryId) async {
    final base = '$kTrashDir/$entryId';
    final metaRaw = await fs.readString('$base/meta.json');
    final raw = await fs.readString('$base/item.md');
    if (metaRaw == null || raw == null) return null;
    final Map<String, dynamic> m;
    try {
      m = Map<String, dynamic>.from(jsonDecode(metaRaw) as Map);
    } catch (_) {
      return null;
    }
    final kind = '${m['kind']}';
    final dir = kTrashKinds[kind];
    if (dir == null) return null;
    var name = '${m['name'] ?? 'Restored.md'}';
    if (!name.endsWith('.md')) name = '$name.md';
    final stem = name.substring(0, name.length - 3);
    var path = '$dir/$name';
    var n = 0;
    while (await fs.exists(path)) {
      n++;
      path = '$dir/$stem (restored${n > 1 ? ' $n' : ''}).md';
    }
    await fs.writeString(path, raw);
    if (kind == 'prompt' && m['id'] is String) {
      for (final e in await fs.listEntries('$base/versions')) {
        final text = await fs.readString(e.path);
        if (text != null) await fs.writeString('$kVersionsDir/${m['id']}/${e.path.split('/').last}', text);
      }
      _dropVersionCache('${m['id']}');
    }
    await fs.deleteDir(base);
    return '${m['title'] ?? stem}';
  }

  Future<void> deleteTrash(String entryId) => fs.deleteDir('$kTrashDir/$entryId');

  /// The full saved text of a trashed item (front matter + body), for the preview. Null when the entry is gone.
  Future<ParsedNote?> readTrashNote(String entryId) => _readNote('$kTrashDir/$entryId/item.md');

  /// [restoreTrash] for many entries. Entries that cannot be restored are skipped, never fatal. Returns the titles
  /// of the items that came back, in the order given. The caller rescans the vault once afterwards.
  Future<List<String>> restoreTrashMany(Iterable<String> entryIds) async {
    final titles = <String>[];
    for (final id in entryIds) {
      try {
        final t = await restoreTrash(id);
        if (t != null) titles.add(t);
      } catch (_) {
        // one broken entry must not stop the rest
      }
    }
    return titles;
  }

  /// [deleteTrash] for many entries. Returns how many were attempted.
  Future<int> deleteTrashMany(Iterable<String> entryIds) async {
    var n = 0;
    for (final id in entryIds) {
      try {
        await deleteTrash(id);
        n++;
      } catch (_) {
        // keep going
      }
    }
    return n;
  }

  Future<int> emptyTrash() async {
    final dirs = await fs.listDirs(kTrashDir);
    for (final d in dirs) {
      await fs.deleteDir('$kTrashDir/$d');
    }
    return dirs.length;
  }

  /// Permanently removes trash older than [olderThanDays] days. Returns how many entries went.
  Future<int> purgeTrash({int olderThanDays = 30}) async {
    final cutoff = Utils.nowMs() - olderThanDays * 86400000;
    var n = 0;
    for (final t in await listTrash()) {
      if (t.deletedAt > 0 && t.deletedAt < cutoff) {
        await deleteTrash(t.entryId);
        n++;
      }
    }
    return n;
  }

  // ----------------------------------------------------------------- utils

  /// Runs [op] after every earlier operation with the same [key] finished. Failures reach the caller of that
  /// operation only; they never block the queue.
  Future<T> _serial<T>(String key, Future<T> Function() op) {
    final prev = _tails[key] ?? Future<void>.value();
    final done = Completer<T>();
    final next = prev.then((_) async {
      try {
        done.complete(await op());
      } catch (e, st) {
        done.completeError(e, st);
      }
    });
    _tails[key] = next;
    next.whenComplete(() {
      if (identical(_tails[key], next)) _tails.remove(key);
    });
    return done.future;
  }

  Future<ParsedNote?> _readNote(String path) async {
    try {
      final raw = await fs.readString(path);
      if (raw == null) return null;
      return Frontmatter.parse(raw);
    } catch (_) {
      return null;
    }
  }

  /// Writes one note. Writes to the same file are queued, and the change cache forgets the file so the next load
  /// reads the new content.
  Future<void> _writeNote(String path, Map<String, dynamic> meta, String body) => _serial<void>(path, () async {
        await fs.writeString(path, Frontmatter.serialize(meta, body));
        _noteCache.remove(path);
      });

  Future<List<Map<String, dynamic>>> _readJsonList(String path) async {
    final raw = await fs.readString(path);
    if (raw == null) return <Map<String, dynamic>>[];
    try {
      final v = jsonDecode(raw);
      if (v is List) return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {}
    return <Map<String, dynamic>>[];
  }

  Future<void> _writeJson(String path, Object value) => _serial<void>(path, () => fs.writeString(path, const JsonEncoder.withIndent('  ').convert(value)));

  String _baseName(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  /// Picks a free file path in [dir] for entity [ownerId]. If the entity already owns
  /// "<base><ext>" that path is reused; otherwise " (2)", " (3)"... is appended.
  Future<String> _allocate(String dir, String base, String ownerId, String ext) async {
    var n = 1;
    while (true) {
      final name = n == 1 ? base : '$base ($n)';
      final path = '$dir/$name$ext';
      final owner = _idByPath[path];
      if (owner == ownerId) return path;
      if (owner == null && !await fs.exists(path)) return path;
      n++;
      if (n > 500) return '$dir/$base ${Utils.uid()}$ext';
    }
  }

  Future<void> _moveIfRenamed(String id, String newPath) async {
    final old = _pathById[id];
    if (old != null && old != newPath) {
      await fs.delete(old);
      _noteCache.remove(old);
    }
  }

  Future<void> _removeFile(String id) async {
    final path = _dropPath(id);
    if (path != null) {
      await fs.delete(path);
      _noteCache.remove(path);
    }
  }
}
