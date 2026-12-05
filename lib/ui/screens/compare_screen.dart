import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/shell.dart';
import '../../core/constants.dart';
import '../../core/util.dart';
import '../../domain/engines/analyzer.dart';
import '../../domain/engines/readability.dart';
import '../../domain/engines/token_estimator.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../external_diff.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/diff_view.dart';
import '../widgets/pf_chrome.dart';

/// Prompts picked for comparison. The Library's "Compare" bulk action fills this and opens the Compare screen.
final compareSelectionProvider = StateProvider<List<String>>((ref) => const []);

/// Most prompts that can be compared at once (one colour each).
const int kMaxCompare = 6;

const List<(String, String)> _dims = [
  ('clarity', 'Clarity'),
  ('context', 'Context'),
  ('specificity', 'Specificity'),
  ('structure', 'Structure'),
  ('constraints', 'Constraints'),
  ('output', 'Output definition'),
];

const List<String> _radarLabels = ['Clarity', 'Context', 'Specific', 'Structure', 'Limits', 'Output'];

const List<(String, String)> _checks = [
  ('role', 'Role'),
  ('context', 'Context'),
  ('task', 'Task'),
  ('constraints', 'Constraints'),
  ('output', 'Output format'),
  ('examples', 'Examples'),
];

/// Compare two or more prompts: a verdict, why it wins, a radar of the Analyzer scores, a structure checklist,
/// side-by-side metrics and a word-level diff for any pair.
class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key});

  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  final _search = TextEditingController();
  String _q = '';
  String _filter = 'all'; // all | fav | pinned | strong | weak
  String _sort = 'recent'; // recent | score | low | title | long
  bool _showAll = false;
  bool? _pickerOpen; // null = automatic (open until two are picked)
  String? _pairA;
  String? _pairB;
  final Map<String, AnalysisResult> _cache = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AnalysisResult _analysis(Prompt x, String profile) {
    final key = '${x.id}|${x.updatedAt}|$profile';
    if (_cache.length > 400) _cache.clear();
    return _cache.putIfAbsent(key, () => Analyzer.analyze(x.body, profileId: profile));
  }

  void _set(List<String> ids) => ref.read(compareSelectionProvider.notifier).state = ids;

  void _toggle(String id) {
    final cur = ref.read(compareSelectionProvider);
    if (cur.contains(id)) {
      _set(cur.where((x) => x != id).toList());
    } else if (cur.length >= kMaxCompare) {
      toast(context, 'You can compare up to $kMaxCompare prompts at once.');
    } else {
      _set([...cur, id]);
    }
  }

  static Color _color(PfPalette p, int i) => [p.amber, p.blue, p.green, p.violet, p.red, const Color(0xFF4FC3D9)][i % 6];

  List<Prompt> _pool(List<Prompt> all, String profile) {
    final q = _q.trim().toLowerCase();
    var out = all.where((x) {
      if (_filter == 'fav' && !x.favorite) return false;
      if (_filter == 'pinned' && !x.pinned) return false;
      if (q.isEmpty) return true;
      return x.title.toLowerCase().contains(q) || x.body.toLowerCase().contains(q) || x.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
    if (_filter == 'strong') out = out.where((x) => _analysis(x, profile).overall >= 75).toList();
    if (_filter == 'weak') out = out.where((x) => _analysis(x, profile).overall < 50).toList();
    switch (_sort) {
      case 'score':
        out.sort((a, b) => _analysis(b, profile).overall.compareTo(_analysis(a, profile).overall));
        break;
      case 'low':
        out.sort((a, b) => _analysis(a, profile).overall.compareTo(_analysis(b, profile).overall));
        break;
      case 'title':
        out.sort((a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()));
        break;
      case 'long':
        out.sort((a, b) => b.body.length.compareTo(a.body.length));
        break;
      default:
        out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final d = ref.watch(vaultProvider).data;
    final selIds = ref.watch(compareSelectionProvider);
    final profile = d.settings.scoringProfile;
    // Drop ids that no longer resolve (deleted elsewhere) so stale selections never linger.
    final selected = [for (final id in selIds) if (d.prompts[id] != null) d.prompts[id]!];
    final all = d.prompts.values.where((x) => !x.archived).toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final pool = _pool(all, profile);
    final limit = _showAll ? 60 : 6;
    final picker = pool.take(limit).toList();
    final pickerOpen = _pickerOpen ?? selected.length < 2;

    return Scaffold(
      backgroundColor: p.bg,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        PfPageHeader(
          title: 'Compare Prompts',
          subtitle: 'Pick two or more prompts to see which is stronger and exactly how they differ.',
          actions: [
            PfBtn(label: 'Diff pasted text', icon: Icons.content_paste_go_outlined, onPressed: () => showExternalDiff(context, ref, initialPromptId: selected.isEmpty ? null : selected.first.id)),
            if (selected.length == 2) PfBtn(label: 'Swap', icon: Icons.swap_horiz, onPressed: () => _set([selected[1].id, selected[0].id, ...selIds.skip(2)])),
            if (selected.isNotEmpty) PfBtn(label: 'Clear', onPressed: () => _set(const [])),
          ],
        ),
        if (selected.isNotEmpty) ...[
          _tray(p, selected, profile),
          const SizedBox(height: 14),
        ],
        _picker(p, picker, pool.length, all, selIds, profile, pickerOpen, selected.length),
        const SizedBox(height: 16),
        if (selected.length == 1)
          const EmptyState(icon: Icons.compare_arrows, title: 'Pick one more prompt', body: 'Select at least one more prompt above to start comparing.')
        else if (selected.length >= 2)
          ..._results(context, selected, profile, d.settings.selectedModel, d.settings.customModels),
      ]),
    );
  }

  // ---- selected prompts

  Widget _tray(PfPalette p, List<Prompt> selected, String profile) {
    return SizedBox(
      height: 46,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (var i = 0; i < selected.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
              decoration: BoxDecoration(color: _color(p, i).withValues(alpha: 0.13), borderRadius: BorderRadius.circular(23), border: Border.all(color: _color(p, i).withValues(alpha: 0.6))),
              child: Row(children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: _color(p, i), shape: BoxShape.circle)),
                const SizedBox(width: 8),
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: Text(selected[i].displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                const SizedBox(width: 8),
                Text('${_analysis(selected[i], profile).overall}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: scoreColor(context, _analysis(selected[i], profile).overall))),
                IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 17), onPressed: () => _toggle(selected[i].id)),
              ]),
            ),
          ),
      ]),
    );
  }

  // ---- picker

  Widget _filterChip(PfPalette p, String id, String label, IconData icon) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: PfChip(label: label, icon: icon, color: p.amber, selected: _filter == id, onTap: () => setState(() {
              _filter = id;
              _showAll = false;
            })),
      );

  Widget _picker(PfPalette p, List<Prompt> picker, int matches, List<Prompt> all, List<String> selIds, String profile, bool open, int selectedCount) {
    final total = all.length;
    if (!open) {
      return PfCard(
        onTap: () => setState(() => _pickerOpen = true),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Icon(Icons.checklist_rounded, size: 20, color: p.amber),
          const SizedBox(width: 10),
          Expanded(child: Text('$selectedCount of $kMaxCompare prompts selected', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
          Text('Change', style: TextStyle(color: p.amber, fontWeight: FontWeight.w700, fontSize: 13)),
          Icon(Icons.expand_more, color: p.amber),
        ]),
      );
    }
    final best = [...all]..sort((a, b) => _analysis(b, profile).overall.compareTo(_analysis(a, profile).overall));
    return PfCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Choose prompts · $selectedCount/$kMaxCompare', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.textSecondary))),
          if (selectedCount >= 2) TextButton(onPressed: () => setState(() => _pickerOpen = false), child: const Text('Done')),
        ]),
        if (total >= 2)
          SizedBox(
            height: 38,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              Padding(padding: const EdgeInsets.only(right: 8), child: PfChip(label: 'Best 2 by score', icon: Icons.emoji_events_outlined, color: p.green, onTap: () => _set([best[0].id, best[1].id]))),
              Padding(padding: const EdgeInsets.only(right: 8), child: PfChip(label: 'Latest 2', icon: Icons.schedule, color: p.blue, onTap: () => _set([all[0].id, all[1].id]))),
              if (total >= 3) Padding(padding: const EdgeInsets.only(right: 8), child: PfChip(label: 'Top 3', icon: Icons.leaderboard_outlined, color: p.violet, onTap: () => _set([best[0].id, best[1].id, best[2].id]))),
            ]),
          ),
        const SizedBox(height: 10),
        SearchField(controller: _search, hint: 'Search your prompts to compare…', onChanged: (v) => setState(() {
              _q = v;
              _showAll = false;
            })),
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            _filterChip(p, 'all', 'All', Icons.apps_rounded),
            _filterChip(p, 'fav', 'Favorites', Icons.star_outline),
            _filterChip(p, 'pinned', 'Pinned', Icons.push_pin_outlined),
            _filterChip(p, 'strong', 'Strong 75+', Icons.trending_up),
            _filterChip(p, 'weak', 'Needs work <50', Icons.trending_down),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Text('Sort', style: TextStyle(color: p.textTertiary, fontSize: 13)),
          const SizedBox(width: 10),
          Expanded(
            child: PfSelect<String>(
              value: _sort,
              options: const [
                MapEntry('recent', 'Recently edited'),
                MapEntry('score', 'Highest score'),
                MapEntry('low', 'Lowest score'),
                MapEntry('title', 'Title A–Z'),
                MapEntry('long', 'Longest first'),
              ],
              onChanged: (v) => setState(() => _sort = v),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        if (picker.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Center(child: Text(total == 0 ? 'No saved prompts yet — write and save one in the Editor first.' : 'No matches. Try different words or another filter.', textAlign: TextAlign.center, style: TextStyle(color: p.textTertiary))),
          )
        else
          for (final x in picker)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _toggle(x.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 1), child: Icon(selIds.contains(x.id) ? Icons.check_box : Icons.check_box_outline_blank, size: 22, color: selIds.contains(x.id) ? p.amber : p.textTertiary)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: Text(x.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
                        if (x.pinned) Padding(padding: const EdgeInsets.only(left: 5), child: Icon(Icons.push_pin, size: 12, color: p.textTertiary)),
                        if (x.favorite) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.star, size: 13, color: p.amber)),
                      ]),
                      if (x.body.trim().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(Utils.truncate(x.body.replaceAll(RegExp(r'\s+'), ' ').trim(), 90), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textSecondary, fontSize: 12))),
                      Padding(padding: const EdgeInsets.only(top: 2), child: Text('${categoryById(x.category).label} · ${Utils.countWords(x.body)} words · ${Utils.timeAgo(x.updatedAt)}', style: TextStyle(color: p.textTertiary, fontSize: 11.5))),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Builder(builder: (context) {
                    final s = _analysis(x, profile).overall;
                    final c = scoreColor(context, s);
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                      child: Text('$s', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: c)),
                    );
                  }),
                ]),
              ),
            ),
        if (matches > picker.length)
          TextButton(onPressed: () => setState(() => _showAll = true), child: Text('Show ${matches - picker.length > 54 ? 'more' : '${matches - picker.length} more'}'))
        else if (_showAll && matches > 6)
          TextButton(onPressed: () => setState(() => _showAll = false), child: const Text('Show fewer')),
      ]),
    );
  }

  // ---- insights

  /// Plain-language reasons for the result, from the Analyzer scores and the structure checklist.
  List<String> _why(List<Prompt> prompts, List<AnalysisResult> a, int best, int second) {
    final out = <String>[];
    final lead = <(int, String)>[];
    final behind = <(int, String)>[];
    for (final dim in _dims) {
      final diff = (a[best].scores[dim.$1] ?? 0) - (a[second].scores[dim.$1] ?? 0);
      if (diff >= 8) lead.add((diff, dim.$2));
      if (diff <= -8) behind.add((-diff, dim.$2));
    }
    lead.sort((x, y) => y.$1.compareTo(x.$1));
    behind.sort((x, y) => y.$1.compareTo(x.$1));
    final bt = prompts[best].displayTitle;
    final st = prompts[second].displayTitle;
    if (lead.isNotEmpty) out.add('“$bt” leads on ${lead.take(3).map((e) => '${e.$2} (+${e.$1})').join(', ')}.');
    if (behind.isNotEmpty) out.add('“$st” is stronger on ${behind.take(3).map((e) => '${e.$2} (+${e.$1})').join(', ')}, so borrow from it.');
    final gains = [for (final c in _checks) if ((a[best].has[c.$1] ?? false) && !(a[second].has[c.$1] ?? false)) c.$2.toLowerCase()];
    final misses = [for (final c in _checks) if (!(a[best].has[c.$1] ?? false) && (a[second].has[c.$1] ?? false)) c.$2.toLowerCase()];
    if (gains.isNotEmpty) out.add('“$bt” includes ${gains.join(', ')}; “$st” does not.');
    if (misses.isNotEmpty) out.add('Add ${misses.join(', ')} to “$bt” to match “$st”.');
    if (a[best].issues.length < a[second].issues.length) out.add('Fewer open issues: ${a[best].issues.length} vs ${a[second].issues.length}.');
    if (out.isEmpty) out.add('Both prompts are built in a very similar way, so the difference is mostly wording.');
    return out;
  }

  String _report(List<Prompt> prompts, List<AnalysisResult> a, int best, bool tie, String profile) {
    final b = StringBuffer()
      ..writeln('# Prompt comparison')
      ..writeln()
      ..writeln('Scoring profile: $profile')
      ..writeln()
      ..writeln('| Prompt | Overall | ${_dims.map((e) => e.$2).join(' | ')} |')
      ..writeln('|---|---|${_dims.map((_) => '---').join('|')}|');
    for (var i = 0; i < prompts.length; i++) {
      b.writeln('| ${prompts[i].displayTitle.replaceAll('|', '/')} | ${a[i].overall} | ${_dims.map((e) => a[i].scores[e.$1] ?? 0).join(' | ')} |');
    }
    b
      ..writeln()
      ..writeln(tie ? 'Result: too close to call.' : 'Strongest: ${prompts[best].displayTitle} (${a[best].overall}).');
    return b.toString();
  }

  // ---- results

  List<Widget> _results(BuildContext context, List<Prompt> prompts, String profile, String modelId, List<CustomModel> custom) {
    final p = context.pf;
    final analyses = [for (final x in prompts) _analysis(x, profile)];
    final order = List.generate(prompts.length, (i) => i)..sort((a, b) => analyses[b].overall.compareTo(analyses[a].overall));
    final best = order.first;
    final second = order[1];
    final tie = analyses[best].overall == analyses[second].overall;
    final bestColor = _color(p, best);

    // who wins each dimension (only when there is a single leader)
    final dimWinner = <String, int>{};
    for (final dim in _dims) {
      var top = -1, topV = -1;
      var unique = true;
      for (var i = 0; i < analyses.length; i++) {
        final v = analyses[i].scores[dim.$1] ?? 0;
        if (v > topV) {
          top = i;
          topV = v;
          unique = true;
        } else if (v == topV) {
          unique = false;
        }
      }
      if (unique && top >= 0) dimWinner[dim.$1] = top;
    }

    // pair for the diff
    final ids = [for (final x in prompts) x.id];
    if (_pairA == null || !ids.contains(_pairA)) _pairA = ids[0];
    if (_pairB == null || !ids.contains(_pairB) || _pairB == _pairA) _pairB = ids.firstWhere((x) => x != _pairA);
    final pa = prompts[ids.indexOf(_pairA!)];
    final pb = prompts[ids.indexOf(_pairB!)];

    final readability = [for (final x in prompts) ReadabilityEngine.analyze(x.body)];
    final estimates = [for (final x in prompts) TokenEstimator.estimateCost(x.body, modelId, custom)];
    final why = _why(prompts, analyses, best, second);

    Widget numberDot(int i) => Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: _color(p, i), shape: BoxShape.circle),
          child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF111111))),
        );

    Widget tableRow(String label, List<String> cells, {int? highlight}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            SizedBox(width: 96, child: Text(label, style: TextStyle(fontSize: 12.5, color: p.textTertiary))),
            for (var i = 0; i < cells.length; i++)
              Expanded(
                child: Text(cells[i], textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: highlight == i ? FontWeight.w800 : FontWeight.w500, color: highlight == i ? _color(p, i) : p.text, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
              ),
          ]),
        );

    int? lowest(List<num> v) {
      if (v.length < 2) return null;
      var m = 0;
      for (var i = 1; i < v.length; i++) {
        if (v[i] < v[m]) m = i;
      }
      return v.where((x) => x == v[m]).length > 1 ? null : m;
    }

    int? highest(List<num> v) {
      if (v.length < 2) return null;
      var m = 0;
      for (var i = 1; i < v.length; i++) {
        if (v[i] > v[m]) m = i;
      }
      return v.where((x) => x == v[m]).length > 1 ? null : m;
    }

    final words = [for (final x in prompts) Utils.countWords(x.body)];
    final toks = [for (final e in estimates) e.promptTokens];
    final costs = [for (final e in estimates) e.cost];
    final issues = [for (final a in analyses) a.issues.length];
    final ease = [for (final r in readability) r.fleschScore];

    return [
      // verdict
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [bestColor.withValues(alpha: 0.2), p.surface]),
          border: Border.all(color: bestColor.withValues(alpha: 0.5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: scoreColor(context, analyses[best].overall).withValues(alpha: 0.15), border: Border.all(color: scoreColor(context, analyses[best].overall), width: 2.5)),
              child: Text('${analyses[best].overall}', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: scoreColor(context, analyses[best].overall))),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(tie ? Icons.balance : Icons.emoji_events, size: 17, color: p.amber),
                  const SizedBox(width: 6),
                  Text(tie ? 'Too close to call' : 'Strongest prompt', style: TextStyle(fontSize: 11.5, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: p.amber)),
                ]),
                const SizedBox(height: 4),
                Text(tie ? '${prompts[best].displayTitle} and ${prompts[second].displayTitle} score the same' : prompts[best].displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.2)),
                if (!tie)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${analyses[best].overall - analyses[second].overall} points ahead of “${prompts[second].displayTitle}”', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.textSecondary)),
                  ),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            PfBtn(label: 'Open ${tie ? 'first' : 'winner'}', icon: Icons.edit_note, primary: true, onPressed: () => openInEditor(context, ref, promptId: prompts[best].id)),
            PfBtn(label: 'Start a draft from it', icon: Icons.fork_right, onPressed: () => openInEditor(context, ref, seedBody: prompts[best].body, seedTitle: '${prompts[best].displayTitle} (improved)')),
            PfBtn(label: 'Copy report', icon: Icons.ios_share, onPressed: () => copyToClipboard(context, _report(prompts, analyses, best, tie, profile), message: 'Comparison report copied')),
          ]),
        ]),
      ),
      const SizedBox(height: 18),
      // why
      const SectionTitle('Why the difference'),
      PfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final line in why)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.lightbulb_outline, size: 16, color: p.amber)),
                const SizedBox(width: 10),
                Expanded(child: Text(line, style: TextStyle(fontSize: 13, height: 1.45, color: p.textSecondary))),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 18),
      // radar
      const SectionTitle('Strength profile'),
      PfCard(
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
        child: Column(children: [
          AspectRatio(
            aspectRatio: 1.12,
            child: CustomPaint(
              painter: _RadarPainter(
                labels: _radarLabels,
                series: [for (final a in analyses) [for (final dim in _dims) ((a.scores[dim.$1] ?? 0) / 100).clamp(0.0, 1.0).toDouble()]],
                colors: [for (var i = 0; i < prompts.length; i++) _color(p, i)],
                grid: p.border,
                text: p.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 14, runSpacing: 6, children: [
            for (var i = 0; i < prompts.length; i++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                numberDot(i),
                const SizedBox(width: 6),
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: Text(prompts[i].displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.textSecondary, fontWeight: FontWeight.w600))),
              ]),
          ]),
        ]),
      ),
      const SizedBox(height: 18),
      // score bars
      const SectionTitle('Score comparison'),
      PfCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final dim in _dims) ...[
            Row(children: [
              Text(dim.$2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.textSecondary)),
              if (dimWinner[dim.$1] != null) ...[
                const SizedBox(width: 6),
                Icon(Icons.workspace_premium, size: 15, color: _color(p, dimWinner[dim.$1]!)),
              ],
            ]),
            const SizedBox(height: 6),
            for (var i = 0; i < prompts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  numberDot(i),
                  const SizedBox(width: 8),
                  Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: ((analyses[i].scores[dim.$1] ?? 0) / 100).clamp(0.0, 1.0), minHeight: 8, color: _color(p, i), backgroundColor: p.surface3))),
                  SizedBox(width: 34, child: Text('${analyses[i].scores[dim.$1] ?? 0}', textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, fontWeight: dimWinner[dim.$1] == i ? FontWeight.w800 : FontWeight.w500, color: dimWinner[dim.$1] == i ? _color(p, i) : p.textSecondary, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback))),
                ]),
              ),
            const SizedBox(height: 10),
          ],
        ]),
      ),
      const SizedBox(height: 18),
      // structure checklist
      const SectionTitle('Structure checklist'),
      PfCard(
        child: Column(children: [
          Row(children: [
            const SizedBox(width: 96),
            for (var i = 0; i < prompts.length; i++) Expanded(child: Center(child: numberDot(i))),
          ]),
          const SizedBox(height: 6),
          for (final c in _checks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 96, child: Text(c.$2, style: TextStyle(fontSize: 12.5, color: p.textTertiary))),
                for (var i = 0; i < prompts.length; i++)
                  Expanded(
                    child: Icon((analyses[i].has[c.$1] ?? false) ? Icons.check_circle : Icons.cancel_outlined, size: 18, color: (analyses[i].has[c.$1] ?? false) ? p.green : p.textTertiary.withValues(alpha: 0.6)),
                  ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 18),
      // metrics
      const SectionTitle('By the numbers'),
      PfCard(
        child: Column(children: [
          Row(children: [
            const SizedBox(width: 96),
            for (var i = 0; i < prompts.length; i++) Expanded(child: Center(child: numberDot(i))),
          ]),
          const SizedBox(height: 4),
          tableRow('Overall', [for (final a in analyses) '${a.overall}'], highlight: highest([for (final a in analyses) a.overall])),
          tableRow('Words', [for (final w in words) '$w']),
          tableRow('Characters', [for (final x in prompts) '${x.body.length}']),
          tableRow('Tokens', [for (final t in toks) '~$t'], highlight: lowest(toks)),
          tableRow('Cost / call', [for (final c in costs) c <= 0 ? '—' : '\$${c < 0.01 ? c.toStringAsFixed(4) : c.toStringAsFixed(3)}'], highlight: costs.every((c) => c <= 0) ? null : lowest(costs)),
          tableRow('Reading ease', [for (var i = 0; i < ease.length; i++) words[i] == 0 ? '—' : '${ease[i]}'], highlight: highest(ease)),
          tableRow('Open issues', [for (final n in issues) '$n'], highlight: lowest(issues)),
          tableRow('Undefined vars', [for (final a in analyses) '${a.undefinedVars.length}']),
          Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text('Tokens and cost are estimates for ${TokenEstimator.getModel(modelId, custom).label}. The highlighted value is the best one.', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, color: p.textTertiary)))),
        ]),
      ),
      const SizedBox(height: 18),
      // diff
      const SectionTitle('Word-level diff'),
      if (prompts.length > 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(child: PfSelect<String>(value: _pairA!, options: [for (final x in prompts) MapEntry(x.id, x.displayTitle)], onChanged: (v) => setState(() => _pairA = v))),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward, size: 18, color: p.textTertiary)),
            Expanded(child: PfSelect<String>(value: _pairB!, options: [for (final x in prompts) MapEntry(x.id, x.displayTitle)], onChanged: (v) => setState(() => _pairB = v))),
          ]),
        ),
      Builder(builder: (context) {
        final sim = Utils.textSimilarity(pa.body, pb.body);
        final counts = diffCounts(pa.body, pb.body);
        return PfCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${(sim * 100).round()}% similar', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              StatusBadge('+${counts.added}', p.green),
              const SizedBox(width: 6),
              StatusBadge('−${counts.removed}', p.red),
            ]),
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: sim.clamp(0.0, 1.0).toDouble(), minHeight: 7, color: p.blue, backgroundColor: p.surface3)),
            const SizedBox(height: 12),
            if (pa.body.isEmpty && pb.body.isEmpty)
              Text('Both prompts are empty.', style: TextStyle(color: p.textSecondary))
            else if (pa.body == pb.body)
              Text('No differences — these prompts are identical.', style: TextStyle(color: p.textSecondary))
            else
              DiffView(before: pa.body, after: pb.body),
          ]),
        );
      }),
      const SizedBox(height: 18),
      const SectionTitle('Full text'),
      for (var i = 0; i < prompts.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                initiallyExpanded: prompts.length <= 2,
                shape: const Border(),
                collapsedShape: const Border(),
                leading: numberDot(i),
                title: Text(prompts[i].displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: SingleChildScrollView(child: SelectableText(prompts[i].body, style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 12, height: 1.55, color: p.textSecondary))),
                    ),
                  ),
                  Row(children: [
                    TextButton.icon(icon: const Icon(Icons.edit_note, size: 18), label: const Text('Open in editor'), onPressed: () => openInEditor(context, ref, promptId: prompts[i].id)),
                    TextButton.icon(icon: const Icon(Icons.copy, size: 16), label: const Text('Copy'), onPressed: () => copyToClipboard(context, prompts[i].body)),
                  ]),
                ],
              ),
            ),
          ),
        ),
    ];
  }
}

