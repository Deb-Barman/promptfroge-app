import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/engines/bulk_import.dart';
import '../../domain/engines/exporter.dart';
import '../../domain/engines/importer.dart';
import '../../domain/models.dart';
import '../../state/device_settings.dart';
import '../../state/vault_notifier.dart';
import '../export_helpers.dart';
import '../theme/app_theme.dart';
import '../widgets/pf_chrome.dart';
import '../widgets/common.dart';

/// Import, export and backup. Everything stays in the vault folder (`Exports/`) or goes through the
/// system share sheet; nothing is uploaded anywhere by this app.
class DataScreen extends ConsumerStatefulWidget {
  const DataScreen({super.key});

  @override
  ConsumerState<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends ConsumerState<DataScreen> {
  final Set<String> _kinds = {'prompts'};
  String _format = 'md';
  final _cover = TextEditingController();
  bool _busy = false;

  static const _kindLabels = {
    'prompts': 'Prompts',
    'templates': 'Templates',
    'patterns': 'My patterns',
    'chains': 'Chains',
    'shortcuts': 'Shortcuts',
    'history': 'Version history',
  };

  @override
  void dispose() {
    _cover.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on ImportException catch (e) {
      if (mounted) toast(context, e.message);
    } on BulkImportException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveAndShare(String name, String content) async {
    final root = ref.read(vaultProvider).rootPath;
    if (root == null) throw StateError('No vault folder is open');
    final file = await saveExportFile(root, name, content);
    if (mounted) toast(context, 'Saved to Exports/$name');
    await shareFilePath(file.path);
  }

  /// Builds the export text for the current selection (null when there is nothing to export).
  Future<({String text, int count})?> _build() async {
    final vn = ref.read(vaultProvider.notifier);
    final d = ref.read(vaultProvider).data;
    final versions = _kinds.contains('history') ? await vn.allVersions() : const <String, List<PromptVersion>>{};
    final items = Exporter.collect(d, _kinds, versions: versions);
    if (items.isEmpty) {
      if (mounted) toast(context, 'Nothing to export for that selection.');
      return null;
    }
    final cover = _cover.text.trim();
    final String out;
    switch (_format) {
      case 'txt':
        out = Exporter.toTxt(items, coverNote: cover);
      case 'csv':
        out = Exporter.toCsv(items);
      case 'html':
        out = Exporter.toHtml(items, coverNote: cover);
      case 'json':
        out = Exporter.toJson(items);
      default:
        out = Exporter.toMarkdown(items, coverNote: cover);
    }
    return (text: out, count: items.length);
  }

  Future<void> _export() => _run(() async {
        final r = await _build();
        if (r == null) return;
        await _saveAndShare('export-${r.count}items-${exportStamp()}.$_format', r.text);
      });

  Future<void> _copyExport() => _run(() async {
        final r = await _build();
        if (r == null || !mounted) return;
        await Clipboard.setData(ClipboardData(text: r.text));
        if (mounted) toast(context, 'Copied ${r.count} item${r.count == 1 ? '' : 's'} as ${_format.toUpperCase()}');
      });

  Future<void> _backup() => _run(() async {
        final json = await ref.read(vaultProvider.notifier).exportFullBackup();
        await _saveAndShare('prompt-forge-backup-${exportStamp()}.json', json);
        final dev = ref.read(deviceSettingsProvider.notifier);
        dev.update(ref.read(deviceSettingsProvider).copyWith(lastBackupAt: DateTime.now().millisecondsSinceEpoch));
      });

  Future<String?> _pickText(List<String> exts) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: exts, withData: true);
    if (res == null || res.files.isEmpty) return null;
    final f = res.files.first;
    if (f.bytes != null) return utf8.decode(f.bytes!, allowMalformed: true);
    if (f.path != null) return File(f.path!).readAsString();
    return null;
  }

  Future<String?> _pasteDialog(String title, String hint) async {
    return textPrompt(context, title: title, label: hint, confirmLabel: 'Import', maxLines: 8);
  }

  Future<void> _restore({required bool fromPaste}) => _run(() async {
        final raw = fromPaste ? await _pasteDialog('Paste backup JSON', 'Paste the full backup file contents') : await _pickText(['json']);
        if (raw == null || raw.trim().isEmpty) return;
        await _restoreRaw(raw);
      });

