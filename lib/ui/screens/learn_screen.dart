import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/shell.dart';
import '../../core/constants.dart';
import '../../core/learn_content.dart';
import '../../core/util.dart';
import '../../domain/engines/analyzer.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/pf_charts.dart';
import '../widgets/pf_chrome.dart';

const Map<String, String> _kPartLabel = {
  'role': 'Role',
  'context': 'Context',
  'task': 'Task',
  'constraints': 'Constraints',
  'output': 'Output format',
  'examples': 'Examples',
};

const Map<String, String> _kPartHint = {
  'role': 'Who the AI should act as',
  'context': 'Background it cannot know',
  'task': 'The one thing to do',
  'constraints': 'Limits and rules',
  'output': 'The shape of the answer',
  'examples': 'Show what good looks like',
};

/// The line added by the "Add" button for each missing part (the labels the analyzer understands).
const Map<String, String> _kPartCue = {
  'role': 'You are {{an expert in …}}.',
  'context': 'Context: {{background the AI cannot know}}',
  'task': 'Task: {{the one thing to do}}',
  'constraints': 'Constraints: {{limits, e.g. under 150 words; avoid jargon}}',
  'output': 'Output format: {{list / table / steps / JSON}}',
  'examples': 'Example: {{input}} → {{output}}',
};

const Map<String, String> _kScoreLabel = {
  'clarity': 'Clarity',
  'context': 'Context',
  'specificity': 'Specificity',
  'structure': 'Structure',
  'constraints': 'Constraints',
  'output': 'Output',
  'completeness': 'Completeness',
  'ambiguity': 'Low ambiguity',
};

const List<String> _kRanks = ['Newcomer', 'Beginner', 'Apprentice', 'Practitioner', 'Prompt Engineer'];

TextStyle _mono(double size, [Color? color]) => TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: size, height: 1.45, color: color);

Future<void> _copy(BuildContext context, String text, [String done = 'Copied']) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, done);
}

class LearnScreen extends ConsumerStatefulWidget {
  const LearnScreen({super.key});

