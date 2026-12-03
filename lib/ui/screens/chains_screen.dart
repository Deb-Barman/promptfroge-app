import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/shell.dart';
import '../../core/util.dart';
import '../../data/vault/vault_repository.dart' show VaultData;
import '../../domain/engines/bulk_import.dart';
import '../../domain/engines/token_estimator.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/pf_chrome.dart';
import '../widgets/common.dart';
import '../widgets/fill_variables.dart';
import '../widgets/json_add_sheet.dart';
import '../widgets/pf_dialog.dart';

const String _kChainExample = '''[
  {
    "Name": "Blog post pipeline",
    "Description": "Outline, draft, then critique",
    "Steps": [
      "Outline a blog post",
      { "Prompt": "Draft the post", "Note": "Use the outline from step 1" },
      { "Prompt": "Critique the draft", "Text": "Review this draft and list 5 improvements: {{draft}}" }
    ]
  }
]''';

/// New chain: fill in manually, paste JSON or upload a JSON file. Steps in JSON are prompt titles (or ids);
/// a step that matches no saved prompt becomes a new prompt so the chain is never left with a hole.
Future<void> showNewChain(BuildContext context, WidgetRef ref) {
  return showJsonAddSheet(
    context,
    title: 'New chain',
    manual: const _ChainForm(),
    exampleJson: _kChainExample,
    onImport: (raw) async {
      final vn = ref.read(vaultProvider.notifier);
      final r = BulkImporter.parseChains(raw, ref.read(vaultProvider).data.prompts);
      for (final pr in r.newPrompts) {
        await vn.savePrompt(pr);
      }
      for (final c in r.chains) {
        await vn.saveChain(c);
      }
      final n = r.chains.length;
      final created = r.newPrompts.length;
      return 'Imported $n chain${n == 1 ? '' : 's'}${created > 0 ? ' · created $created new prompt${created == 1 ? '' : 's'}' : ''}${r.skippedInvalid > 0 ? ' · skipped ${r.skippedInvalid}' : ''}';
    },
  );
}

/// Ready-made chains (each step becomes a prompt in your library, so you can edit them freely).
const List<(String, String, String)> _kStarterChains = [
  (
    'Write an article',
    'Outline, draft, critique and polish a piece of writing',
    '''[{"Name":"Write an article","Description":"Outline, draft, critique and polish a piece of writing","Steps":[
{"Prompt":"Article · Outline","Text":"Create a detailed outline for an article about {{topic}} for {{audience}}. Include a hook, 4-6 sections and a conclusion.","Note":"Paste the outline into the next step"},
{"Prompt":"Article · Draft","Text":"Write the full article from this outline in a {{tone}} tone:\\n{{previous_output}}"},
{"Prompt":"Article · Critique","Text":"Critique this draft. List the 5 most important improvements, ordered by impact:\\n{{previous_output}}"},
{"Prompt":"Article · Polish","Text":"Rewrite the draft applying this feedback. Keep the structure and voice:\\n{{feedback}}\\n\\nDraft:\\n{{draft}}"}]}]''',
  ),
  (
    'Research to action plan',
    'Turn a question into findings and a concrete plan',
    '''[{"Name":"Research to action plan","Description":"Turn a question into findings and a concrete plan","Steps":[
{"Prompt":"Research · Questions","Text":"I want to understand {{topic}}. List the 8 most important questions I should answer, from basics to advanced."},
{"Prompt":"Research · Findings","Text":"Answer these questions concisely, and say clearly when you are unsure:\\n{{previous_output}}"},
{"Prompt":"Research · Action plan","Text":"From these findings, write a prioritised action plan with owners, effort and the first three steps for this week:\\n{{previous_output}}"}]}]''',
  ),
  (
    'Build a feature (code)',
    'Plan, implement, review and test',
    '''[{"Name":"Build a feature (code)","Description":"Plan, implement, review and test","Steps":[
{"Prompt":"Code · Plan","Text":"Plan how to build this feature in {{language}}: {{feature}}. List files to change, risks and a step-by-step approach."},
{"Prompt":"Code · Implement","Text":"Implement the plan below. Output complete code only, with brief comments:\\n{{previous_output}}"},
{"Prompt":"Code · Review","Text":"Review this code for bugs, security issues and readability. Give concrete fixes:\\n{{previous_output}}"},
{"Prompt":"Code · Tests","Text":"Write thorough unit tests for this code, including edge cases:\\n{{code}}"}]}]''',
  ),
  (
    'Refine a prompt',
    'Draft, critique and rewrite a prompt until it is sharp',
    '''[{"Name":"Refine a prompt","Description":"Draft, critique and rewrite a prompt until it is sharp","Steps":[
{"Prompt":"Refine · Draft","Text":"Write a clear, structured prompt (role, task, constraints, output format) that makes an AI do this: {{goal}}"},
{"Prompt":"Refine · Critique","Text":"Critique this prompt: what is ambiguous, missing or likely to fail? Give 5 specific issues:\\n{{previous_output}}"},
{"Prompt":"Refine · Rewrite","Text":"Rewrite the prompt fixing every issue listed. Return only the final prompt:\\n{{previous_output}}"}]}]''',
  ),
];