/// Radar (spider) chart: one polygon per prompt over the six Analyzer dimensions.
class _RadarPainter extends CustomPainter {
  final List<String> labels;
  final List<List<double>> series;
  final List<Color> colors;
  final Color grid;
  final Color text;
  const _RadarPainter({required this.labels, required this.series, required this.colors, required this.grid, required this.text});

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2 - 40;
    if (r <= 10) return;
    Offset pt(int i, double f) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      return c + Offset(math.cos(a), math.sin(a)) * (r * f);
    }

    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = grid;
    for (final f in const [0.25, 0.5, 0.75, 1.0]) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        final o = pt(i, f);
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }
    for (var i = 0; i < n; i++) {
      canvas.drawLine(c, pt(i, 1), gridPaint);
    }

    for (var s = 0; s < series.length; s++) {
      final col = colors[s % colors.length];
      final path = Path();
      for (var i = 0; i < n; i++) {
        final o = pt(i, series[s][i]);
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = col.withValues(alpha: 0.13));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = col,
      );
      for (var i = 0; i < n; i++) {
        canvas.drawCircle(pt(i, series[s][i]), 3, Paint()..color = col);
      }
    }

    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + 2 * math.pi * i / n;
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: text)),
        textDirection: TextDirection.ltr,
      )..layout();
      final o = pt(i, 1) + Offset(math.cos(a), math.sin(a)) * 16;
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => true;
}
