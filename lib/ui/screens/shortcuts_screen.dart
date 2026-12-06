import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/shell.dart';
import '../../core/lru_cache.dart';
import '../../core/util.dart';
import '../../domain/engines/bulk_import.dart';
import '../../domain/engines/token_estimator.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/json_add_sheet.dart';
import '../widgets/pf_dialog.dart';
import '../widgets/pf_chrome.dart';

/// "/Role", "/Context" … : text you keep retyping, saved once and expanded from the editor with the `/` command.
/// (The files still live in the vault's `Snippets/` folder, so existing vaults and backups keep working.)

/// Turns whatever the user typed into a clean trigger: no spaces, exactly one leading slash.
String normalizeShortcutTrigger(String raw) => BulkImporter.normalizeTrigger(raw);

const String _kShortcutExample = '''[
  { "Trigger": "/Role", "Text": "You are a senior {{role}} with deep expertise in {{domain}}." },
  { "Trigger": "/Format", "Text": "Answer as: 1. Summary 2. Details 3. Next steps" }
]

// or simply:
{ "/Role": "You are a senior {{role}}.", "/Task": "Your task: {{task}}" }''';

class _Starter {
  final String trigger;
  final String body;
  const _Starter(this.trigger, this.body);
}

const List<_Starter> _kStarters = [
  _Starter('/Role', 'You are a senior {{role}} with deep expertise in {{domain}}.'),
  _Starter('/Context', 'Context:\n{{background}}\n'),
  _Starter('/Task', 'Your task: {{task}}'),
  _Starter('/Format', 'Respond in this format:\n1. Short summary (2 sentences)\n2. Details\n3. Next steps'),
  _Starter('/Constraints', 'Constraints:\n- Keep it under {{limit}} words\n- Use plain language\n- Do not invent facts; say so when you are unsure'),
  _Starter('/Steps', 'Think step by step. Show your reasoning briefly, then give the final answer.'),
  _Starter('/Examples', 'Examples:\nInput: {{input}}\nOutput: {{output}}'),
  _Starter('/Tone', 'Tone: {{tone}}. Clear, direct, no filler.'),
];

enum _Sort { az, used, recent }

typedef _ShortcutFacts = ({int lines, int tokens, bool vars, String preview});
final LruCache<_ShortcutFacts> _factsCache = LruCache<_ShortcutFacts>(4000);
final RegExp _varRe = RegExp(r'\{\{[^}]+\}\}');

class ShortcutsScreen extends ConsumerStatefulWidget {
  const ShortcutsScreen({super.key});

  @override
  ConsumerState<ShortcutsScreen> createState() => _ShortcutsScreenState();
}

class _ShortcutsScreenState extends ConsumerState<ShortcutsScreen> {
  final _search = TextEditingController();
  String _q = '';
  _Sort _sort = _Sort.az;
  final Set<String> _sel = {};
  bool _selectMode = false;

  bool get _selecting => _selectMode || _sel.isNotEmpty;

  void _exitSelect() {
    _sel.clear();
    _selectMode = false;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String id) => setState(() => _sel.contains(id) ? _sel.remove(id) : _sel.add(id));

  Future<void> _edit(Snippet? s, {String? seedBody}) async {
    if (s != null) {
      await showPfBoxDialog<void>(context, title: 'Edit shortcut', child: _ShortcutForm(shortcut: s, seedBody: seedBody));
      return;
    }
    await showJsonAddSheet(
      context,
      title: 'New shortcut',
      manual: _ShortcutForm(seedBody: seedBody),
      exampleJson: _kShortcutExample,
      onImport: (raw) async {
        final vn = ref.read(vaultProvider.notifier);
        final r = BulkImporter.parseShortcuts(raw, ref.read(vaultProvider).data.snippets.values);
        for (final sc in r.shortcuts) {
          await vn.saveSnippet(sc);
        }
        final n = r.shortcuts.length;
        final skipped = r.skippedDuplicates + r.skippedInvalid;
        return 'Imported $n shortcut${n == 1 ? '' : 's'}${skipped > 0 ? ' · skipped $skipped (already exist or incomplete)' : ''}';
      },
    );
  }