enum _ChainSort { recent, az, steps }

/// Chains: ordered multi-step workflows made of saved prompts. "Run" walks through the steps
/// so you can copy each one into your tool of choice (nothing is sent anywhere).
class ChainsScreen extends ConsumerStatefulWidget {
  const ChainsScreen({super.key});

  @override
  ConsumerState<ChainsScreen> createState() => _ChainsScreenState();
}

class _ChainsScreenState extends ConsumerState<ChainsScreen> {
  final _search = TextEditingController();
  String _q = '';
  _ChainSort _sort = _ChainSort.recent;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _duplicate(Chain ch) async {
    await ref.read(vaultProvider.notifier).saveChain(Chain(name: '${ch.name.isEmpty ? 'Untitled chain' : ch.name} (copy)', description: ch.description, steps: [for (final s in ch.steps) ChainStep(promptId: s.promptId, note: s.note)]));
    if (mounted) toast(context, 'Chain duplicated');
  }

  /// All steps as one Markdown document (handy to paste into a single long conversation).
  String _asMarkdown(Chain ch, VaultData d) {
    final b = StringBuffer('# ${ch.name.isEmpty ? 'Untitled chain' : ch.name}\n\n');
    if (ch.description.isNotEmpty) b.writeln('${ch.description}\n');
    for (var i = 0; i < ch.steps.length; i++) {
      final s = ch.steps[i];
      final pr = s.promptId == null ? null : d.prompts[s.promptId];
      b.writeln('## Step ${i + 1}: ${pr?.displayTitle ?? 'Missing prompt'}\n');
      if (s.note.isNotEmpty) b.writeln('_${s.note}_\n');
      b.writeln('${pr?.body ?? ''}\n');
    }
    return b.toString();
  }

