import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/shell.dart';
import '../../core/constants.dart';
import '../../core/util.dart';
import '../../domain/engines/analytics.dart';
import '../../domain/engines/insights.dart';
import '../../domain/engines/storage.dart';
import '../../domain/models.dart';
import '../../state/customize.dart';
import '../../state/device_settings.dart';
import '../../state/storage_policy.dart';
import '../../state/vault_notifier.dart';
import '../new_prompt_dialog.dart';
import '../onboarding.dart';
import '../quick_capture.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/pf_charts.dart';
import '../widgets/pf_chrome.dart';
import '../widgets/prompt_card.dart';
import '../widgets/vault_safety.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  AnalyticsSummary? _cache;
  VaultInsights? _insights;
  int _cacheRev = -1;

  @override
  void initState() {
    super.initState();
    // First run: show the welcome once, after the vault is open and the first frame is on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !ref.read(deviceSettingsProvider).onboardingSeen) showWelcome(context, ref);
    });
  }

  /// Recomputed when the vault changed; while this tab is hidden the last numbers are kept.
  void _refresh(VaultState s, bool active) {
    if (_cache != null && (!active || _cacheRev == s.revision)) return;
    final hub = ref.read(suggestionHubProvider);
    _cache = AnalyticsEngine.summary(s.data, hub.fresh(s), profileId: s.data.settings.scoringProfile);
    _insights = VaultInsights.compute(s.data, withScores: false);
    _cacheRev = s.revision;
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return 'Working late';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    if (h < 22) return 'Good evening';
    return 'Working late';
  }

  String _ago(int ms) {
    final d = DateTime.now().millisecondsSinceEpoch - ms;
    if (d < 60000) return 'just now';
    if (d < 3600000) return '${d ~/ 60000}m ago';
    if (d < 86400000) return '${d ~/ 3600000}h ago';
    return '${d ~/ 86400000}d ago';
  }

  Color _scoreColor(PfPalette p, num s) => s >= 75 ? p.green : (s >= 50 ? p.amber : p.red);

  @override
  Widget build(BuildContext context) {
    final vault = ref.watch(vaultProvider);
    final cz = ref.watch(customizeProvider);
    final p = context.pf;
    final data = vault.data;
    _refresh(vault, TickerMode.of(context));
    final sum = _cache!;
    final ins = _insights!;
    final all = data.prompts.values.where((x) => !x.archived).toList();
    final recent = ([...all]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt))).take(cz.dashRecent).toList();
    final pinned = all.where((x) => x.pinned).toList();
    final revisit = all.where((x) => x.needsRevisit != null).toList();
    final mono = TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback);

    void open(String id) => openInEditor(context, ref, promptId: id);

    final weekDelta = ins.editsThisWeek - ins.editsLastWeek;
    final String? weekNote = ins.editsLastWeek == 0 && ins.editsThisWeek == 0 ? null : (weekDelta == 0 ? 'same as last week' : (weekDelta > 0 ? '+$weekDelta vs last week' : '$weekDelta vs last week'));
    final total = sum.totalPrompts == 0 ? 1 : sum.totalPrompts;

    return Scaffold(
      backgroundColor: p.bg,
      body: RefreshIndicator(
        onRefresh: () => ref.read(vaultProvider.notifier).rescan(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            // ------------------------------------------------------------ header
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 18, 0, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.lock_outline, size: 13, color: p.green),
                  const SizedBox(width: 5),
                  Text('Private · stays on this device', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textTertiary)),
                ]),
                const SizedBox(height: 10),
                Text(_greeting(), style: TextStyle(fontSize: 14.5, color: p.textSecondary)),
                const SizedBox(height: 2),
                Text(cz.dashTitle, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: p.text)),
                const SizedBox(height: 16),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  PfIconBtn(icon: Icons.calendar_today_outlined, tooltip: 'Search by date', onPressed: () => context.go('/date-search')),
                  PfIconBtn(icon: Icons.hub_outlined, tooltip: 'Prompt graph', onPressed: () => context.go('/graph')),
                  PfIconBtn(icon: Icons.bolt, tooltip: 'Quick capture', onPressed: () => showQuickCapture(context, ref)),
                  PfIconBtn(icon: Icons.storage_outlined, tooltip: 'Storage', onPressed: () => context.go('/storage')),
                  PfBtn(label: 'New Prompt', icon: Icons.add, primary: true, onPressed: () => showNewPromptDialog(context, ref)),
                ]),
              ]),
            ),

            // ------------------------------------------------------------ hero
            if (cz.dash('hero') && recent.isNotEmpty) ...[
              _Hero(prompt: recent.first, ago: _ago(recent.first.updatedAt), onTap: () => open(recent.first.id)),
              const SizedBox(height: 12),
            ],
            const PfVaultRiskBanner(),

            // ------------------------------------------------------------ numbers
            if (cz.dash('stats')) ...[
            PfTileGrid(children: [
              PfStatTile(icon: Icons.description_outlined, value: sum.totalPrompts, label: 'Prompts', color: p.amber, note: ins.createdThisWeek > 0 ? '+${ins.createdThisWeek} new' : null, onTap: () => context.go('/library')),
              PfStatTile(icon: Icons.web_asset_outlined, value: sum.totalTemplates, label: 'Templates', color: p.blue, onTap: () => context.go('/templates')),
              PfStatTile(icon: Icons.data_object, value: data.snippets.length, label: 'Shortcuts', color: p.violet, onTap: () => context.go('/shortcuts')),
              PfStatTile(
                icon: Icons.notes,
                value: sum.totalWords,
                label: 'Words written',
                color: p.green,
                note: sum.totalPrompts == 0 ? null : '~${sum.avgLen} per prompt',
                noteGood: false,
                onTap: () => context.go('/analytics'),
              ),
            ]),
            const SizedBox(height: 12),
            ],

            // ------------------------------------------------------------ momentum
            if (cz.dash('momentum')) ...[
            PfPanel(
              title: 'Momentum',
              trailing: weekNote == null ? null : PfPill(weekNote, weekDelta >= 0 ? p.green : p.textTertiary),
              onTap: () => context.go('/analytics'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: (ins.streakDays > 0 ? p.amber : p.textTertiary).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                    child: Icon(Icons.local_fire_department, size: 26, color: ins.streakDays > 0 ? p.amber : p.textTertiary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                        PfCountUp(value: ins.streakDays, style: mono.copyWith(fontSize: 28, fontWeight: FontWeight.w800, color: p.text)),
                        const SizedBox(width: 6),
                        Text('day streak', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textSecondary)),
                      ]),
                      Text(ins.streakDays == 0 ? 'Edit any prompt today to start one.' : 'Best so far: ${ins.bestStreak} day${ins.bestStreak == 1 ? '' : 's'}', style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    PfCountUp(value: ins.editsThisWeek, style: mono.copyWith(fontSize: 22, fontWeight: FontWeight.w800, color: p.text)),
                    Text('edits this week', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                  ]),
                ]),
                const SizedBox(height: 16),
                PfBars(values: [for (final d in sum.activity) d.count], labels: [for (final d in sum.activity) d.label.substring(0, 1)], color: p.amber, height: 92),
              ]),
            ),
            const SizedBox(height: 12),
            ],

            // ------------------------------------------------------------ library health
            if (cz.dash('health')) ...[
            PfPanel(
              title: 'Library health',
              trailing: Icon(Icons.chevron_right, size: 18, color: p.textTertiary),
              onTap: () => context.go('/analytics'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  PfRing(
                    value: sum.avgScore / 100,
                    color: _scoreColor(p, sum.avgScore),
                    size: 92,
                    stroke: 9,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      PfCountUp(value: sum.avgScore, style: mono.copyWith(fontSize: 24, fontWeight: FontWeight.w800, color: p.text)),
                      Text('avg score', style: TextStyle(fontSize: 10, color: p.textTertiary)),
                    ]),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(children: [
                      PfHBar(label: 'Production', fraction: ins.productionCount / total, valueText: '${ins.productionCount}', color: p.green, labelWidth: 78),
                      PfHBar(label: 'In review', fraction: ins.reviewCount / total, valueText: '${ins.reviewCount}', color: p.blue, labelWidth: 78),
                      PfHBar(label: 'Drafts', fraction: ins.draftCount / total, valueText: '${ins.draftCount}', color: p.amber, labelWidth: 78),
                    ]),
                  ),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (ins.emptyCount > 0) PfPill('${ins.emptyCount} empty', p.red, icon: Icons.edit_off_outlined),
                  if (ins.untaggedCount > 0) PfPill('${ins.untaggedCount} without tags', p.amber, icon: Icons.sell_outlined),
                  if (ins.staleCount > 0) PfPill('${ins.staleCount} untouched ${VaultInsights.staleDays}+ days', p.textSecondary, icon: Icons.schedule),
                  if (ins.emptyCount == 0 && ins.untaggedCount == 0 && ins.staleCount == 0) PfPill(sum.totalPrompts == 0 ? 'Nothing here yet' : 'Everything looks tidy', p.green, icon: Icons.check_circle_outline),
                ]),
              ]),
            ),
            const SizedBox(height: 12),
            ],

            // ------------------------------------------------------------ quick actions
            if (cz.dash('jump')) ...[
            PfPanel(
              title: 'Jump to',
              child: _QuickGrid(items: [
                _Quick(Icons.web_asset_outlined, 'Templates', p.blue, () => context.go('/templates')),
                _Quick(Icons.view_agenda_outlined, 'Builder', p.amber, () => context.go('/builder')),
                _Quick(Icons.bubble_chart_outlined, 'Patterns', p.violet, () => context.go('/patterns')),
                _Quick(Icons.account_tree_outlined, 'Chains', p.green, () => context.go('/chains')),
                _Quick(Icons.bolt_outlined, 'Shortcuts', p.amber, () => context.go('/shortcuts')),
                _Quick(Icons.school_outlined, 'Learn', p.blue, () => context.go('/learn')),
                _Quick(Icons.insights_outlined, 'Analytics', p.violet, () => context.go('/analytics')),
                _Quick(Icons.import_export, 'Import / Export', p.green, () => context.go('/data')),
                _Quick(Icons.storage_outlined, 'Storage', p.blue, () => context.go('/storage')),
                _Quick(Icons.delete_outline, 'Trash', p.red, () => context.go('/trash')),
              ]),
            ),
            ],

            // ------------------------------------------------------------ lists
            if (cz.dash('revisit') && revisit.isNotEmpty) ...[
              const SectionTitle('Needs revisit'),
              for (final x in revisit.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PfCard(
                    onTap: () => open(x.id),
                    child: Row(children: [
                      Icon(Icons.flag, color: p.red, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(x.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (x.needsRevisit!.note.isNotEmpty) Text(x.needsRevisit!.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.textSecondary, fontSize: 12.5)),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ],
            if (cz.dash('pinned') && pinned.isNotEmpty) ...[
              const SectionTitle('Pinned'),
              for (final x in pinned.take(4)) Padding(padding: const EdgeInsets.only(bottom: 8), child: PromptCard(prompt: x, onTap: () => open(x.id))),
            ],
            if (cz.dash('recent')) ...[
            SectionTitle('Recently edited', trailing: TextButton(onPressed: () => context.go('/library'), child: const Text('See all'))),
            if (recent.isEmpty)
              const EmptyState(icon: Icons.edit_note, title: 'Your vault is empty', body: 'Write your first prompt — it is saved as a Markdown file in your folder.')
            else
              for (final x in recent) Padding(padding: const EdgeInsets.only(bottom: 8), child: PromptCard(prompt: x, onTap: () => open(x.id))),
            ],

            // ------------------------------------------------------------ consistency + categories
            if (cz.dash('consistency')) ...[
            const SizedBox(height: 4),
            PfPanel(
              title: 'Consistency · last ${ins.heatWeeks} weeks',
              trailing: Text('${ins.activeDays30} active days / 30', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
              child: Column(children: [
                PfHeatmap(counts: [for (final h in ins.heat) h.edits], weeks: ins.heatWeeks, color: p.amber),
                const SizedBox(height: 10),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('Less', style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
                  const SizedBox(width: 6),
                  for (final a in const [0.0, 0.3, 0.55, 0.8, 1.0])
                    Container(
                      width: 11,
                      height: 11,
                      margin: const EdgeInsets.only(right: 3),
                      decoration: BoxDecoration(color: a == 0 ? p.surface3 : p.amber.withValues(alpha: 0.28 + 0.72 * a), borderRadius: BorderRadius.circular(3)),
                    ),
                  const SizedBox(width: 3),
                  Text('More', style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
                ]),
              ]),
            ),
            if (cz.dash('categories') && sum.byCategory.isNotEmpty) ...[
              const SizedBox(height: 12),
              _CategoryPanel(byCategory: sum.byCategory, total: sum.totalPrompts),
            ],
            ],

            // ------------------------------------------------------------ storage
            if (cz.dash('storage')) ...[
            const SizedBox(height: 12),
            const _StorageCard(),
            ],

            // ------------------------------------------------------------ vault
            if (cz.dash('vault')) ...[
            const SizedBox(height: 12),
            PfPanel(
              title: 'Vault',
              child: Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.folder_outlined, color: p.amber, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(vault.rootPath ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                    Text('${data.prompts.length} prompt files · pull down to rescan', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                  ]),
                ),
                IconButton(tooltip: 'Vault safety', icon: Icon(Icons.shield_outlined, color: p.textSecondary), onPressed: () => showVaultSafetySheet(context)),
                IconButton(
                  tooltip: 'Rescan folder',
                  icon: const Icon(Icons.refresh),
                  onPressed: () async {
                    await ref.read(vaultProvider.notifier).rescan();
                    if (context.mounted) toast(context, 'Vault rescanned (${Utils.formatDate(Utils.nowMs())})');
                  },
                ),
              ]),
            ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final Prompt prompt;
  final String ago;
  final VoidCallback onTap;
  const _Hero({required this.prompt, required this.ago, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final words = Utils.countWords(prompt.body);
    final preview = prompt.body.trim().replaceAll(RegExp(r'\s+'), ' ');
    final status = statusById(prompt.status);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.amber.withValues(alpha: 0.2), p.surface]),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.amber.withValues(alpha: 0.38)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.play_circle_outline, size: 16, color: p.amber),
                const SizedBox(width: 6),
                Text('CONTINUE WHERE YOU LEFT OFF', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.0, color: p.amber)),
              ]),
              const SizedBox(height: 10),
              Text(prompt.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.2)),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, height: 1.4, color: p.textSecondary)),
              ],
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: Wrap(spacing: 8, runSpacing: 6, children: [
                    PfPill(ago, p.textSecondary, icon: Icons.schedule),
                    PfPill('$words word${words == 1 ? '' : 's'}', p.blue),
                    PfPill(status.label, pfColor(status.color)),
                  ]),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: p.amber, borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.arrow_forward, size: 20, color: context.pf.onAccent),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Quick {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _Quick(this.icon, this.label, this.color, this.onTap);
}

