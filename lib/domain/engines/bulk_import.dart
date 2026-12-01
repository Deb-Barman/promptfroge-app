import 'dart:convert';

import '../models.dart';

class BulkImportException implements Exception {
  final String message;
  BulkImportException(this.message);
  @override
  String toString() => message;
}

/// Parsed shortcuts ready to save, plus how many entries were left out.
class ShortcutImport {
  final List<Snippet> shortcuts;
  final int skippedDuplicates;
  final int skippedInvalid;
  const ShortcutImport(this.shortcuts, this.skippedDuplicates, this.skippedInvalid);
}

/// Parsed chains ready to save. [newPrompts] are prompts the chains need that do not exist yet
/// (a step named in the JSON that matches nothing in the vault becomes a new prompt, so no chain is left broken).
class ChainImport {
  final List<Chain> chains;
  final List<Prompt> newPrompts;
  final int skippedInvalid;
  const ChainImport(this.chains, this.newPrompts, this.skippedInvalid);
}

/// Tolerant JSON import for shortcuts and chains (the same "paste or upload" flow prompts and patterns have).
class BulkImporter {
  BulkImporter._();

  /// "Role", "//Role" and "/ro le" all become "/Role" / "/role": no spaces, exactly one leading slash.
  static String normalizeTrigger(String raw) {
    var t = raw.trim().replaceAll(RegExp(r'\s+'), '');
    t = t.replaceAll(RegExp(r'^/+'), '');
    return t.isEmpty ? '' : '/$t';
  }

  static dynamic _decode(String text) {
    try {
      return jsonDecode(text);
    } catch (_) {
      throw BulkImportException("That doesn't look like valid JSON — check for a missing comma, bracket, or quote.");
    }
  }