  Future<void> _starters() async {
    final d = ref.read(vaultProvider).data;
    final have = d.chains.values.map((c) => c.name.toLowerCase()).toSet();
    await showPfSheet<void>(
      context,
      title: 'Starter chains',
      full: true,
      builder: (ctx) {
        final p = ctx.pf;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('One tap adds the chain and creates its prompts in your library, so you can edit every step.', style: TextStyle(color: p.textSecondary, fontSize: 13))),
          for (final st in _kStarterChains)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PfCard(
                onTap: () async {
                  final vn = ref.read(vaultProvider.notifier);
                  final r = BulkImporter.parseChains(st.$3, ref.read(vaultProvider).data.prompts);
                  for (final pr in r.newPrompts) {
                    await vn.savePrompt(pr);
                  }
                  for (final c in r.chains) {
                    await vn.saveChain(c);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) toast(context, 'Added “${st.$1}” with ${r.newPrompts.length} prompts');
                },
                child: Row(children: [
                  Icon(Icons.account_tree_outlined, color: p.amber),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(st.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(st.$2, style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                    ]),
                  ),
                  if (have.contains(st.$1.toLowerCase())) Text('added', style: TextStyle(color: p.green, fontSize: 12, fontWeight: FontWeight.w700)) else Icon(Icons.add_circle_outline, color: p.textTertiary),
                ]),
              ),
            ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final vault = ref.watch(vaultProvider);
    final d = vault.data;
    final s = d.settings;
    final q = _q.trim().toLowerCase();
    final chains = d.chains.values.where((c) => q.isEmpty || '${c.name} ${c.description}'.toLowerCase().contains(q)).toList();
    switch (_sort) {
      case _ChainSort.recent:
        chains.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      case _ChainSort.az:
        chains.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case _ChainSort.steps:
        chains.sort((a, b) => b.steps.length.compareTo(a.steps.length));
    }

    Widget sortChip(_ChainSort k, String label) {
      final on = _sort == k;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: () => setState(() => _sort = k),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? p.amber.withValues(alpha: 0.16) : p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? p.amber : p.border)),
            child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? p.text : p.textSecondary)),
          ),
        ),
      );
    }

    Widget card(Chain ch) {
      final missing = ch.steps.where((st) => st.promptId == null || !d.prompts.containsKey(st.promptId)).length;
      final titles = [for (final st in ch.steps) st.promptId == null ? null : d.prompts[st.promptId]?.displayTitle];
      var tokens = 0;
      for (final st in ch.steps) {
        final pr = st.promptId == null ? null : d.prompts[st.promptId];
        if (pr != null) tokens += TokenEstimator.estimateTokens(pr.body, s.selectedModel, s.customModels);
      }
      return PfCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 6, 14),
        onTap: () => showPfSheet<void>(context, title: ch.name.isEmpty ? 'Untitled chain' : ch.name, full: true, builder: (_) => _ChainRunner(chainId: ch.id)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(ch.name.isEmpty ? 'Untitled chain' : ch.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'run':
                    await showPfSheet<void>(context, title: ch.name.isEmpty ? 'Untitled chain' : ch.name, full: true, builder: (_) => _ChainRunner(chainId: ch.id));
                  case 'edit':
                    await showPfBoxDialog<void>(context, title: 'Edit chain', child: _ChainForm(chain: ch));
                  case 'dup':
                    await _duplicate(ch);
                  case 'md':
                    await copyToClipboard(context, _asMarkdown(ch, d), message: 'Whole chain copied as Markdown');
                  case 'json':
                    final json = const JsonEncoder.withIndent('  ').convert([
                      {
                        'Name': ch.name,
                        if (ch.description.isNotEmpty) 'Description': ch.description,
                        'Steps': [
                          for (final st in ch.steps) {'Prompt': d.prompts[st.promptId]?.displayTitle ?? 'Missing prompt', if (st.note.isNotEmpty) 'Note': st.note},
                        ],
                      }
                    ]);
                    await copyToClipboard(context, json, message: 'Chain copied as JSON');
                  case 'delete':
                    final ok = await confirmDialog(context, title: 'Delete chain?', message: 'The chain file is removed. Its prompts are kept.', confirmLabel: 'Delete', destructive: true);
                    if (ok) await ref.read(vaultProvider.notifier).deleteChain(ch.id);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'run', child: Text('Run')),
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'dup', child: Text('Duplicate')),
                PopupMenuItem(value: 'md', child: Text('Copy whole chain (Markdown)')),
                PopupMenuItem(value: 'json', child: Text('Copy as JSON')),
                PopupMenuDivider(),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ]),
          if (ch.description.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 10), child: Text(ch.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textSecondary, fontSize: 13))),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Text(
              [for (final t in titles) t ?? '⚠ missing'].join('  →  '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textTertiary, fontSize: 12, height: 1.4),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            StatusBadge('${ch.steps.length} steps', p.blue),
            StatusBadge('~$tokens tokens', p.violet),
            if (missing > 0) StatusBadge('$missing missing', p.amber),
            Padding(padding: const EdgeInsets.only(top: 3), child: Text(Utils.timeAgo(ch.updatedAt), style: TextStyle(color: p.textTertiary, fontSize: 11.5))),
          ]),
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
              PfPageHeader(
                title: 'Prompt Chains',
                subtitle: 'Plan multi-step workflows: one prompt’s output feeding the next. A planning tool, nothing here calls any model.',
                actions: [
                  PfBtn(label: 'New Chain', icon: Icons.add, primary: true, onPressed: () => showNewChain(context, ref)),
                  PfIconBtn(icon: Icons.auto_awesome_outlined, tooltip: 'Starter chains', onPressed: _starters),
                ],
              ),
              if (d.chains.length > 1) ...[
                SearchField(controller: _search, hint: 'Search ${d.chains.length} chains…', onChanged: (v) => setState(() => _q = v)),
                const SizedBox(height: 10),
                SizedBox(height: 36, child: ListView(scrollDirection: Axis.horizontal, children: [sortChip(_ChainSort.recent, 'Recent'), sortChip(_ChainSort.az, 'A–Z'), sortChip(_ChainSort.steps, 'Most steps')])),
                const SizedBox(height: 12),
              ],
            ]),
          ),
        ),
        if (d.chains.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const EmptyState(icon: Icons.account_tree_outlined, title: 'No chains yet', body: 'A chain strings saved prompts together as steps, for example outline → draft → critique.'),
              Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                PfBtn(label: 'Add a starter chain', icon: Icons.auto_awesome_outlined, primary: true, onPressed: _starters),
                PfBtn(label: 'Create my own', icon: Icons.add, onPressed: () => showNewChain(context, ref)),
              ]),
              const SizedBox(height: 24),
            ]),
          )
        else if (chains.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: EmptyState(icon: Icons.search_off, title: 'No match', body: 'No chain matches that search.'))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            sliver: SliverList.separated(itemCount: chains.length, separatorBuilder: (_, __) => const SizedBox(height: 10), itemBuilder: (c, i) => card(chains[i])),
          ),
      ]),
    );
  }
}