  @override
  ConsumerState<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends ConsumerState<LearnScreen> {
  int _tab = 0;
  String _labSeed = '';
  int _labNonce = 0;
  final TextEditingController _termSearch = TextEditingController();

  @override
  void dispose() {
    _termSearch.dispose();
    super.dispose();
  }

  Color _levelColor(PfPalette p, String level) => level == 'beginner' ? p.green : (level == 'intermediate' ? p.amber : p.red);

  bool _done(Map<String, bool> progress, Lesson l) => progress['lesson:${l.id}'] == true;

  Future<void> _openLesson(Lesson l) async {
    final seed = await showPfSheet<String>(context, title: l.title, full: true, builder: (_) => _LessonSheet(lesson: l));
    if (seed != null && mounted) openInEditor(context, ref, seedBody: seed, seedTitle: l.practiceTitle);
  }

  void _tryInLab(String text) {
    setState(() {
      _labSeed = text;
      _labNonce++;
      _tab = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final settings = ref.watch(vaultProvider).data.settings;
    final progress = settings.challengeProgress;
    final doneCount = kLessons.where((l) => _done(progress, l)).length;
    final next = kLessons.where((l) => !_done(progress, l)).cast<Lesson?>().firstWhere((_) => true, orElse: () => null);
    final rank = doneCount == 0 ? 0 : (doneCount <= 3 ? 1 : (doneCount <= 7 ? 2 : (doneCount < kLessons.length ? 3 : 4)));
    final solved = kChallenges.where((c) => progress[c.id] == true).length;

    return Scaffold(
      backgroundColor: p.bg,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        const PfPageHeader(title: 'Learn', subtitle: 'Prompt Academy — from your first prompt to prompting like a pro.'),
        // ------------------------------------------------------------ progress card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.amber.withValues(alpha: 0.18), p.surface]),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.amber.withValues(alpha: 0.35)),
          ),
          child: Row(children: [
            PfRing(
              value: doneCount / kLessons.length,
              color: p.amber,
              size: 82,
              stroke: 8,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$doneCount/${kLessons.length}', style: _mono(18, p.text).copyWith(fontWeight: FontWeight.w800)),
                Text('lessons', style: TextStyle(fontSize: 10, color: p.textTertiary)),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PfPill(_kRanks[rank], p.amber, icon: Icons.workspace_premium_outlined),
                const SizedBox(height: 8),
                Text(next == null ? 'You finished every lesson. Keep practising in the Lab.' : 'Up next: ${next.title}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.3)),
                if (next != null) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => _openLesson(next),
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: Text(doneCount == 0 ? 'Start lesson 1' : 'Continue · ${next.minutes} min'),
                  ),
                ],
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        PfTabs<int>(
          value: _tab,
          options: const [MapEntry(0, 'Path'), MapEntry(1, 'Lab'), MapEntry(2, 'Cheats'), MapEntry(3, 'Terms'), MapEntry(4, 'Practice')],
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: 14),
        if (_tab == 0) ..._pathTab(p, progress, doneCount),
        if (_tab == 1) _LabTab(key: const ValueKey('lab'), seed: _labSeed, nonce: _labNonce, onOpenEditor: (t) => openInEditor(context, ref, seedBody: t, seedTitle: 'Lab prompt')),
        if (_tab == 2) ..._cheatTab(p),
        if (_tab == 3) ..._glossaryTab(p),
        if (_tab == 4) ..._practiceTab(p, settings, solved),
      ]),
    );
  }

  // ------------------------------------------------------------------ path

  List<Widget> _pathTab(PfPalette p, Map<String, bool> progress, int doneCount) {
    final out = <Widget>[];
    out.add(Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: PfCard(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          initiallyExpanded: doneCount == 0,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          leading: Icon(Icons.lightbulb_outline, color: p.amber),
          title: const Text('New here? Read this first', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          subtitle: Text('Prompting in 20 seconds', style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
          children: [
            for (final line in kAcademyIntro) Padding(padding: const EdgeInsets.only(bottom: 10), child: Align(alignment: Alignment.centerLeft, child: Text(line, style: TextStyle(fontSize: 14, height: 1.5, color: p.textSecondary)))),
          ],
        ),
      ),
    ));
    for (var m = 0; m < kLessonModules.length; m++) {
      final mod = kLessonModules[m];
      final lessons = [for (var i = 0; i < kLessons.length; i++) if (kLessons[i].module == m) i];
      final done = lessons.where((i) => _done(progress, kLessons[i])).length;
      out.add(Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(11)),
            child: Icon(mod.icon, size: 19, color: p.amber),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m + 1}. ${mod.title}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              Text(mod.subtitle, style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
            ]),
          ),
          Text('$done/${lessons.length}', style: TextStyle(fontWeight: FontWeight.w700, color: done == lessons.length ? p.green : p.textTertiary)),
        ]),
      ));
      for (final i in lessons) {
        final l = kLessons[i];
        final isDone = _done(progress, l);
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PfCard(
            onTap: () => _openLesson(l),
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: (isDone ? p.green : p.surface3).withValues(alpha: isDone ? 0.18 : 1), shape: BoxShape.circle),
                child: isDone ? Icon(Icons.check, size: 20, color: p.green) : Text('${i + 1}', style: _mono(14, p.textSecondary).copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  const SizedBox(height: 2),
                  Text(l.summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textTertiary)),
                  const SizedBox(height: 6),
                  Row(children: [
                    PfPill('${l.minutes} min', p.textSecondary, icon: Icons.schedule),
                    const SizedBox(width: 6),
                    PfPill('quiz + practice', p.blue),
                  ]),
                ]),
              ),
              Icon(Icons.chevron_right, color: p.textTertiary),
            ]),
          ),
        ));
      }
    }
    return out;
  }

  // ------------------------------------------------------------------ cheat sheet

  List<Widget> _cheatTab(PfPalette p) {
    return [
      const SectionTitle('Prompt formulas'),
      for (final f in kFormulas)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PfCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                PfPill(f.name, p.amber),
                const SizedBox(width: 10),
                Expanded(child: Text(f.tagline, style: TextStyle(fontSize: 12.5, color: p.textTertiary))),
              ]),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borderSubtle)),
                child: Text(f.template, style: _mono(12.5, p.textSecondary)),
              ),
              const SizedBox(height: 6),
              Row(children: [
                TextButton.icon(onPressed: () => _copy(context, f.template), icon: const Icon(Icons.copy, size: 16), label: const Text('Copy')),
                TextButton.icon(onPressed: () => _tryInLab(f.template), icon: const Icon(Icons.science_outlined, size: 16), label: const Text('Try in Lab')),
              ]),
            ]),
          ),
        ),
      const SectionTitle('Before → after'),
      for (final f in kFixGallery)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PfCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _beforeAfter(p, 'WEAK', f.before, p.red),
              const SizedBox(height: 8),
              _beforeAfter(p, 'STRONG', f.after, p.green),
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.lightbulb_outline, size: 15, color: p.amber),
                const SizedBox(width: 6),
                Expanded(child: Text(f.lesson, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.textSecondary))),
                IconButton(tooltip: 'Copy the strong version', visualDensity: VisualDensity.compact, icon: const Icon(Icons.copy, size: 17), onPressed: () => _copy(context, f.after)),
              ]),
            ]),
          ),
        ),
      const SectionTitle('Swap vague words'),
      PfCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(children: [
          for (final s in kWordSwaps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 104, child: Text(s.key, style: TextStyle(fontWeight: FontWeight.w700, color: p.red, decoration: TextDecoration.lineThrough, decorationColor: p.red.withValues(alpha: 0.5)))),
                Icon(Icons.arrow_forward, size: 15, color: p.textTertiary),
                const SizedBox(width: 8),
                Expanded(child: Text(s.value, style: TextStyle(color: p.text, height: 1.35))),
              ]),
            ),
        ]),
      ),
      const SectionTitle('Before you press send'),
      PfCard(
        child: Column(children: [
          for (final q in const [
            'Could a smart stranger do this from my message alone?',
            'Did I say who the answer is for?',
            'Did I say what the answer should look like?',
            'Are there numbers instead of vague words?',
            'Did I give one example if the style matters?',
            'Do I know how I will check the answer?',
          ])
            Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [Icon(Icons.check_box_outline_blank, size: 19, color: p.amber), const SizedBox(width: 10), Expanded(child: Text(q, style: const TextStyle(height: 1.35)))])),
        ]),
      ),
    ];
  }

  Widget _beforeAfter(PfPalette p, String label, String text, Color c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: c.withValues(alpha: 0.3))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.0, color: c)),
        const SizedBox(height: 5),
        Text(text, style: _mono(12.5, p.text)),
      ]),
    );
  }

  // ------------------------------------------------------------------ glossary

  List<Widget> _glossaryTab(PfPalette p) {
    final q = _termSearch.text.trim().toLowerCase();
    final terms = [for (final t in kGlossary) if (q.isEmpty || t.term.toLowerCase().contains(q) || t.meaning.toLowerCase().contains(q)) t];
    return [
      TextField(controller: _termSearch, onChanged: (_) => setState(() {}), decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search ${kGlossary.length} terms…')),
      const SizedBox(height: 12),
      if (terms.isEmpty) const EmptyState(icon: Icons.search_off, title: 'No matching term', body: 'Try another word.'),
      for (final t in terms)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PfCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.term, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: p.amber)),
              const SizedBox(height: 4),
              Text(t.meaning, style: TextStyle(fontSize: 13.5, height: 1.45, color: p.textSecondary)),
            ]),
          ),
        ),
    ];
  }

  // ------------------------------------------------------------------ practice (challenges + tips)

  List<Widget> _practiceTab(PfPalette p, VaultSettings settings, int solved) {
    final progress = settings.challengeProgress;
    final attempts = settings.challengeAttempts;
    return [
      Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('CHALLENGES · $solved of ${kChallenges.length} done', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: p.textTertiary))),
      for (final c in kChallenges)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PfCard(
            onTap: () => showPfSheet<void>(context, title: c.title, full: true, builder: (_) => _ChallengeSheet(challenge: c)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  StatusBadge(c.level.toUpperCase(), _levelColor(p, c.level)),
                  const SizedBox(height: 6),
                  Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Text(c.task, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                  if (attempts[c.id] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Last attempt: ${attempts[c.id]!.score}/100 · ${Utils.timeAgo(attempts[c.id]!.attemptedAt)}', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                    ),
                ]),
              ),
              Icon(progress[c.id] == true ? Icons.check_circle : Icons.chevron_right, color: progress[c.id] == true ? p.green : p.textTertiary),
            ]),
          ),
        ),
      const SizedBox(height: 14),
      PfCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PfCardLabel('Quick tips'),
          for (var i = 0; i < kLearnTips.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 32, child: Text((i + 1).toString().padLeft(2, '0'), style: TextStyle(color: p.amber, fontWeight: FontWeight.w800, fontSize: 13, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback))),
                Expanded(child: Text(kLearnTips[i], style: TextStyle(color: p.text, height: 1.45, fontSize: 14.5))),
              ]),
            ),
        ]),
      ),
    ];
  }
}