  static Map<String, dynamic> _lower(Map rec) {
    final out = <String, dynamic>{};
    rec.forEach((k, v) => out[k.toString().trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '')] = v);
    return out;
  }

  static String _str(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString();
    }
    return '';
  }

  /// Guesses what a pasted JSON document contains: backup | chain | shortcut | pattern | prompt (null = unknown).
  static String? sniffKind(String raw) {
    dynamic data;
    try {
      data = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (data is Map && data.isNotEmpty && data.keys.every((k) => k.toString().trim().startsWith('/')) && data.values.every((v) => v is String)) return 'shortcut';
    final first = data is List ? (data.isEmpty ? null : data.first) : data;
    if (first is! Map) return null;
    final keys = first.keys.map((k) => k.toString().trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '')).toSet();
    if (keys.contains('prompts') || keys.contains('templates') && keys.contains('chains')) return 'backup';
    if (keys.contains('steps')) return 'chain';
    if (keys.contains('trigger') || keys.contains('shortcut') || keys.contains('command')) return 'shortcut';
    if (keys.contains('purpose') || keys.contains('when') || keys.contains('whentouse') || keys.contains('example')) return 'pattern';
    if (keys.any(const {'prompt', 'body', 'text', 'content', 'title', 'name'}.contains)) return 'prompt';
    return null;
  }

  static const _shortcutKeys = {'trigger', 'name', 'shortcut', 'command', 'body', 'text', 'prompt', 'content', 'expansion'};

  /// Accepts `[ {"Trigger": "/Role", "Text": "…"} ]`, one such object, or a plain `{ "/Role": "…", "/Task": "…" }` map.
  static ShortcutImport parseShortcuts(String raw, Iterable<Snippet> existing) {
    final data = _decode(raw);
    final records = <Map<String, dynamic>>[];
    if (data is Map && data.isNotEmpty && data.keys.every((k) => !_shortcutKeys.contains(k.toString().trim().toLowerCase())) && data.values.every((v) => v is String)) {
      data.forEach((k, v) => records.add({'trigger': k.toString(), 'body': v}));
    } else {
      final list = data is List ? data : [data];
      if (list.isEmpty) throw BulkImportException('No records found in that JSON.');
      for (var i = 0; i < list.length; i++) {
        final r = list[i];
        if (r is! Map) throw BulkImportException("Record ${i + 1} isn't a JSON object — each entry in the array must be { ... }.");
        records.add(_lower(r));
      }
    }
    final taken = {for (final s in existing) s.trigger.toLowerCase()};
    final out = <Snippet>[];
    var dup = 0, bad = 0;
    for (final m in records) {
      final trigger = normalizeTrigger(_str(m, ['trigger', 'shortcut', 'command', 'name']));
      final body = _str(m, ['body', 'text', 'prompt', 'content', 'expansion']);
      if (trigger.isEmpty || body.trim().isEmpty) {
        bad++;
        continue;
      }
      if (!taken.add(trigger.toLowerCase())) {
        dup++;
        continue;
      }
      out.add(Snippet(trigger: trigger, body: body));
    }
    if (out.isEmpty && dup == 0) throw BulkImportException('Each shortcut needs a "trigger" (like /Role) and a "text".');
    return ShortcutImport(out, dup, bad);
  }

  /// Chains: `[ {"Name": "Blog", "Description": "…", "Steps": ["Outline", {"Prompt": "Draft", "Note": "…"}]} ]`.
  /// A step is a prompt title (or id); an object may also carry a "Text" to create that prompt on the fly.
  static ChainImport parseChains(String raw, Map<String, Prompt> prompts) {
    final data = _decode(raw);
    final list = data is List ? data : [data];
    if (list.isEmpty) throw BulkImportException('No records found in that JSON.');

    final byTitle = <String, Prompt>{};
    for (final p in prompts.values) {
      final key = p.title.trim().toLowerCase();
      if (key.isEmpty) continue;
      final cur = byTitle[key];
      if (cur == null || (cur.archived && !p.archived)) byTitle[key] = p;
    }
    final created = <String, Prompt>{}; // by lower-case title, shared across chains in one import

    final chains = <Chain>[];
    var bad = 0;
    for (var i = 0; i < list.length; i++) {
      final r = list[i];
      if (r is! Map) throw BulkImportException("Record ${i + 1} isn't a JSON object — each entry in the array must be { ... }.");
      final m = _lower(r);
      final name = _str(m, ['name', 'title']).trim();
      final rawSteps = m['steps'] ?? m['prompts'];
      if (name.isEmpty || rawSteps is! List || rawSteps.isEmpty) {
        bad++;
        continue;
      }
      final steps = <ChainStep>[];
      for (final s in rawSteps) {
        String title = '', body = '', note = '', id = '';
        if (s is String) {
          title = s.trim();
        } else if (s is Map) {
          final sm = _lower(s);
          id = _str(sm, ['promptid', 'id']).trim();
          title = _str(sm, ['prompt', 'title', 'name']).trim();
          body = _str(sm, ['body', 'text', 'content']);
          note = _str(sm, ['note', 'notes', 'description']).trim();
        }
        if (id.isNotEmpty && prompts.containsKey(id)) {
          steps.add(ChainStep(promptId: id, note: note));
          continue;
        }
        if (title.isEmpty && body.trim().isEmpty) continue;
        final key = title.toLowerCase();
        var hit = key.isEmpty ? null : (byTitle[key] ?? created[key]);
        if (hit == null) {
          hit = Prompt(title: title, body: body, category: 'custom');
          created[key.isEmpty ? '__${created.length}' : key] = hit;
        }
        steps.add(ChainStep(promptId: hit.id, note: note));
      }
      if (steps.isEmpty) {
        bad++;
        continue;
      }
      chains.add(Chain(name: name, description: _str(m, ['description', 'desc']).trim(), steps: steps));
    }
    if (chains.isEmpty) throw BulkImportException('Each chain needs a "name" and a list of "steps" (prompt titles).');
    // Only keep prompts that a saved chain actually uses.
    final used = {for (final c in chains) for (final s in c.steps) s.promptId};
    return ChainImport(chains, created.values.where((p) => used.contains(p.id)).toList(), bad);
  }
}