class _ChainRunner extends ConsumerStatefulWidget {
  final String chainId;
  const _ChainRunner({required this.chainId});

  @override
  ConsumerState<_ChainRunner> createState() => _ChainRunnerState();
}

class _ChainRunnerState extends ConsumerState<_ChainRunner> {
  final Set<String> _done = {};
  bool _carry = true; // add a {{previous_output}} placeholder to every step after the first

  /// Text to copy for step [i]: the prompt, plus (optionally) a slot for the previous step's answer.
  String _stepText(Prompt pr, int i) {
    if (!_carry || i == 0 || pr.body.contains('{{previous_output}}')) return pr.body;
    return '${pr.body}\n\nOutput of the previous step:\n{{previous_output}}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final vault = ref.watch(vaultProvider);
    final d = vault.data;
    final s = d.settings;
    final chain = d.chains[widget.chainId];
    if (chain == null) return const SizedBox(height: 120, child: Center(child: Text('Chain not found')));
    final allDone = chain.steps.isNotEmpty && _done.length >= chain.steps.length;
    var total = 0;
    for (final st in chain.steps) {
      final pr = st.promptId == null ? null : d.prompts[st.promptId];
      if (pr != null) total += TokenEstimator.estimateTokens(pr.body, s.selectedModel, s.customModels);
    }
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
      if (chain.description.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(chain.description, style: TextStyle(color: p.textSecondary))),
      Row(children: [
        Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: chain.steps.isEmpty ? 0 : _done.length / chain.steps.length, minHeight: 6, backgroundColor: p.surface3, valueColor: AlwaysStoppedAnimation(allDone ? p.green : p.amber)))),
        const SizedBox(width: 10),
        Text(allDone ? 'Complete' : '${_done.length} of ${chain.steps.length} done', style: TextStyle(color: allDone ? p.green : p.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 6),
      Text('~$total tokens across ${chain.steps.length} steps', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        value: _carry,
        onChanged: (v) => setState(() => _carry = v),
        title: const Text('Pass each answer to the next step', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        subtitle: Text('Adds a {{previous_output}} slot you paste the last answer into.', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
      ),
      Wrap(spacing: 8, runSpacing: 0, children: [
        TextButton.icon(
          icon: const Icon(Icons.copy_all, size: 18),
          label: const Text('Copy all steps'),
          onPressed: () async {
            final b = StringBuffer();
            for (var i = 0; i < chain.steps.length; i++) {
              final pr = chain.steps[i].promptId == null ? null : d.prompts[chain.steps[i].promptId];
              if (pr == null) continue;
              b.writeln('### Step ${i + 1}: ${pr.displayTitle}\n\n${pr.body}\n');
            }
            await copyToClipboard(context, b.toString(), message: 'All steps copied');
          },
        ),
        TextButton.icon(icon: const Icon(Icons.done_all, size: 18), label: const Text('Mark all'), onPressed: () => setState(() => _done.addAll(chain.steps.map((st) => st.id)))),
        TextButton.icon(icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Reset'), onPressed: _done.isEmpty ? null : () => setState(_done.clear)),
      ]),
      const SizedBox(height: 4),
      for (var i = 0; i < chain.steps.length; i++)
        Builder(builder: (context) {
          final st = chain.steps[i];
          final pr = st.promptId == null ? null : d.prompts[st.promptId];
          final isDone = _done.contains(st.id);
          final firstActive = !isDone && _done.length == i;
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: PfCard(
              borderColor: firstActive ? p.amber : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Checkbox(value: isDone, onChanged: (v) => setState(() => v == true ? _done.add(st.id) : _done.remove(st.id))),
                  Expanded(child: Text('${i + 1}. ${pr?.displayTitle ?? 'Missing prompt'}', style: TextStyle(fontWeight: FontWeight.w700, color: pr == null ? p.amber : null, decoration: isDone ? TextDecoration.lineThrough : null))),
                  if (firstActive) StatusBadge('NEXT', p.amber),
                ]),
                if (st.note.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 12, bottom: 6), child: Text(st.note, style: TextStyle(color: p.textSecondary, fontSize: 13))),
                if (pr != null) ...[
                  Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), child: Text(pr.body.trim(), maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textTertiary, fontSize: 12, height: 1.4))),
                  Row(children: [
                    TextButton.icon(
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy'),
                      onPressed: () async {
                        final text = await fillVariables(context, _stepText(pr, i), title: pr.displayTitle, actionLabel: 'Copy');
                        if (text != null && context.mounted) {
                          await copyToClipboard(context, text);
                          await ref.read(vaultProvider.notifier).incrementUse(pr.id);
                          if (mounted) setState(() => _done.add(st.id));
                        }
                      },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Open'),
                      onPressed: () {
                        Navigator.pop(context);
                        openInEditor(context, ref, promptId: pr.id);
                      },
                    ),
                  ]),
                ],
              ]),
            ),
          );
        }),
    ]);
  }
}