class _QuickGrid extends StatelessWidget {
  final List<_Quick> items;
  const _QuickGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    const gap = 8.0;
    return LayoutBuilder(builder: (context, cons) {
      final w = (cons.maxWidth - gap * 2) / 3;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final q in items)
          SizedBox(
            width: w,
            child: Material(
              color: p.surface2,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: q.onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                  child: Column(children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: q.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(11)),
                      child: Icon(q.icon, size: 19, color: q.color),
                    ),
                    const SizedBox(height: 7),
                    Text(q.label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.textSecondary)),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

class _CategoryPanel extends StatelessWidget {
  final Map<String, int> byCategory;
  final int total;
  const _CategoryPanel({required this.byCategory, required this.total});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final entries = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final shown = entries.take(6).toList();
    final rest = entries.skip(6).fold<int>(0, (a, e) => a + e.value);
    final slices = [
      for (final e in shown) PfSlice(categoryById(e.key).label, e.value.toDouble(), pfColor(categoryById(e.key).color)),
      if (rest > 0) PfSlice('Other', rest.toDouble(), p.textTertiary),
    ];
    return PfPanel(
      title: 'By category',
      child: Row(children: [
        PfDonut(
          slices: slices,
          size: 118,
          stroke: 16,
          center: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$total', style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 22, fontWeight: FontWeight.w800, color: p.text)),
            Text('prompts', style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(children: [
            for (final s in slices) PfLegendRow(color: s.color, label: s.label, value: '${s.value.round()}'),
          ]),
        ),
      ]),
    );
  }
}


/// Space used by the app next to the cap the user set, with a tap through to the Storage screen.
class _StorageCard extends ConsumerStatefulWidget {
  const _StorageCard();

  @override
  ConsumerState<_StorageCard> createState() => _StorageCardState();
}

class _StorageCardState extends ConsumerState<_StorageCard> {
  @override
  void initState() {
    super.initState();
    // the first look at the dashboard measures the vault once; after that the numbers stay fresh by themselves
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(storageReportProvider) == null) ref.read(vaultProvider.notifier).measureStorage();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final report = ref.watch(storageReportProvider);
    final policy = ref.watch(storagePolicyProvider);
    final cap = policy.totalLimit;
    final total = report?.total ?? 0;
    final status = limitStatus(total, cap, policy.warnAt);
    final color = status == 'full' ? p.red : (status == 'warn' ? p.amber : p.green);

    // the three biggest stores, so the card says where the space goes
    final top = <StoreDef>[];
    if (report != null) {
      top.addAll(kStores.where((d) => d.counted && report.bytesOf(d.id) > 0));
      top.sort((a, b) => report.bytesOf(b.id).compareTo(report.bytesOf(a.id)));
    }

    return PfPanel(
      title: 'Storage',
      onTap: () => context.go('/storage'),
      trailing: Icon(Icons.chevron_right, color: p.textTertiary),
      child: report == null
          ? Text('Measuring your vault…', style: TextStyle(fontSize: 12.5, color: p.textTertiary))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(formatBytes(total), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                const SizedBox(width: 8),
                Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(cap > 0 ? 'of ${formatBytes(cap)}' : 'used', style: TextStyle(fontSize: 12.5, color: p.textSecondary))),
              ]),
              const SizedBox(height: 10),
              if (cap > 0)
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: usedFraction(total, cap), minHeight: 8, backgroundColor: p.surface3, color: color),
                ),
              if (cap > 0) const SizedBox(height: 8),
              Text(
                top.isEmpty ? 'Nothing stored yet.' : top.take(3).map((d) => '${d.label} ${formatBytes(report.bytesOf(d.id))}').join('  ·  '),
                style: TextStyle(fontSize: 12, color: p.textTertiary),
              ),
              if (cap == 0)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text('No cap set. Tap to set limits for any store.', style: TextStyle(fontSize: 12, color: p.textTertiary))),
            ]),
    );
  }
}