  Future<void> _bulkDelete() async {
    final ids = _sel.toList();
    final ok = await confirmDialog(context, title: 'Delete ${ids.length} shortcut${ids.length == 1 ? '' : 's'}?', message: 'They are removed from your folder.', confirmLabel: 'Delete', destructive: true);
    if (!ok) return;
    final vn = ref.read(vaultProvider.notifier);
    for (final id in ids) {
      await vn.deleteSnippet(id);
    }
    if (mounted) setState(_exitSelect);
  }

  /// Copies every shortcut as JSON, in the same shape "Paste JSON" accepts, so they can be moved to another vault.
  Future<void> _exportJson() async {
    final all = ref.read(vaultProvider).data.snippets.values.toList()..sort((a, b) => a.trigger.toLowerCase().compareTo(b.trigger.toLowerCase()));
    final json = const JsonEncoder.withIndent('  ').convert([for (final s in all) {'Trigger': s.trigger, 'Text': s.body}]);
    await copyToClipboard(context, json, message: 'Copied ${all.length} shortcut${all.length == 1 ? '' : 's'} as JSON');
  }

  Future<void> _addStarters() async {
    final vn = ref.read(vaultProvider.notifier);
    final have = ref.read(vaultProvider).data.snippets.values.map((s) => s.trigger.toLowerCase()).toSet();
    var added = 0;
    for (final st in _kStarters) {
      if (have.contains(st.trigger.toLowerCase())) continue;
      await vn.saveSnippet(Snippet(trigger: st.trigger, body: st.body));
      added++;
    }
    if (mounted) toast(context, added == 0 ? 'You already have all the starter shortcuts' : 'Added $added starter shortcut${added == 1 ? '' : 's'}');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final d = ref.watch(vaultProvider).data;
    final q = _q.trim().toLowerCase();
    final list = d.snippets.values.where((s) => q.isEmpty || '${s.trigger} ${s.body}'.toLowerCase().contains(q)).toList();
    switch (_sort) {
      case _Sort.az:
        list.sort((a, b) => a.trigger.toLowerCase().compareTo(b.trigger.toLowerCase()));
      case _Sort.used:
        list.sort((a, b) => b.useCount != a.useCount ? b.useCount.compareTo(a.useCount) : a.trigger.toLowerCase().compareTo(b.trigger.toLowerCase()));
      case _Sort.recent:
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    final total = d.snippets.length;
    final mono = TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback);

    final Widget header = _selecting
        ? Padding(
            padding: const EdgeInsets.fromLTRB(0, 18, 0, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_sel.isEmpty ? 'Select shortcuts' : '${_sel.length} selected', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: p.text)),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                PfBtn(label: 'Delete', icon: Icons.delete_outline, primary: true, onPressed: _sel.isEmpty ? null : _bulkDelete),
                PfBtn(label: 'Select all', onPressed: () => setState(() => _sel.addAll(list.map((s) => s.id)))),
                PfBtn(label: 'Done', onPressed: () => setState(_exitSelect)),
              ]),
            ]),
          )
        : PfPageHeader(
            title: 'Shortcuts',
            subtitle: 'Save text you keep retyping, then type / in the editor to drop it in. $total ${total == 1 ? 'shortcut' : 'shortcuts'}',
            actions: [
              PfBtn(label: 'New shortcut', icon: Icons.add, primary: true, onPressed: () => _edit(null)),
              if (total > 1) PfBtn(label: 'Select', onPressed: () => setState(() => _selectMode = true)),
              PfIconBtn(icon: Icons.auto_awesome_outlined, tooltip: 'Add starter shortcuts', onPressed: _addStarters),
              if (total > 0) PfIconBtn(icon: Icons.ios_share, tooltip: 'Copy all as JSON', onPressed: _exportJson),
            ],
          );

    Widget sortChip(_Sort s, String label) {
      final on = _sort == s;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: () => setState(() => _sort = s),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? p.amber.withValues(alpha: 0.16) : p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? p.amber.withValues(alpha: 0.8) : p.border)),
            child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? p.amber : p.textSecondary)),
          ),
        ),
      );
    }

    Widget card(Snippet s) {
      final selected = _sel.contains(s.id);
      final facts = _factsCache.getOrPut('${s.id}|${s.updatedAt}', () => (lines: '\n'.allMatches(s.body).length + 1, tokens: TokenEstimator.estimateTokens(s.body, 'generic', const []), vars: _varRe.hasMatch(s.body), preview: s.body.trim().length > 400 ? s.body.trim().substring(0, 400) : s.body.trim()));
      final lines = facts.lines;
      final tokens = facts.tokens;
      final hasVars = facts.vars;
      return PfCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        onTap: _selecting ? () => _toggle(s.id) : () => _edit(s),
        onLongPress: () => setState(() {
          _selectMode = true;
          _toggle(s.id);
        }),
        borderColor: selected ? p.amber : null,
        color: selected ? p.amber.withValues(alpha: 0.06) : null,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_selecting) Padding(padding: const EdgeInsets.only(right: 10, top: 2), child: Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked, size: 20, color: selected ? p.amber : p.textTertiary)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(8), border: Border.all(color: p.amber.withValues(alpha: 0.35))),
                    child: Text(s.trigger, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono.copyWith(color: p.amber, fontWeight: FontWeight.w800, fontSize: 14)),
                  ),
                ),
                if (hasVars) Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Icons.data_object, size: 15, color: p.textTertiary)),
              ]),
              const SizedBox(height: 9),
              Text(facts.preview.isEmpty ? '(empty)' : facts.preview, maxLines: 3, overflow: TextOverflow.ellipsis, style: mono.copyWith(color: p.textSecondary, fontSize: 12.5, height: 1.5)),
              const SizedBox(height: 9),
              Text('${s.useCount == 0 ? 'Not used yet' : 'Used ${s.useCount}×'} · $lines ${lines == 1 ? 'line' : 'lines'} · ~$tokens tok', style: mono.copyWith(fontSize: 11.5, color: p.textTertiary)),
            ]),
          ),
          if (!_selecting)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: Icon(Icons.more_vert, size: 20, color: p.textTertiary),
              onSelected: (v) async {
                switch (v) {
                  case 'edit':
                    _edit(s);
                  case 'copy':
                    copyToClipboard(context, s.body, message: 'Shortcut text copied');
                  case 'trigger':
                    copyToClipboard(context, s.trigger, message: '${s.trigger} copied');
                  case 'try':
                    openInEditor(context, ref, seedBody: s.body, seedTitle: 'Shortcut ${s.trigger}');
                  case 'dup':
                    await ref.read(vaultProvider.notifier).saveSnippet(Snippet(trigger: '${s.trigger}2', body: s.body));
                    if (mounted) toast(context, 'Duplicated as ${s.trigger}2');
                  case 'delete':
                    final ok = await confirmDialog(context, title: 'Delete shortcut?', message: '${s.trigger} is removed from your folder.', confirmLabel: 'Delete', destructive: true);
                    if (ok) await ref.read(vaultProvider.notifier).deleteSnippet(s.id);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'copy', child: Text('Copy text')),
                PopupMenuItem(value: 'trigger', child: Text('Copy trigger')),
                PopupMenuItem(value: 'try', child: Text('Open text in editor')),
                PopupMenuItem(value: 'dup', child: Text('Duplicate')),
                PopupMenuDivider(),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
        ]),
      );
    }

    return Scaffold(
      backgroundColor: p.bg,
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              header,
              if (total > 0) ...[
                SearchField(controller: _search, hint: 'Search $total shortcuts…', onChanged: (v) => setState(() => _q = v)),
                const SizedBox(height: 10),
                SizedBox(height: 36, child: ListView(scrollDirection: Axis.horizontal, children: [sortChip(_Sort.az, 'A–Z'), sortChip(_Sort.used, 'Most used'), sortChip(_Sort.recent, 'Recently edited')])),
                const SizedBox(height: 14),
              ],
            ]),
          ),
        ),
        if (total == 0)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const EmptyState(icon: Icons.bolt, title: 'No shortcuts yet', body: 'Save a block of text like your role line or output format as /Role or /Format, then type / in the editor to insert it in one tap.'),
              Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                PfBtn(label: 'Add starter shortcuts', icon: Icons.auto_awesome_outlined, primary: true, onPressed: _addStarters),
                PfBtn(label: 'Create my own', icon: Icons.add, onPressed: () => _edit(null)),
              ]),
              const SizedBox(height: 24),
            ]),
          )
        else if (list.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: EmptyState(icon: Icons.search_off, title: 'No match', body: 'No shortcut matches that search.'))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: SliverList.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (c, i) => card(list[i]),
            ),
          ),
      ]),
    );
  }
}

