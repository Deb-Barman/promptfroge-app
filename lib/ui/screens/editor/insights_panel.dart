import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants.dart';
import '../../../core/util.dart';
import '../../../domain/engines/analyzer.dart';
import '../../../domain/engines/dna_registry.dart';
import '../../../domain/engines/readability.dart';
import '../../../domain/engines/search_engine.dart';
import '../../../domain/engines/token_estimator.dart';
import '../../../domain/models.dart';
import '../../../state/tokenizer_provider.dart';
import '../../../state/vault_notifier.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/model_picker.dart';
import '../../widgets/pf_chrome.dart';
import '../dna_settings.dart';
import 'editor_tools.dart' show formatVolumeCost;

String _fmtCall(double c) => c == 0 ? '\$0' : (c < 0.01 ? '\$${c.toStringAsFixed(5)}' : '\$${c.toStringAsFixed(4)}');

String _grouped(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// The editor's side cards (the web app's right-hand column), shown under the text on a phone:
/// Prompt DNA, Prompt Analyzer, Readability, Model & Tokens (with a model switcher) and Related prompts.
///
/// Everything is computed from a debounced copy of the text, so typing never waits on the analysis.
class EditorInsights extends ConsumerStatefulWidget {
  final TextEditingController controller;
  final List<PromptBlock>? blocks;
  final String? promptId;
  final String profileId;
  final ValueChanged<String> onProfile;
  final VoidCallback onCopyAs;
  final ValueChanged<String> onOpenPrompt;
  const EditorInsights({
    super.key,
    required this.controller,
    required this.blocks,
    required this.promptId,
    required this.profileId,
    required this.onProfile,
    required this.onCopyAs,
    required this.onOpenPrompt,
  });

  @override
  ConsumerState<EditorInsights> createState() => _EditorInsightsState();
}

class _EditorInsightsState extends ConsumerState<EditorInsights> {
  Timer? _fast;
  Timer? _slow;
  String _text = '';
  List<DnaEntry> _dna = const [];
  int _dnaVersion = -1;
  AnalysisResult? _res;
  ReadabilityResult? _read;
  List<RelatedPrompt> _related = const [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
    _applyFast();
    _applySlow();
  }

  @override
  void didUpdateWidget(EditorInsights old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
    }
    if (old.profileId != widget.profileId || old.blocks != widget.blocks) _computeFast();
    if (old.promptId != widget.promptId) _computeSlow();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _fast?.cancel();
    _slow?.cancel();
    super.dispose();
  }

  void _onText() {
    if (widget.controller.text == _text) return; // caret moves do not need new analysis
    _fast?.cancel();
    _slow?.cancel();
    _fast = Timer(const Duration(milliseconds: 280), _computeFast);
    _slow = Timer(const Duration(milliseconds: 1100), _computeSlow);
  }

  void _applyFast() {
    final t = widget.controller.text;
    _text = t;
    _dna = Analyzer.dnaFor(t, widget.blocks);
    _dnaVersion = DnaRegistry.version;
    _res = Analyzer.evaluate(t, profileId: widget.profileId);
    _read = ReadabilityEngine.analyze(t);
  }

  void _applySlow() {
    final t = widget.controller.text;
    final probe = t.length > 4000 ? t.substring(0, 4000) : t;
    _related = probe.trim().isEmpty ? const <RelatedPrompt>[] : SearchEngine.relatedTo(ref.read(vaultProvider).data, widget.promptId ?? '', probe, limit: 4);
  }

  void _computeFast() {
    if (!mounted) return;
    setState(_applyFast);
  }

  void _computeSlow() {
    if (!mounted) return;
    setState(_applySlow);
  }

  Color _barColor(PfPalette p, int v) => v < 50 ? p.red : (v < 80 ? p.amber : p.green);

  Widget _kv(PfPalette p, String k, String v) => Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(children: [
          Expanded(child: Text(k, style: TextStyle(fontSize: 13.5, color: p.textSecondary))),
          Text(v, style: TextStyle(fontSize: 13.5, color: p.textSecondary, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    ref.watch(tokenizerProvider);
    final settings = ref.watch(vaultProvider.select((v) => v.data.settings));
    if (_dnaVersion != DnaRegistry.version) {
      // the user changed their DNA elements in Settings
      _dna = Analyzer.dnaFor(_text, widget.blocks);
      _dnaVersion = DnaRegistry.version;
    }
    final dna = _dna;
    final empty = _text.trim().isEmpty;
    final present = dna.where((e) => e.strength > 0).length;
    final res = _res;
    final read = _read;
    final model = TokenEstimator.getModel(settings.selectedModel, settings.customModels);
    final tok = TokenEstimator.estimateTokens(_text, settings.selectedModel, settings.customModels);
    final perCall = TokenEstimator.costForTokens(tok, settings.selectedModel, settings.customModels);
    final ctx = TokenEstimator.statusForTokens(tok, settings.selectedModel, settings.customModels);
    final exact = TokenEstimator.isExact(settings.selectedModel, settings.customModels);
    String cap(String k) => k.isEmpty ? k : k[0].toUpperCase() + k.substring(1);
    final barColor = ctx.level == 'over' ? p.red : (ctx.level == 'warn' ? p.amber : p.blue);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        PfCard(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: PfCardLabel('Prompt DNA')),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => showDnaElementsEditor(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.tune, size: 16, color: p.amber),
                      const SizedBox(width: 4),
                      Text('Customize', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.amber)),
                    ]),
                  ),
                ),
              ),
            ]),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Row(children: [
                for (final e in dna) Expanded(child: Container(height: 11, color: pfColor(e.color).withValues(alpha: e.strength > 0 ? 0.45 + 0.55 * e.strength : 0.16))),
              ]),
            ),
            const SizedBox(height: 8),
            Text(empty ? '${dna.length} elements to build with. They light up as you write.' : '$present of ${dna.length} elements present', style: TextStyle(fontSize: 12.5, color: p.textSecondary)),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 6, children: [
              for (final e in dna)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: pfColor(e.color).withValues(alpha: e.strength > 0 ? 1 : 0.4), borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 5),
                  Text(e.label, style: TextStyle(fontSize: 11.5, color: e.strength > 0 ? p.textSecondary : p.textTertiary)),
                ]),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        if (res != null)
          PfCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: PfCardLabel('Prompt Analyzer')),
                if (!empty) Text('${res.overall}/100', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: scoreColor(context, res.overall.toDouble()))),
              ]),
              PfSelect<String>(
                value: kScoringProfiles.any((x) => x.id == widget.profileId) ? widget.profileId : 'default',
                options: [for (final x in kScoringProfiles) MapEntry(x.id, x.label)],
                onChanged: widget.onProfile,
              ),
              const SizedBox(height: 14),
              if (empty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.edit_note, size: 22, color: p.textTertiary),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Nothing to score yet. Start writing and each score fills in as your prompt takes shape.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary))),
                  ]),
                )
              else
              for (final e in res.scores.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Row(children: [
                    SizedBox(width: 104, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(cap(e.key), maxLines: 1, style: TextStyle(fontSize: 12.5, color: p.textSecondary)))),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: e.value / 100, minHeight: 7, backgroundColor: p.surface3, valueColor: AlwaysStoppedAnimation(_barColor(p, e.value))),
                      ),
                    ),
                    SizedBox(width: 34, child: Text('${e.value}', textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback))),
                  ]),
                ),
              if (!empty && res.issues.isNotEmpty) ...[
                const SizedBox(height: 4),
                for (final i in res.issues.take(6))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(i.level == 'error' ? Icons.error_outline : (i.level == 'warn' ? Icons.warning_amber_rounded : Icons.check_circle_outline), size: 16, color: i.level == 'error' ? p.red : (i.level == 'warn' ? p.amber : p.green)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(i.msg, style: TextStyle(fontSize: 12.5, color: p.textSecondary, height: 1.35))),
                    ]),
                  ),
              ],
            ]),
          ),
        const SizedBox(height: 12),
        // ---- Readability
        if (read != null)
          PfCard(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const PfCardLabel('Readability'),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${read.fleschScore}', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, height: 1, color: scoreColor(context, read.fleschScore.toDouble()), fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
                const SizedBox(width: 12),
                Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('${read.label} · grade ~${read.gradeLevel.round()}', style: TextStyle(fontSize: 14, color: p.textSecondary))),
              ]),
              const SizedBox(height: 6),
              _kv(p, 'Avg sentence length', '${read.avgSentenceLen % 1 == 0 ? read.avgSentenceLen.toInt() : read.avgSentenceLen} words'),
              _kv(p, 'Avg word length', '${read.avgWordLen} chars'),
              _kv(p, 'Syllables / word', '${read.syllablesPerWord % 1 == 0 ? read.syllablesPerWord.toInt() : read.syllablesPerWord}'),
            ]),
          ),
        const SizedBox(height: 12),
        // ---- Model & tokens
        PfCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: PfCardLabel('Model & tokens')),
              Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(exact ? 'exact' : 'est.', style: TextStyle(fontSize: 11.5, color: p.textTertiary))),
            ]),
            const Align(alignment: Alignment.centerLeft, child: SizedBox(width: 230, child: ModelChipButton())),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: (ctx.pct / 100).clamp(0.0, 1.0).toDouble(), minHeight: 5, backgroundColor: p.surface3, valueColor: AlwaysStoppedAnimation(barColor)),
                ),
              ),
              const SizedBox(width: 12),
              Text('${_grouped(ctx.tokens)} / ${_grouped(model.contextWindow)}', style: TextStyle(fontSize: 12.5, color: p.textSecondary, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
            ]),
            const SizedBox(height: 12),
            Text.rich(TextSpan(style: TextStyle(fontSize: 13.5, color: p.textSecondary), children: [
              const TextSpan(text: 'Est. cost per call: '),
              TextSpan(text: _fmtCall(perCall), style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
            ])),
            const SizedBox(height: 10),
            _VolumeRow(perCall: perCall, calls: settings.volumeCallsPerMonth),
            const SizedBox(height: 14),
            Center(child: TextButton(onPressed: widget.onCopyAs, child: const Text('Copy as…', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)))),
          ]),
        ),
        const SizedBox(height: 12),
        // ---- Related prompts
        PfCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PfCardLabel('Related prompts'),
            if (_related.isEmpty)
              Text('Nothing similar yet. Related prompts appear as you write.', style: TextStyle(fontSize: 13, color: p.textTertiary, height: 1.4))
            else
              for (final r in _related)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onOpenPrompt(r.prompt.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.prompt.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('${(r.sim * 100).round()}% similar · ${Utils.timeAgo(r.prompt.updatedAt)}', style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
                    ]),
                  ),
                ),
          ]),
        ),
      ],
    );
  }
}

