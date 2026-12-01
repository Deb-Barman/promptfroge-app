import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/shell.dart';
import '../../core/constants.dart';
import '../../core/util.dart';
import '../../domain/engines/token_estimator.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'fill_variables.dart';
import 'prompt_card.dart' show promptScore;

/// Read-only view of a prompt: the full text (with {{variables}} highlighted and selectable), quality score,
/// size, tags and one-tap actions. Opening the editor is a deliberate second step.
Future<void> showPromptPreview(BuildContext context, WidgetRef ref, String promptId) {
  final title = ref.read(vaultProvider).data.prompts[promptId]?.displayTitle ?? 'Prompt';
  return showPfSheet<void>(context, title: title, full: true, builder: (ctx) => _PromptPreview(promptId: promptId, outer: context));
}

class _PromptPreview extends ConsumerStatefulWidget {
  final String promptId;
  final BuildContext outer;
  const _PromptPreview({required this.promptId, required this.outer});

  @override
  ConsumerState<_PromptPreview> createState() => _PromptPreviewState();
}

class _PromptPreviewState extends ConsumerState<_PromptPreview> {
  double _size = 14;

  List<InlineSpan> _spans(String text, Color varColor) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in RegExp(r'\{\{[^}]+\}\}').allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      spans.add(TextSpan(text: m.group(0), style: TextStyle(color: varColor, fontWeight: FontWeight.w700)));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return spans;
  }

  Widget _stat(PfPalette p, IconData icon, String value, String label) => Expanded(
        child: Column(children: [
          Icon(icon, size: 17, color: p.textTertiary),
          const SizedBox(height: 4),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          Text(label, maxLines: 1, style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final vault = ref.watch(vaultProvider);
    final vn = ref.read(vaultProvider.notifier);
    final x = vault.data.prompts[widget.promptId];
    if (x == null) return const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('This prompt no longer exists.')));
    final s = vault.data.settings;
    final score = promptScore(x, s.scoringProfile);
    final words = Utils.countWords(x.body);
    final tokens = TokenEstimator.estimateTokens(x.body, s.selectedModel, s.customModels);
    final mins = (words / 200).ceil();
    final cat = categoryById(x.category);
    final hasVars = RegExp(r'\{\{[^}]+\}\}').hasMatch(x.body);
    final mono = TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: _size, height: 1.55, color: p.text);

    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        StatusBadge(cat.label.toUpperCase(), pfColor(cat.color)),
        StatusBadge(x.status.toUpperCase(), p.blue),
        if (x.favorite) Icon(Icons.star, size: 18, color: p.amber),
        if (x.pinned) Icon(Icons.push_pin, size: 17, color: p.amber),
        if (x.bestOf) Icon(Icons.emoji_events, size: 18, color: p.amber),
        if (x.archived) StatusBadge('ARCHIVED', p.textTertiary),
        for (final t in x.tags.take(8)) Text('#$t', style: TextStyle(fontSize: 12, color: p.textSecondary)),
      ]),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
        child: Row(children: [
          _stat(p, Icons.speed, '$score', 'score'),
          _stat(p, Icons.notes, '$words', 'words'),
          _stat(p, Icons.token_outlined, '~$tokens', 'tokens'),
          _stat(p, Icons.schedule, mins <= 1 ? '<1 min' : '$mins min', 'read'),
          _stat(p, Icons.content_copy, '${x.useCount}', 'used'),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Text('${Utils.timeAgo(x.updatedAt)} · created ${DateTime.fromMillisecondsSinceEpoch(x.createdAt).toString().substring(0, 10)} · v${x.currentVersion}', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
        const Spacer(),
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Smaller text', icon: const Icon(Icons.text_decrease, size: 20), onPressed: _size <= 11 ? null : () => setState(() => _size -= 1)),
        IconButton(visualDensity: VisualDensity.compact, tooltip: 'Larger text', icon: const Icon(Icons.text_increase, size: 20), onPressed: _size >= 22 ? null : () => setState(() => _size += 1)),
      ]),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: p.editorBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
        child: x.body.trim().isEmpty ? Text('This prompt is empty.', style: mono.copyWith(color: p.textTertiary)) : SelectableText.rich(TextSpan(style: mono, children: _spans(x.body, p.amber))),
      ),
      if (hasVars)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('Highlighted {{variables}} can be filled in with “Fill & copy”.', style: TextStyle(fontSize: 11.5, color: p.textTertiary))),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: FilledButton.icon(
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copy'),
            onPressed: () async {
              await copyToClipboard(context, x.body, message: 'Copied “${x.displayTitle}”');
              await vn.incrementUse(x.id);
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Open in editor'),
            onPressed: () {
              Navigator.pop(context);
              if (widget.outer.mounted) openInEditor(widget.outer, ref, promptId: x.id);
            },
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 0, children: [
        if (hasVars)
          TextButton.icon(
            icon: const Icon(Icons.data_object, size: 18),
            label: const Text('Fill & copy'),
            onPressed: () async {
              final text = await fillVariables(context, x.body, title: x.displayTitle, actionLabel: 'Copy');
              if (text == null || !context.mounted) return;
              await copyToClipboard(context, text, message: 'Copied with your values');
              await vn.incrementUse(x.id);
            },
          ),
        TextButton.icon(icon: Icon(x.favorite ? Icons.star : Icons.star_border, size: 18), label: Text(x.favorite ? 'Unfavorite' : 'Favorite'), onPressed: () => vn.toggleFavorite(x.id)),
        TextButton.icon(icon: Icon(x.pinned ? Icons.push_pin : Icons.push_pin_outlined, size: 18), label: Text(x.pinned ? 'Unpin' : 'Pin'), onPressed: () => vn.togglePinned(x.id)),
        TextButton.icon(
          icon: const Icon(Icons.history, size: 18),
          label: const Text('History'),
          onPressed: () {
            final router = GoRouter.of(widget.outer);
            Navigator.pop(context);
            router.push('/history?id=${x.id}');
          },
        ),
      ]),
    ]);
  }
}