// ====================================================================== Prompt Lab

class _LabTab extends StatefulWidget {
  final String seed;
  final int nonce;
  final void Function(String text) onOpenEditor;
  const _LabTab({super.key, required this.seed, required this.nonce, required this.onOpenEditor});

  @override
  State<_LabTab> createState() => _LabTabState();
}

class _LabTabState extends State<_LabTab> {
  late final TextEditingController _c = TextEditingController(text: widget.seed);

  @override
  void didUpdateWidget(covariant _LabTab old) {
    super.didUpdateWidget(old);
    if (old.nonce != widget.nonce) {
      _c.text = widget.seed;
      _c.selection = TextSelection.collapsed(offset: _c.text.length);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _add(String key) {
    final cue = _kPartCue[key]!;
    final t = _c.text.trimRight();
    setState(() {
      _c.text = key == 'role' ? (t.isEmpty ? cue : '$cue\n$t') : (t.isEmpty ? cue : '$t\n$cue');
      _c.selection = TextSelection.collapsed(offset: _c.text.length);
    });
  }

  String _verdict(int s) => s >= 80 ? 'Excellent' : (s >= 65 ? 'Strong' : (s >= 50 ? 'Solid' : (s >= 35 ? 'Getting there' : 'Needs work')));

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final text = _c.text;
    final empty = text.trim().isEmpty;
    final r = empty ? null : Analyzer.analyze(text);
    final scoreColor = r == null ? p.textTertiary : (r.overall >= 75 ? p.green : (r.overall >= 50 ? p.amber : p.red));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Type or paste any prompt. The score and checklist update as you write, so you can see what is missing and fix it.', style: TextStyle(fontSize: 13.5, height: 1.45, color: p.textSecondary)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in kFormulas.take(4)) ActionChip(visualDensity: VisualDensity.compact, label: Text(f.name), onPressed: () => setState(() => _c.text = f.template)),
        ActionChip(visualDensity: VisualDensity.compact, avatar: const Icon(Icons.clear, size: 16), label: const Text('Clear'), onPressed: () => setState(() => _c.clear())),
      ]),
      const SizedBox(height: 12),
      TextField(
        controller: _c,
        minLines: 7,
        maxLines: 16,
        onChanged: (_) => setState(() {}),
        style: _mono(13),
        decoration: const InputDecoration(hintText: 'Write a prompt here…'),
      ),
      const SizedBox(height: 14),
      PfPanel(
        child: Row(children: [
          PfRing(
            value: (r?.overall ?? 0) / 100,
            color: scoreColor,
            size: 76,
            stroke: 8,
            child: Text(r == null ? '–' : '${r.overall}', style: _mono(22, p.text).copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r == null ? 'Start typing' : _verdict(r.overall), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(r == null ? 'Your live score appears here.' : '${r.wordCount} words · ${r.has.entries.where((e) => _kPartLabel.containsKey(e.key) && e.value).length} of 6 parts found', style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      PfPanel(
        title: 'The 6 parts',
        child: Column(children: [
          for (final k in _kPartLabel.keys)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Icon(r?.has[k] == true ? Icons.check_circle : Icons.radio_button_unchecked, size: 20, color: r?.has[k] == true ? p.green : p.textTertiary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_kPartLabel[k]!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    Text(_kPartHint[k]!, style: TextStyle(fontSize: 12, color: p.textTertiary)),
                  ]),
                ),
                if (r?.has[k] != true) TextButton(onPressed: () => _add(k), style: TextButton.styleFrom(visualDensity: VisualDensity.compact), child: const Text('+ Add')),
              ]),
            ),
          const SizedBox(height: 4),
          Text('The checker looks for labels like “Task:” and “Output format:”. A prompt can be good without labels, but labels make every part easy to see and fix.', style: TextStyle(fontSize: 11.5, height: 1.4, color: p.textTertiary)),
        ]),
      ),
      if (r != null) ...[
        const SizedBox(height: 12),
        PfPanel(
          title: 'Score breakdown',
          child: Column(children: [
            for (final e in _kScoreLabel.entries)
              if (r.scores[e.key] != null) PfHBar(label: e.value, fraction: r.scores[e.key]! / 100, valueText: '${r.scores[e.key]}', color: r.scores[e.key]! >= 70 ? p.green : (r.scores[e.key]! >= 45 ? p.amber : p.red), labelWidth: 100),
          ]),
        ),
        if (r.issues.isNotEmpty) ...[
          const SizedBox(height: 12),
          PfPanel(
            title: 'What to fix',
            child: Column(children: [
              for (final i in r.issues)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(i.level == 'error' ? Icons.error_outline : (i.level == 'warn' ? Icons.warning_amber_rounded : Icons.check_circle_outline), size: 18, color: i.level == 'error' ? p.red : (i.level == 'warn' ? p.amber : p.green)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(i.msg, style: TextStyle(fontSize: 13.5, height: 1.4, color: p.textSecondary))),
                  ]),
                ),
            ]),
          ),
        ],
      ],
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: empty ? null : () => _copy(context, text), icon: const Icon(Icons.copy, size: 17), label: const Text('Copy'))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton.icon(onPressed: empty ? null : () => widget.onOpenEditor(text), icon: const Icon(Icons.edit_outlined, size: 17), label: const Text('Open in editor'))),
      ]),
    ]);
  }
}

