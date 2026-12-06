import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/shell.dart';
import '../../core/constants.dart';
import '../../core/util.dart';
import '../../domain/engines/analyzer.dart';
import '../../domain/engines/analytics.dart';
import '../../domain/engines/insights.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/pf_charts.dart';
import '../widgets/pf_chrome.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  int _rev = -1;
  AnalyticsSummary? _summary;
  VaultInsights? _insights;

  /// Every active prompt with text and its analysis, weakest first.
  List<(Prompt, AnalysisResult)> _rows = const [];
  List<int> _bands = const [0, 0, 0, 0];

  bool _computing = false;
  double _progress = 0;

  void _compute(VaultState v) {
    if (_rev == v.revision && _summary != null) return;
    if (_computing) return;
    unawaited(_run(v));
  }

  /// Scores the whole library a slice at a time (so 1000+ prompts never freeze the screen), then builds the summary
  /// from those cached scores. Scores that are already known (library cards, Compare) cost nothing.
  Future<void> _run(VaultState v) async {
    _computing = true;
    try {
      final profile = v.data.settings.scoringProfile;
      final all = v.data.prompts.values.where((x) => !x.archived && x.body.trim().isNotEmpty).toList();
      final sw = Stopwatch()..start();
      for (var i = 0; i < all.length; i++) {
        Analyzer.evaluateCached(all[i], profile);
        if (sw.elapsedMilliseconds > 8) {
          await Future<void>.delayed(Duration.zero);
          if (!mounted) return;
          if (_summary == null) setState(() => _progress = (i + 1) / all.length);
          sw.reset();
        }
      }
      if (!mounted) return;
      final engine = ref.read(suggestionHubProvider).fresh(v);
      final summary = AnalyticsEngine.summary(v.data, engine, profileId: profile, scoreOf: (x) => Analyzer.evaluateCached(x, profile).overall);
      final insights = VaultInsights.compute(v.data, profileId: profile, withScores: false);
      final rows = [for (final x in all) (x, Analyzer.evaluateCached(x, profile))]..sort((a, b) => a.$2.overall.compareTo(b.$2.overall));
      final bands = <int>[0, 0, 0, 0];
      for (final r in rows) {
        final s = r.$2.overall;
        bands[s < 40 ? 0 : (s < 60 ? 1 : (s < 80 ? 2 : 3))]++;
      }
      setState(() {
        _summary = summary;
        _insights = insights;
        _rows = rows;
        _bands = bands;
        _rev = v.revision;
      });
    } finally {
      _computing = false;
    }
  }

  Color _scoreColor(PfPalette p, num s) => s >= 75 ? p.green : (s >= 50 ? p.amber : p.red);

  String _verdict(num s) => s >= 80 ? 'Excellent' : (s >= 65 ? 'Strong' : (s >= 50 ? 'Solid' : (s >= 35 ? 'Getting there' : 'Needs work')));

  /// The parts a prompt is missing, in plain words.
  List<String> _missing(AnalysisResult r) {
    const labels = {'role': 'No role', 'context': 'No context', 'constraints': 'No limits', 'output': 'No output format', 'examples': 'No example'};
    return [
      for (final e in labels.entries)
        if (r.has[e.key] == false) e.value,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final v = ref.watch(vaultProvider);
    _compute(v);
    if (_summary == null || _insights == null) {
      return Scaffold(
        appBar: PfAppBar(title: const Text('Analytics'), subtitle: 'Scoring your library…'),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 180, child: LinearProgressIndicator(value: _progress > 0 ? _progress : null, minHeight: 4)),
            const SizedBox(height: 14),
            Text(_progress > 0 ? '${(_progress * 100).round()}%' : 'Preparing…', style: TextStyle(color: p.textTertiary)),
          ]),
        ),
      );
    }
    final s = _summary!;
    final ins = _insights!;
    final mono = TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback);

    const subtitle = 'Computed on this device from your saved prompts — nothing is uploaded.';
    if (s.totalPrompts == 0) {
      return Scaffold(
        appBar: PfAppBar(title: const Text('Analytics'), subtitle: subtitle),
        body: const EmptyState(icon: Icons.insights_outlined, title: 'No data yet', body: 'Write a few prompts and your quality score, streaks and charts appear here.'),
      );
    }

    final bandColors = [p.red, p.amber, p.blue, p.green];
    const bandLabels = ['Below 40', '40 – 59', '60 – 79', '80 and up'];
    final strong = _bands[2] + _bands[3];
    final weekDelta = ins.editsThisWeek - ins.editsLastWeek;

    final catEntries = s.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final catSlices = [for (final e in catEntries.take(7)) PfSlice(categoryById(e.key).label, e.value.toDouble(), pfColor(categoryById(e.key).color))];
    final statusSlices = [for (final e in s.byStatus.entries) PfSlice(statusById(e.key).label, e.value.toDouble(), pfColor(statusById(e.key).color))];
    final weakest = _rows.where((r) => r.$2.overall < 70).take(5).toList();
    final best = _rows.reversed.where((r) => r.$2.overall >= 60).take(3).toList();
    final maxUse = s.mostUsed.isEmpty ? 1 : s.mostUsed.first.value;

    return Scaffold(
      appBar: PfAppBar(title: const Text('Analytics'), subtitle: subtitle),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        // ------------------------------------------------------------ quality hero
        PfPanel(
          accent: _scoreColor(p, s.avgScore).withValues(alpha: 0.4),
          title: 'Prompt quality',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              PfRing(
                value: s.avgScore / 100,
                color: _scoreColor(p, s.avgScore),
                size: 124,
                stroke: 11,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  PfCountUp(value: s.avgScore, style: mono.copyWith(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1, color: p.text)),
                  Text('out of 100', style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
                ]),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PfPill(_verdict(s.avgScore), _scoreColor(p, s.avgScore), icon: Icons.auto_graph),
                  const SizedBox(height: 10),
                  Text('$strong of ${_rows.length} prompts score 60 or more.', style: TextStyle(fontSize: 13.5, height: 1.4, color: p.textSecondary)),
                  const SizedBox(height: 6),
                  Text(_bands[0] == 0 ? 'None are below 40. Nice.' : '${_bands[0]} score below 40 and need attention.', style: TextStyle(fontSize: 12.5, height: 1.4, color: p.textTertiary)),
                ]),
              ),
            ]),
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 12,
                child: Row(children: [
                  for (var i = 0; i < 4; i++)
                    if (_bands[i] > 0) Expanded(flex: _bands[i], child: Container(margin: EdgeInsets.only(right: i == 3 ? 0 : 2), color: bandColors[i])),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 3; i >= 0; i--) PfLegendRow(color: bandColors[i], label: bandLabels[i], value: '${_bands[i]}'),
          ]),
        ),
        const SizedBox(height: 12),

        // ------------------------------------------------------------ kpis
        PfTileGrid(children: [
          PfStatTile(icon: Icons.description_outlined, value: s.totalPrompts, label: 'Total prompts', color: p.amber, note: ins.createdThisWeek > 0 ? '+${ins.createdThisWeek} this week' : null),
          PfStatTile(icon: Icons.text_snippet_outlined, value: s.totalWords, label: 'Total words', color: p.green),
          PfStatTile(icon: Icons.notes, value: s.avgLen, label: 'Avg. length', color: p.blue, suffix: ' w'),
          PfStatTile(icon: Icons.star_outline, value: s.favoriteCount, label: 'Favorites', color: p.amber),
          PfStatTile(icon: Icons.web_asset_outlined, value: s.totalTemplates, label: 'Templates', color: p.blue),
          PfStatTile(icon: Icons.bolt, value: s.totalSnippets, label: 'Shortcuts', color: p.violet),
          PfStatTile(icon: Icons.local_fire_department, value: ins.streakDays, label: 'Day streak', color: p.amber, note: ins.bestStreak > 0 ? 'best ${ins.bestStreak}' : null, noteGood: false),
          PfStatTile(icon: Icons.edit_note, value: ins.editsThisWeek, label: 'Edits this week', color: p.green, note: weekDelta == 0 ? null : (weekDelta > 0 ? '+$weekDelta' : '$weekDelta'), noteGood: weekDelta > 0),
        ]),
        const SizedBox(height: 12),

        // ------------------------------------------------------------ activity
        PfPanel(
          title: 'Activity · last 30 days',
          trailing: Text('${ins.activeDays30} active days', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
          child: PfSpark(values: ins.last30, color: p.amber, height: 84),
        ),
        const SizedBox(height: 12),
        PfPanel(
          title: 'Consistency · last ${ins.heatWeeks} weeks',
          child: PfHeatmap(counts: [for (final h in ins.heat) h.edits], weeks: ins.heatWeeks, color: p.green),
        ),
        const SizedBox(height: 12),

        // ------------------------------------------------------------ breakdowns
        PfPanel(
          title: 'By category',
          child: Row(children: [
            PfDonut(
              slices: catSlices,
              size: 120,
              stroke: 16,
              center: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${catEntries.length}', style: mono.copyWith(fontSize: 22, fontWeight: FontWeight.w800, color: p.text)),
                Text('categories', style: TextStyle(fontSize: 10, color: p.textTertiary)),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(child: Column(children: [for (final sl in catSlices) PfLegendRow(color: sl.color, label: sl.label, value: '${sl.value.round()}')])),
          ]),
        ),
        const SizedBox(height: 12),
        PfPanel(
          title: 'By status',
          child: Row(children: [
            PfDonut(
              slices: statusSlices,
              size: 120,
              stroke: 16,
              center: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${s.totalPrompts}', style: mono.copyWith(fontSize: 22, fontWeight: FontWeight.w800, color: p.text)),
                Text('prompts', style: TextStyle(fontSize: 10, color: p.textTertiary)),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(child: Column(children: [for (final sl in statusSlices) PfLegendRow(color: sl.color, label: sl.label, value: '${sl.value.round()}')])),
          ]),
        ),
        if (ins.topTags.isNotEmpty) ...[
          const SizedBox(height: 12),
          PfPanel(
            title: 'Top tags',
            trailing: ins.untaggedCount > 0 ? PfPill('${ins.untaggedCount} untagged', p.amber) : null,
            child: Column(children: [
              for (final t in ins.topTags) PfHBar(label: '#${t.key}', fraction: t.value / ins.topTags.first.value, valueText: '${t.value}', color: p.violet),
            ]),
          ),
        ],

        // ------------------------------------------------------------ what to improve
        if (weakest.isNotEmpty) ...[
          const SizedBox(height: 12),
          PfPanel(
            title: 'Worth improving',
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Column(children: [
              for (final r in weakest)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => openInEditor(context, ref, promptId: r.$1.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(children: [
                      ScoreRing(r.$2.overall, size: 42),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.$1.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          const SizedBox(height: 5),
                          Wrap(spacing: 6, runSpacing: 4, children: [
                            for (final m in _missing(r.$2).take(3)) PfPill(m, p.amber),
                            if (_missing(r.$2).isEmpty) PfPill('${Utils.countWords(r.$1.body)} words', p.textSecondary),
                          ]),
                        ]),
                      ),
                      Icon(Icons.chevron_right, color: p.textTertiary),
                    ]),
                  ),
                ),
            ]),
          ),
        ],
        if (best.isNotEmpty) ...[
          const SizedBox(height: 12),
          PfPanel(
            title: 'Your best prompts',
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Column(children: [
              for (final r in best)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => openInEditor(context, ref, promptId: r.$1.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(children: [
                      ScoreRing(r.$2.overall, size: 42),
                      const SizedBox(width: 12),
                      Expanded(child: Text(r.$1.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                      Icon(Icons.chevron_right, color: p.textTertiary),
                    ]),
                  ),
                ),
            ]),
          ),
        ],
        if (s.mostUsed.isNotEmpty) ...[
          const SizedBox(height: 12),
          PfPanel(
            title: 'Most used',
            child: Column(children: [
              for (final e in s.mostUsed) PfHBar(label: e.key, fraction: e.value / maxUse, valueText: '${e.value}×', color: p.blue, labelWidth: 120),
            ]),
          ),
        ],
        if (s.topWords.isNotEmpty) ...[
          const SizedBox(height: 12),
          PfPanel(
            title: 'Your vocabulary',
            child: Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final w in s.topWords.take(30))
                Text(w.key, style: TextStyle(fontSize: 11 + (w.value / s.topWords.first.value) * 14, fontWeight: FontWeight.w600, color: p.textSecondary)),
            ]),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text('Scores are local heuristics (see the analyzer), not model evaluations.', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
        ),
      ]),
    );
  }
}