  Future<void> _restoreRaw(String raw) async {
        final c = BackupParser.parse(raw);
        if (c == null || c.counts.values.fold<int>(0, (a, b) => a + b) == 0) throw ImportException('That backup contains nothing to restore.');
        if (!mounted) return;
        final summary = c.counts.entries.where((e) => e.value > 0).map((e) => '${e.value} ${e.key}').join(', ');
        final choice = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Restore backup'),
            content: Text('This backup contains $summary.\n\nMerge adds items and overwrites ones with the same id. Replace first removes your existing prompts, templates, patterns, shortcuts and chains from the folder.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(ctx, 'replace'), child: Text('Replace', style: TextStyle(color: ctx.pf.red))),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'merge'), child: const Text('Merge')),
            ],
          ),
        );
        if (choice == null) return;
        await ref.read(vaultProvider.notifier).restoreBackup(c, replace: choice == 'replace');
        if (mounted) toast(context, 'Backup restored into your folder');
  }

  /// Shows what is about to be imported. Returns true = skip items that already exist, false = import everything,
  /// null = cancelled.
  Future<bool?> _preview(String noun, List<String> titles, int dups, {String? note}) {
    final shown = titles.take(6).toList();
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import ${titles.length} $noun${titles.length == 1 ? '' : 's'}?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final t in shown) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• ${t.trim().isEmpty ? '(untitled)' : t}', maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (titles.length > shown.length) Text('…and ${titles.length - shown.length} more', style: TextStyle(color: ctx.pf.textTertiary)),
            if (dups > 0) Padding(padding: const EdgeInsets.only(top: 10), child: Text('$dups of them already exist (same title).', style: TextStyle(color: ctx.pf.amber))),
            if (note != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note, style: TextStyle(color: ctx.pf.textSecondary, fontSize: 12.5))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          if (dups > 0) TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Import all')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(dups > 0 ? 'Skip duplicates' : 'Import')),
        ],
      ),
    );
  }

  /// Parses [raw] as [kind] (prompt | template | pattern | shortcut | chain), previews it and saves it.
  Future<void> _importKind(String kind, String raw) async {
    final vn = ref.read(vaultProvider.notifier);
    final d = ref.read(vaultProvider).data;
    String key(Object? v) => (v ?? '').toString().trim().toLowerCase();
    String msg;
    switch (kind) {
      case 'shortcut':
        final r = BulkImporter.parseShortcuts(raw, d.snippets.values);
        if (r.shortcuts.isEmpty) throw BulkImportException('Those shortcuts already exist (${r.skippedDuplicates} skipped).');
        final skipped = r.skippedDuplicates + r.skippedInvalid;
        final ok = await _preview('shortcut', [for (final s in r.shortcuts) s.trigger], 0, note: skipped > 0 ? '$skipped skipped (already exist or incomplete).' : null);
        if (ok == null) return;
        for (final sc in r.shortcuts) {
          await vn.saveSnippet(sc);
        }
        msg = 'Imported ${r.shortcuts.length} shortcut${r.shortcuts.length == 1 ? '' : 's'}';
      case 'chain':
        final r = BulkImporter.parseChains(raw, d.prompts);
        final ok = await _preview('chain', [for (final c in r.chains) '${c.name} (${c.steps.length} steps)'], 0, note: r.newPrompts.isEmpty ? null : '${r.newPrompts.length} missing prompt${r.newPrompts.length == 1 ? '' : 's'} will be created so every step works.');
        if (ok == null) return;
        for (final pr in r.newPrompts) {
          await vn.savePrompt(pr);
        }
        for (final c in r.chains) {
          await vn.saveChain(c);
        }
        msg = 'Imported ${r.chains.length} chain${r.chains.length == 1 ? '' : 's'}';
      case 'prompt':
      case 'template':
      case 'pattern':
        final recs = JsonImporter.parse(raw, kind);
        final field = kind == 'prompt' ? 'title' : 'name';
        final have = switch (kind) {
          'prompt' => {for (final x in d.prompts.values) key(x.title)},
          'template' => {for (final x in d.templates.values) key(x.name)},
          _ => {for (final x in d.customPatterns.values) key(x.name)},
        };
        bool isDup(Map<String, dynamic> m) => key(m[field]).isNotEmpty && have.contains(key(m[field]));
        final dups = recs.where(isDup).length;
        final skip = await _preview(kind, [for (final m in recs) (m[field] ?? '').toString()], dups);
        if (skip == null) return;
        final use = skip ? recs.where((m) => !isDup(m)).toList() : recs;
        if (use.isEmpty) {
          if (mounted) toast(context, 'Nothing new to import.');
          return;
        }
        final n = switch (kind) {
          'prompt' => await vn.importRecords(prompts: use.map(JsonImporter.toPrompt).toList()),
          'template' => await vn.importRecords(templates: use.map(JsonImporter.toTemplate).toList()),
          _ => await vn.importRecords(patterns: use.map(JsonImporter.toPattern).toList()),
        };
        msg = 'Imported $n $kind${n == 1 ? '' : 's'}';
      default:
        throw BulkImportException('Unknown import kind: $kind');
    }
    if (mounted) toast(context, msg);
  }

  Future<void> _importRecords(String kind, {required bool fromPaste}) => _run(() async {
        final raw = fromPaste ? await _pasteDialog('Paste $kind JSON', 'A JSON object or array') : await _pickText(['json']);
        if (raw == null || raw.trim().isEmpty) return;
        await _importKind(kind, raw);
      });

  /// Reads the clipboard, works out what the JSON contains (prompts, templates, patterns, shortcuts, chains or a full
  /// backup) and imports it with a preview.
  Future<void> _smartImport() => _run(() async {
        final raw = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
        if (raw.trim().isEmpty) {
          if (mounted) toast(context, 'Copy some JSON first, then tap Smart import.');
          return;
        }
        final kind = BulkImporter.sniffKind(raw);
        if (kind == null) throw BulkImportException('The clipboard does not contain JSON this app recognises.');
        if (kind == 'backup') {
          await _restoreRaw(raw);
          return;
        }
        await _importKind(kind, raw);
      });

  Future<void> _importMarkdownFiles() => _run(() async {
        final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['md', 'markdown', 'txt'], allowMultiple: true, withData: true);
        if (res == null || res.files.isEmpty) return;
        final vn = ref.read(vaultProvider.notifier);
        final prompts = <Prompt>[];
        for (final f in res.files) {
          final text = f.bytes != null ? utf8.decode(f.bytes!, allowMalformed: true) : (f.path != null ? await File(f.path!).readAsString() : '');
          if (text.trim().isEmpty) continue;
          final base = f.name.replaceFirst(RegExp(r'\.[A-Za-z0-9]+$'), '');
          prompts.add(Prompt(title: base, body: text.trim(), format: f.name.endsWith('.md') || f.name.endsWith('.markdown') ? 'markdown' : 'text'));
        }
        final n = await vn.importRecords(prompts: prompts);
        if (mounted) toast(context, 'Imported $n file${n == 1 ? '' : 's'} as prompts');
      });

  Widget _pill(PfPalette p, String label, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(color: on ? p.amber.withValues(alpha: 0.16) : p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: on ? p.amber : p.border, width: on ? 1.4 : 1)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (on) ...[Icon(Icons.check, size: 15, color: p.amber), const SizedBox(width: 5)],
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? p.text : p.textSecondary)),
          ]),
        ),
      );

  String _size(int bytes) => bytes < 1024 ? '$bytes B' : (bytes < 1048576 ? '${(bytes / 1024).toStringAsFixed(1)} KB' : '${(bytes / 1048576).toStringAsFixed(1)} MB');

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final d = ref.watch(vaultProvider).data;
    final ds = ref.watch(deviceSettingsProvider);
    final counts = {
      'prompts': d.prompts.length,
      'templates': d.templates.length,
      'patterns': d.customPatterns.length,
      'chains': d.chains.length,
      'shortcuts': d.snippets.length,
      'history': null,
    };

    // Backup health
    final last = ds.lastBackupAt;
    final days = last == 0 ? null : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(last)).inDays;
    final healthColor = days == null ? p.red : (days <= 7 ? p.green : (days <= 30 ? p.amber : p.red));
    final healthText = days == null ? 'No backup yet' : (days == 0 ? 'Backed up today' : 'Last backup ${days == 1 ? 'yesterday' : '$days days ago'}');
    final total = d.prompts.length + d.templates.length + d.customPatterns.length + d.chains.length + d.snippets.length;

    // Export preview (history is counted when exporting)
    final previewKinds = _kinds.where((k) => k != 'history').toSet();
    final previewItems = previewKinds.isEmpty ? const <ExportItem>[] : Exporter.collect(d, previewKinds);
    final previewBytes = previewItems.fold<int>(0, (a, b) => a + b.body.length + b.title.length);

    return Scaffold(
      appBar: PfAppBar(title: const Text('Import & export'), subtitle: 'Back up your vault or bring prompts in from JSON.'),
      body: Stack(children: [
        ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
          // ---- backup health
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: healthColor.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16), border: Border.all(color: healthColor.withValues(alpha: 0.5))),
            child: Row(children: [
              Icon(days == null || days > 30 ? Icons.warning_amber_rounded : Icons.verified_outlined, color: healthColor, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(healthText, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  const SizedBox(height: 2),
                  Text('$total items in your vault${days == null || days > 7 ? ' · a fresh backup is a good idea' : ''}', style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                ]),
              ),
              FilledButton(onPressed: _busy ? null : _backup, child: const Text('Back up')),
            ]),
          ),
          const SizedBox(height: 12),
          Text('Your prompts already live as Markdown files in your vault folder. These tools make copies for sharing or moving between devices.', style: TextStyle(color: p.textSecondary, fontSize: 13)),
          _DataGroup(title: 'Export selection', children: [
            Row(children: [
              TextButton(onPressed: () => setState(() => _kinds..clear()..addAll(Exporter.allKinds)), child: const Text('Select all')),
              TextButton(onPressed: () => setState(_kinds.clear), child: const Text('None')),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in Exporter.allKinds) _pill(p, '${_kindLabels[k]}${counts[k] == null ? '' : ' ${counts[k]}'}', _kinds.contains(k), () => setState(() => _kinds.contains(k) ? _kinds.remove(k) : _kinds.add(k))),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in const ['md', 'txt', 'csv', 'html', 'json']) _pill(p, f.toUpperCase(), _format == f, () => setState(() => _format = f)),
            ]),
            const SizedBox(height: 6),
            Text(_format == 'json' ? 'JSON can be pasted or uploaded back into Prompt Forge on another device.' : (_format == 'csv' ? 'CSV opens in Excel or Google Sheets.' : (_format == 'html' ? 'A single web page you can print or send.' : 'Readable everywhere.')), style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
            const SizedBox(height: 12),
            if (_format != 'csv' && _format != 'json') TextField(controller: _cover, minLines: 1, maxLines: 3, decoration: const InputDecoration(labelText: 'Cover note (optional)')),
            if (_format != 'csv' && _format != 'json') const SizedBox(height: 12),
            Text(_kinds.isEmpty ? 'Pick what to export.' : '${previewItems.length} item${previewItems.length == 1 ? '' : 's'}${previewKinds.length < _kinds.length ? ' + version history' : ''} · about ${_size(previewBytes)}', style: TextStyle(color: p.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 8, children: [
              FilledButton.icon(icon: const Icon(Icons.ios_share, size: 18), label: const Text('Export & share'), onPressed: _kinds.isEmpty || _busy ? null : _export),
              OutlinedButton.icon(icon: const Icon(Icons.copy, size: 18), label: const Text('Copy'), onPressed: _kinds.isEmpty || _busy ? null : _copyExport),
            ]),
          ]),
          _DataGroup(title: 'Full backup (JSON)', children: [
            Text('Everything — prompts, templates, patterns, chains, shortcuts, groups, saved searches, structures and version history — in one file. Compatible with backups from the original Prompt Forge web app.', style: TextStyle(color: p.textSecondary, fontSize: 13)),
            const SizedBox(height: 8),
            OutlinedButton.icon(icon: const Icon(Icons.backup_outlined, size: 18), label: const Text('Create backup'), onPressed: _busy ? null : _backup),
          ]),
          _DataGroup(title: 'Restore a backup', children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(icon: const Icon(Icons.upload_file, size: 18), label: const Text('Choose file…'), onPressed: _busy ? null : () => _restore(fromPaste: false)),
              OutlinedButton.icon(icon: const Icon(Icons.content_paste, size: 18), label: const Text('Paste JSON…'), onPressed: _busy ? null : () => _restore(fromPaste: true)),
            ]),
          ]),
          _DataGroup(title: 'Import records', children: [
            Text('Add prompts, templates, patterns, shortcuts or chains from JSON. You see a preview first, and items that already exist can be skipped.', style: TextStyle(color: p.textSecondary, fontSize: 13)),
            const SizedBox(height: 12),
            FilledButton.icon(icon: const Icon(Icons.auto_fix_high, size: 18), label: const Text('Smart import from clipboard'), onPressed: _busy ? null : _smartImport),
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('Copy any JSON, tap here, and the app works out whether it holds prompts, patterns, chains, shortcuts or a full backup.', style: TextStyle(color: p.textTertiary, fontSize: 11.5))),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in const ['prompt', 'template', 'pattern', 'shortcut', 'chain'])
                PopupMenuButton<bool>(
                  enabled: !_busy,
                  onSelected: (paste) => _importRecords(k, fromPaste: paste),
                  itemBuilder: (_) => const [PopupMenuItem(value: false, child: Text('From file…')), PopupMenuItem(value: true, child: Text('Paste JSON…'))],
                  child: Chip(avatar: const Icon(Icons.add, size: 16), label: Text('${k[0].toUpperCase()}${k.substring(1)}s')),
                ),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(icon: const Icon(Icons.description_outlined, size: 18), label: const Text('Import Markdown / text files as prompts'), onPressed: _busy ? null : _importMarkdownFiles),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Tip: you can also copy .md files straight into the vault folder with any file manager, then pull down to refresh the Library.', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
            ),
          ]),
        ]),
        if (_busy) const Positioned.fill(child: ColoredBox(color: Color(0x66000000), child: Center(child: CircularProgressIndicator()))),
      ]),
    );
  }
}

/// A card section (small uppercase label + content), like the web app's settings sections.
class _DataGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _DataGroup({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: PfCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [PfCardLabel(title), ...children]),
        ),
      );
}