class _ChainForm extends ConsumerStatefulWidget {
  final Chain? chain;
  const _ChainForm({this.chain});

  @override
  ConsumerState<_ChainForm> createState() => _ChainFormState();
}

class _ChainFormState extends ConsumerState<_ChainForm> {
  late final _name = TextEditingController(text: widget.chain?.name ?? '');
  late final _desc = TextEditingController(text: widget.chain?.description ?? '');
  late final List<ChainStep> _steps = widget.chain?.steps.map((s) => s.clone()).toList() ?? [];

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _addStep() async {
    final d = ref.read(vaultProvider).data;
    final prompts = d.prompts.values.where((x) => !x.archived).toList()..sort((a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()));
    final id = await showPfSheet<String>(
      context,
      title: 'Choose a prompt',
      builder: (ctx) => prompts.isEmpty
          ? const SingleChildScrollView(child: EmptyState(icon: Icons.description_outlined, title: 'No prompts yet', body: 'Create a prompt first, then add it as a step.'))
          : ListView(shrinkWrap: true, children: [for (final x in prompts) ListTile(title: Text(x.displayTitle), onTap: () => Navigator.pop(ctx, x.id))]),
    );
    if (id != null) setState(() => _steps.add(ChainStep(promptId: id)));
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      toast(context, 'Give the chain a name.');
      return;
    }
    if (_steps.isEmpty) {
      toast(context, 'Add at least one step.');
      return;
    }
    final base = widget.chain?.clone() ?? Chain();
    base
      ..name = _name.text.trim()
      ..description = _desc.text.trim()
      ..steps = _steps;
    await ref.read(vaultProvider.notifier).saveChain(base);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final d = ref.watch(vaultProvider).data;
    return PfFormBody(
      primaryLabel: 'Save chain',
      onPrimary: _save,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PfFieldLabel('Chain name'),
        TextField(
          controller: _name,
          autofocus: widget.chain == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. Research to action plan'),
        ),
        const PfFieldLabel('Description', hint: 'optional'),
        TextField(controller: _desc, minLines: 2, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'What this workflow produces')),
        PfFieldLabel('Steps', hint: _steps.isEmpty ? 'run in order' : '${_steps.length} step${_steps.length == 1 ? '' : 's'} · drag to reorder'),
        if (_steps.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.border)),
            child: Text('No steps yet. Each step is one of your prompts; its output feeds the next step.', style: TextStyle(fontSize: 13, height: 1.4, color: p.textTertiary)),
          )
        else
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorder: (o, n) => setState(() {
              if (n > o) n -= 1;
              _steps.insert(n, _steps.removeAt(o));
            }),
            children: [
              for (var i = 0; i < _steps.length; i++)
                Container(
                  key: ValueKey(_steps[i].id),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.border)),
                  child: ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 4, right: 0),
                    leading: ReorderableDragStartListener(
                      index: i,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.drag_indicator, size: 20, color: p.textTertiary),
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.16), shape: BoxShape.circle),
                          child: Text('${i + 1}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: p.amber)),
                        ),
                      ]),
                    ),
                    title: Text(d.prompts[_steps[i].promptId]?.displayTitle ?? 'Missing prompt', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(_steps[i].note.isEmpty ? 'Tap to add a note' : _steps[i].note, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
                    onTap: () async {
                      final n = await textPrompt(context, title: 'Step note', label: 'What happens in this step?', initial: _steps[i].note, maxLines: 3);
                      if (n != null) setState(() => _steps[i].note = n.trim());
                    },
                    trailing: IconButton(tooltip: 'Remove step', icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _steps.removeAt(i))),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 4),
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(icon: const Icon(Icons.add, size: 18), label: const Text('Add step'), onPressed: _addStep)),
      ]),
    );
  }
}