/// "At [1000] calls/mo: $0.014". The call count is saved with the vault settings.
class _VolumeRow extends ConsumerStatefulWidget {
  final double perCall;
  final int calls;
  const _VolumeRow({required this.perCall, required this.calls});

  @override
  ConsumerState<_VolumeRow> createState() => _VolumeRowState();
}

class _VolumeRowState extends ConsumerState<_VolumeRow> {
  late final _ctrl = TextEditingController(text: '${widget.calls}');
  late int _calls = widget.calls;
  Timer? _save;

  @override
  void dispose() {
    _save?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Row(children: [
      Text('At', style: TextStyle(fontSize: 13.5, color: p.textSecondary)),
      const SizedBox(width: 10),
      SizedBox(
        width: 104,
        child: TextField(
          controller: _ctrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(fontSize: 14),
          decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
          onChanged: (v) {
            final n = int.tryParse(v);
            if (n == null || n < 1) return;
            setState(() => _calls = n);
            _save?.cancel();
            _save = Timer(const Duration(milliseconds: 600), () {
              if (!mounted) return;
              ref.read(vaultProvider.notifier).updateSettings(ref.read(vaultProvider).data.settings.clone()..volumeCallsPerMonth = n);
            });
          },
        ),
      ),
      const SizedBox(width: 10),
      Text('calls/mo:', style: TextStyle(fontSize: 13.5, color: p.textSecondary)),
      const SizedBox(width: 10),
      Flexible(child: Text(formatVolumeCost(widget.perCall * _calls), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.text, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback))),
    ]);
  }
}