class _ShortcutForm extends ConsumerStatefulWidget {
  final Snippet? shortcut;
  final String? seedBody;
  const _ShortcutForm({this.shortcut, this.seedBody});

  @override
  ConsumerState<_ShortcutForm> createState() => _ShortcutFormState();
}

class _ShortcutFormState extends ConsumerState<_ShortcutForm> {
  late final _trigger = TextEditingController(text: widget.shortcut?.trigger ?? '/');
  late final _body = TextEditingController(text: widget.shortcut?.body ?? widget.seedBody ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _trigger.dispose();
    _body.dispose();
    super.dispose();
  }

  String? _problem() {
    final t = normalizeShortcutTrigger(_trigger.text);
    if (t.isEmpty) return 'Give it a name, like /Role';
    final clash = ref.read(vaultProvider).data.snippets.values.any((s) => s.trigger.toLowerCase() == t.toLowerCase() && s.id != widget.shortcut?.id);
    if (clash) return '$t is already a shortcut';
    return null;
  }

  Future<void> _save() async {
    final t = normalizeShortcutTrigger(_trigger.text);
    final problem = _problem();
    if (problem != null) {
      toast(context, problem);
      return;
    }
    if (_body.text.trim().isEmpty) {
      toast(context, 'Add the text this shortcut should insert.');
      return;
    }
    setState(() => _saving = true);
    final base = widget.shortcut?.clone() ?? Snippet();
    base
      ..trigger = t
      ..body = _body.text;
    await ref.read(vaultProvider.notifier).saveSnippet(base);
    if (mounted) {
      Navigator.pop(context);
      toast(context, 'Shortcut $t saved. Type it after / in the editor.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final t = normalizeShortcutTrigger(_trigger.text);
    final problem = t.isEmpty ? null : _problem();
    final mono = TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback);
    final tokens = TokenEstimator.estimateTokens(_body.text, 'generic', const []);
    final words = Utils.countWords(_body.text);
    return PfFormBody(
      primaryLabel: 'Save shortcut',
      onPrimary: _saving ? null : _save,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PfFieldLabel('Shortcut name', hint: 'type it after / in the editor'),
        TextField(
          controller: _trigger,
          autofocus: widget.shortcut == null,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          style: mono.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
          decoration: InputDecoration(hintText: '/Role', errorText: problem),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in const ['/Role', '/Context', '/Task', '/Format', '/Constraints', '/Sig'])
            ActionChip(visualDensity: VisualDensity.compact, label: Text(s, style: mono.copyWith(fontSize: 12)), onPressed: () => setState(() => _trigger.text = s)),
        ]),
        const PfFieldLabel('Text to insert', hint: 'you can use {{variables}}'),
        TextField(
          controller: _body,
          minLines: 6,
          maxLines: 14,
          onChanged: (_) => setState(() {}),
          style: mono.copyWith(fontSize: 13),
          decoration: const InputDecoration(hintText: 'The text that appears when you pick this shortcut.'),
        ),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('$words words · ~$tokens tokens', style: TextStyle(fontSize: 11.5, color: p.textTertiary))),
        if (t.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderSubtle)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('IN THE EDITOR', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1, color: p.textTertiary)),
              const SizedBox(height: 8),
              Text.rich(TextSpan(style: mono.copyWith(fontSize: 13, color: p.textSecondary), children: [
                const TextSpan(text: 'Type  '),
                TextSpan(text: t, style: TextStyle(color: p.amber, fontWeight: FontWeight.w800)),
                const TextSpan(text: '  →  pick it from the list'),
              ])),
            ]),
          ),
        ],
      ]),
    );
  }
}