// ====================================================================== lesson sheet

class _LessonSheet extends ConsumerStatefulWidget {
  final Lesson lesson;
  const _LessonSheet({required this.lesson});

  @override
  ConsumerState<_LessonSheet> createState() => _LessonSheetState();
}

class _LessonSheetState extends ConsumerState<_LessonSheet> {
  late final List<int?> _picked = List<int?>.filled(widget.lesson.quiz.length, null);
  late final TextEditingController _practice = TextEditingController(text: widget.lesson.practiceStarter);

  @override
  void dispose() {
    _practice.dispose();
    super.dispose();
  }

  Future<void> _setDone(bool done) async {
    final vn = ref.read(vaultProvider.notifier);
    final s = ref.read(vaultProvider).data.settings.clone();
    s.challengeProgress['lesson:${widget.lesson.id}'] = done;
    await vn.updateSettings(s);
    if (!mounted) return;
    if (done) {
      toast(context, 'Lesson complete');
      Navigator.of(context).pop();
    }
  }

  Widget _block(PfPalette p, LessonBlock b) {
    switch (b.kind) {
      case LessonBlockKind.paragraph:
        return Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(b.text, style: TextStyle(fontSize: 15, height: 1.6, color: p.text)));
      case LessonBlockKind.heading:
        return Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text(b.text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)));
      case LessonBlockKind.tip:
        return _callout(p, Icons.lightbulb_outline, p.amber, b.text);
      case LessonBlockKind.warning:
        return _callout(p, Icons.warning_amber_rounded, p.red, b.text);
      case LessonBlockKind.bullets:
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final i in b.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 8, right: 10), child: Container(width: 6, height: 6, decoration: BoxDecoration(color: p.amber, shape: BoxShape.circle))),
                  Expanded(child: Text(i, style: TextStyle(fontSize: 14.5, height: 1.5, color: p.text))),
                ]),
              ),
          ]),
        );
      case LessonBlockKind.steps:
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(children: [
            for (var i = 0; i < b.items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.16), shape: BoxShape.circle), child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.amber))),
                  const SizedBox(width: 10),
                  Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(b.items[i], style: TextStyle(fontSize: 14.5, height: 1.5, color: p.text)))),
                ]),
              ),
          ]),
        );
      case LessonBlockKind.compare:
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _exampleBox(p, 'WEAK', b.bad, p.red),
            const SizedBox(height: 8),
            _exampleBox(p, 'STRONG', b.good, p.green),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.arrow_right_alt, size: 20, color: p.amber),
              const SizedBox(width: 4),
              Expanded(child: Text(b.why, style: TextStyle(fontSize: 13.5, height: 1.5, color: p.textSecondary))),
            ]),
          ]),
        );
      case LessonBlockKind.template:
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.why.toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.0, color: p.textTertiary)),
              const SizedBox(height: 8),
              Text(b.text, style: _mono(13, p.text)),
              const SizedBox(height: 4),
              Row(children: [
                TextButton.icon(onPressed: () => _copy(context, b.text), icon: const Icon(Icons.copy, size: 16), label: const Text('Copy')),
                TextButton.icon(onPressed: () => Navigator.of(context).pop(b.text), icon: const Icon(Icons.edit_outlined, size: 16), label: const Text('Use in editor')),
              ]),
            ]),
          ),
        );
    }
  }

  Widget _callout(PfPalette p, IconData icon, Color c, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withValues(alpha: 0.35))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 19, color: c),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 14, height: 1.5, color: p.text))),
        ]),
      ),
    );
  }

  Widget _exampleBox(PfPalette p, String label, String text, Color c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withValues(alpha: 0.32))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.0, color: c)),
          const Spacer(),
          if (label == 'STRONG') InkWell(onTap: () => _copy(context, text), child: Icon(Icons.copy, size: 16, color: p.textTertiary)),
        ]),
        const SizedBox(height: 6),
        Text(text, style: _mono(13, p.text)),
      ]),
    );
  }

  Widget _quiz(PfPalette p) {
    final qs = widget.lesson.quiz;
    final answered = _picked.where((x) => x != null).length;
    final correct = [for (var i = 0; i < qs.length; i++) if (_picked[i] == qs[i].answer) i].length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var qi = 0; qi < qs.length; qi++)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${qi + 1}. ${qs[qi].question}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.4)),
            const SizedBox(height: 8),
            for (var oi = 0; oi < qs[qi].options.length; oi++) _option(p, qi, oi),
            if (_picked[qi] != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(_picked[qi] == qs[qi].answer ? 'Correct. ${qs[qi].why}' : 'Not quite. ${qs[qi].why}', style: TextStyle(fontSize: 13, height: 1.45, color: _picked[qi] == qs[qi].answer ? p.green : p.amber)),
              ),
          ]),
        ),
      if (answered == qs.length)
        PfPill('$correct of ${qs.length} correct', correct == qs.length ? p.green : p.amber, icon: correct == qs.length ? Icons.emoji_events_outlined : Icons.refresh),
    ]);
  }

  Widget _option(PfPalette p, int qi, int oi) {
    final q = widget.lesson.quiz[qi];
    final picked = _picked[qi];
    final isPicked = picked == oi;
    final isRight = q.answer == oi;
    Color border = p.border;
    Color fill = p.surface;
    if (picked != null) {
      if (isRight) {
        border = p.green;
        fill = p.green.withValues(alpha: 0.1);
      } else if (isPicked) {
        border = p.red;
        fill = p.red.withValues(alpha: 0.1);
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: picked == null ? () => setState(() => _picked[qi] = oi) : null,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
            child: Row(children: [
              Expanded(child: Text(q.options[oi], style: const TextStyle(fontSize: 14, height: 1.35))),
              if (picked != null && isRight) Icon(Icons.check_circle, size: 18, color: p.green),
              if (picked != null && isPicked && !isRight) Icon(Icons.cancel, size: 18, color: p.red),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _practiceArea(PfPalette p) {
    final l = widget.lesson;
    final text = _practice.text;
    final r = Analyzer.analyze(text);
    final reached = l.practiceGoals.every((g) => r.has[g] == true);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l.practiceTitle, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
      const SizedBox(height: 4),
      Text(l.practiceBrief, style: TextStyle(fontSize: 13.5, height: 1.5, color: p.textSecondary)),
      const SizedBox(height: 10),
      TextField(controller: _practice, minLines: 5, maxLines: 12, onChanged: (_) => setState(() {}), style: _mono(13), decoration: const InputDecoration(hintText: 'Write your version here…')),
      const SizedBox(height: 10),
      Row(children: [
        PfRing(value: r.overall / 100, color: r.overall >= 75 ? p.green : (r.overall >= 50 ? p.amber : p.red), size: 54, stroke: 6, child: Text('${r.overall}', style: _mono(15, p.text).copyWith(fontWeight: FontWeight.w800))),
        const SizedBox(width: 14),
        Expanded(
          child: Wrap(spacing: 10, runSpacing: 6, children: [
            for (final g in l.practiceGoals)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(r.has[g] == true ? Icons.check_circle : Icons.radio_button_unchecked, size: 17, color: r.has[g] == true ? p.green : p.textTertiary),
                const SizedBox(width: 4),
                Text(_kPartLabel[g] ?? g, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: r.has[g] == true ? p.text : p.textTertiary)),
              ]),
          ]),
        ),
      ]),
      if (reached)
        Padding(padding: const EdgeInsets.only(top: 10), child: _callout(p, Icons.celebration_outlined, p.green, 'Goal reached. Nice work — you can open it in the editor or mark the lesson complete.')),
      const SizedBox(height: 4),
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => Navigator.of(context).pop(_practice.text), icon: const Icon(Icons.edit_outlined, size: 17), label: const Text('Open in editor'))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final l = widget.lesson;
    final done = ref.watch(vaultProvider).data.settings.challengeProgress['lesson:${l.id}'] == true;
    final mod = kLessonModules[l.module];
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
      Wrap(spacing: 8, runSpacing: 6, children: [
        PfPill(mod.title, p.amber, icon: mod.icon),
        PfPill('${l.minutes} min', p.textSecondary, icon: Icons.schedule),
        if (done) PfPill('Completed', p.green, icon: Icons.check),
      ]),
      const SizedBox(height: 14),
      for (final b in l.blocks) _block(p, b),
      const SizedBox(height: 6),
      Divider(color: p.borderSubtle),
      const SectionTitle('Quick check'),
      _quiz(p),
      Divider(color: p.borderSubtle),
      const SectionTitle('Practice'),
      _practiceArea(p),
      const SizedBox(height: 18),
      if (!done)
        FilledButton.icon(onPressed: () => _setDone(true), icon: const Icon(Icons.check), label: const Text('Mark lesson complete'))
      else
        OutlinedButton.icon(onPressed: () => _setDone(false), icon: const Icon(Icons.undo, size: 18), label: const Text('Completed — tap to undo')),
    ]);
  }
}

// ====================================================================== challenges (unchanged)

class _ChallengeSheet extends ConsumerStatefulWidget {
  final Challenge challenge;
  const _ChallengeSheet({required this.challenge});

  @override
  ConsumerState<_ChallengeSheet> createState() => _ChallengeSheetState();
}

class _ChallengeSheetState extends ConsumerState<_ChallengeSheet> {
  late final _answer = TextEditingController(text: ref.read(vaultProvider).data.settings.challengeAttempts[widget.challenge.id]?.answer ?? '');
  late int? _score = ref.read(vaultProvider).data.settings.challengeAttempts[widget.challenge.id]?.score;
  late bool _solved = ref.read(vaultProvider).data.settings.challengeAttempts[widget.challenge.id]?.solved ?? false;

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  /// Same rule as the original app: keyword coverage >= 40% and longer than the original prompt.
  Future<void> _check() async {
    final c = widget.challenge;
    final text = _answer.text;
    final lower = text.toLowerCase();
    final hits = c.checkKeywords.where(lower.contains).length;
    final score = ((hits / c.checkKeywords.length) * 100).round();
    final solved = score >= 40 && text.trim().length > c.prompt.length;
    setState(() {
      _score = score;
      _solved = solved;
    });
    // Every attempt is remembered (answer + score), exactly like the original. A solved mark is never taken back.
    final vn = ref.read(vaultProvider.notifier);
    final s = ref.read(vaultProvider).data.settings.clone();
    s.challengeAttempts[c.id] = ChallengeAttempt(solved: solved, score: score, answer: text, attemptedAt: Utils.nowMs());
    if (solved) s.challengeProgress[c.id] = true;
    await vn.updateSettings(s);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final c = widget.challenge;
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
      Text(c.task, style: TextStyle(color: p.textSecondary, height: 1.45)),
      const SectionTitle('Original prompt'),
      PfCard(child: Text(c.prompt, style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, color: p.textTertiary))),
      const SizedBox(height: 12),
      TextField(controller: _answer, minLines: 5, maxLines: 10, decoration: const InputDecoration(labelText: 'Your rewrite', alignLabelWithHint: true)),
      const SizedBox(height: 12),
      FilledButton(onPressed: _check, child: const Text('Check my answer')),
      if (_score != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: PfCard(
            color: (_solved ? p.green : p.amber).withOpacity(0.1),
            child: Text(
              'Local score: $_score/100 — ${_solved ? 'nice work, this hits the key elements.' : 'getting there — look for: ${c.checkKeywords.take(3).join(', ')}'}',
              style: TextStyle(color: _solved ? p.green : p.amber),
            ),
          ),
        ),
    ]);
  }
}
