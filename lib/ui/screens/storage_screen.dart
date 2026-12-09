import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/vault/storage_scanner.dart' show BigItem;
import '../../domain/engines/storage.dart';
import '../../state/device_settings.dart';
import '../../state/storage_policy.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/pf_charts.dart';
import '../widgets/pf_chrome.dart';

// ---------------------------------------------------------------------------------------------------------------------
// Look of each store
// ---------------------------------------------------------------------------------------------------------------------

const Map<String, int> _kStoreColors = {
  'prompts': 0xFFE8A33D,
  'templates': 0xFF5B8DEF,
  'patterns': 0xFF9B7FE0,
  'shortcuts': 0xFF2FB5B0,
  'chains': 0xFF4FAE7A,
  'history': 0xFFE5527A,
  'trash': 0xFF8A94A6,
  'meta': 0xFFC9A15A,
  'prefs': 0xFF7FB3E0,
  'backups': 0xFFA3C95B,
};

const Map<String, IconData> _kStoreIcons = {
  'prompts': Icons.description_outlined,
  'templates': Icons.article_outlined,
  'patterns': Icons.bubble_chart_outlined,
  'shortcuts': Icons.bolt_outlined,
  'chains': Icons.account_tree_outlined,
  'history': Icons.history,
  'trash': Icons.delete_outline,
  'meta': Icons.tune,
  'prefs': Icons.psychology_outlined,
  'backups': Icons.shield_outlined,
};

Color _storeColor(String id) => Color(_kStoreColors[id] ?? 0xFF8A94A6);

String _unit(String id, int n) {
  switch (id) {
    case 'history':
      return n == 1 ? 'version' : 'versions';
    case 'trash':
      return n == 1 ? 'deleted item' : 'deleted items';
    case 'backups':
      return n == 1 ? 'backup' : 'backups';
    default:
      return n == 1 ? 'file' : 'files';
  }
}

Color _statusColor(PfPalette p, String status) {
  switch (status) {
    case 'full':
      return p.red;
    case 'warn':
      return p.amber;
    default:
      return p.green;
  }
}

SharedPreferences? _prefs(WidgetRef ref) {
  try {
    return ref.read(sharedPrefsProvider);
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------------------------------------------------

/// Storage: every store of the app with its size, an overall cap and a limit per store.
class StorageScreen extends ConsumerStatefulWidget {
  const StorageScreen({super.key});

  @override
  ConsumerState<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends ConsumerState<StorageScreen> {
  bool _busy = false;
  Map<String, int> _history = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(vaultProvider.notifier).measureStorage();
    } catch (_) {
      // no vault open: the screen explains it
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _history = loadStorageHistory(_prefs(ref));
    });
  }

  void _setPolicy(StoragePolicy policy) {
    ref.read(storagePolicyProvider.notifier).set(policy);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final ready = ref.watch(vaultProvider.select((v) => v.isReady));
    final report = ref.watch(storageReportProvider);
    final policy = ref.watch(storagePolicyProvider);

    final header = PfPageHeader(
      title: 'Storage',
      subtitle: 'See where the space goes, then set a limit for any store or for the whole app. Everything stays on this device.',
      actions: [
        PfBtn(label: _busy ? 'Measuring…' : 'Refresh', icon: Icons.refresh, onPressed: _busy || !ready ? null : _refresh),
        PfBtn(label: 'Plans', icon: Icons.auto_awesome_outlined, onPressed: ready ? () => _showPlans(context) : null),
        PfBtn(label: 'Clean up', icon: Icons.cleaning_services_outlined, onPressed: ready && report != null ? () => _showClean(context) : null),
      ],
    );

    if (!ready) {
      return Scaffold(
        backgroundColor: p.bg,
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
          header,
          const SizedBox(height: 40),
          const EmptyState(icon: Icons.storage_outlined, title: 'No vault open', body: 'Open or create a vault to see how much space it uses.'),
        ]),
      );
    }

    if (report == null) {
      return Scaffold(
        backgroundColor: p.bg,
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
          header,
          const SizedBox(height: 60),
          Center(child: CircularProgressIndicator(color: p.amber)),
          const SizedBox(height: 16),
          Center(child: Text('Measuring your vault…', style: TextStyle(color: p.textTertiary))),
        ]),
      );
    }

    final total = report.total;
    final cap = policy.totalLimit;
    final status = limitStatus(total, cap, policy.warnAt);
    final perDay = StorageTrend.bytesPerDay(_history);
    final daysLeft = StorageTrend.daysUntil(cap, total, perDay);
    final counted = [for (final d in kStores) if (d.counted && report.bytesOf(d.id) > 0) d];

    return Scaffold(
      backgroundColor: p.bg,
      body: RefreshIndicator(
        color: p.amber,
        onRefresh: _refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
          header,

          // ------------------------------------------------------------ overview
          PfPanel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                SizedBox(
                  width: 92,
                  height: 92,
                  child: Stack(alignment: Alignment.center, children: [
                    SizedBox(
                      width: 92,
                      height: 92,
                      child: CircularProgressIndicator(value: cap > 0 ? usedFraction(total, cap) : 0, strokeWidth: 9, backgroundColor: p.surface3, color: cap > 0 ? _statusColor(p, status) : p.amber),
                    ),
                    Text(cap > 0 ? '${(usedFraction(total, cap) * 100).round()}%' : formatBytes(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(formatBytes(total), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                    Text(cap > 0 ? 'of your ${formatBytes(cap)} cap' : 'used by Prompt Forge', style: TextStyle(fontSize: 13, color: p.textSecondary)),
                    const SizedBox(height: 6),
                    Text(_overviewLine(status, total, cap, policy), style: TextStyle(fontSize: 12.5, height: 1.35, fontWeight: FontWeight.w600, color: cap > 0 ? _statusColor(p, status) : p.textTertiary)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              if (counted.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 14,
                    child: Row(children: [
                      for (final d in counted) Expanded(flex: report.bytesOf(d.id).clamp(1, 1 << 40).toInt(), child: Container(color: _storeColor(d.id))),
                    ]),
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(spacing: 14, runSpacing: 6, children: [
                for (final d in counted)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 9, height: 9, decoration: BoxDecoration(color: _storeColor(d.id), shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text('${d.label} ${formatBytes(report.bytesOf(d.id))}', style: TextStyle(fontSize: 11.5, color: p.textSecondary)),
                  ]),
              ]),
              if (report.bytesOf('backups') > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Plus ${formatBytes(report.bytesOf('backups'))} of safety backups stored outside the app (not part of the cap).', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                ),
            ]),
          ),
          const SizedBox(height: 12),

          // ------------------------------------------------------------ the cap
          PfCard(
            onTap: () => _showLimit(context, null),
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(PfShape.r(12))), child: Icon(Icons.speed, color: p.amber, size: 21)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Whole-app cap', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(cap > 0 ? '${formatBytes(cap)} · ${kModeLabels[policy.totalMode]} · warns at ${policy.warnAt}%' : 'No cap. Tap to set the most space the app may use.', style: TextStyle(fontSize: 12, color: p.textTertiary)),
                ]),
              ),
              Icon(Icons.chevron_right, color: p.textTertiary),
            ]),
          ),
          const SizedBox(height: 12),

          // ------------------------------------------------------------ cleanable hint
          if (report.reclaimable >= kMB && report.reclaimable * 5 >= total) ...[
            PfCard(
              borderColor: p.amber.withValues(alpha: 0.5),
              onTap: () => _showClean(context),
              child: Row(children: [
                Icon(Icons.cleaning_services_outlined, color: p.amber),
                const SizedBox(width: 12),
                Expanded(child: Text('About ${formatBytes(report.reclaimable)} is old versions and deleted items. Tap to clean it up. Your prompts stay untouched.', style: const TextStyle(fontSize: 13, height: 1.4))),
              ]),
            ),
            const SizedBox(height: 12),
          ],

          // ------------------------------------------------------------ growth
          PfPanel(
            title: 'Growth',
            child: _Trend(history: _history, perDay: perDay, daysLeft: daysLeft, cap: cap),
          ),
          const SizedBox(height: 16),

          // ------------------------------------------------------------ stores
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('STORES', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: p.textTertiary)),
          ),
          for (final d in kStores)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _StoreCard(def: d, report: report, policy: policy, onLimit: () => _showLimit(context, d.id), onBiggest: () => _showBiggest(context, d), onClean: () => _showClean(context)),
            ),
          const SizedBox(height: 4),
          Text(
            'Sizes are real file sizes measured from your vault folder. Deleting a prompt moves it to the Trash, so the space comes back once the Trash is emptied. '
            '"Auto-clean" only ever removes old versions, deleted items and old backups. "Stop new items" never blocks editing what you already have.',
            style: TextStyle(fontSize: 11.5, height: 1.5, color: p.textTertiary),
          ),
        ]),
      ),
    );
  }

  String _overviewLine(String status, int total, int cap, StoragePolicy policy) {
    switch (status) {
      case 'full':
        return policy.totalMode == kModeBlock ? 'The cap is reached. New items are stopped until you free space.' : 'Over the cap by ${formatBytes(total - cap)}.';
      case 'warn':
        return '${formatBytes(cap - total)} left before the cap.';
      case 'ok':
        return '${formatBytes(cap - total)} free under your cap.';
      default:
        return 'Set a cap to keep the app within a size you choose.';
    }
  }

  // ------------------------------------------------------------ sheets

  void _showLimit(BuildContext context, String? store) {
    showPfSheet<void>(context, title: store == null ? 'Whole-app cap' : '${storeDef(store).label} limit', full: true, builder: (_) => _LimitSheet(store: store, onSave: _setPolicy));
  }

  void _showPlans(BuildContext context) {
    showPfSheet<void>(context, title: 'Storage plans', full: true, builder: (_) => _PlansSheet(onPick: _setPolicy));
  }

  void _showClean(BuildContext context) {
    showPfSheet<void>(context, title: 'Clean up', full: true, builder: (_) => const _CleanSheet());
  }

  void _showBiggest(BuildContext context, StoreDef d) {
    showPfSheet<void>(context, title: 'Biggest in ${d.label}', full: true, builder: (_) => _BiggestSheet(def: d));
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Growth chart
// ---------------------------------------------------------------------------------------------------------------------

class _Trend extends StatelessWidget {
  final Map<String, int> history;
  final double? perDay;
  final int? daysLeft;
  final int cap;
  const _Trend({required this.history, required this.perDay, required this.daysLeft, required this.cap});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    if (history.length < 2) {
      return Text('The growth chart fills in over the next days. Each day the app records one size.', style: TextStyle(fontSize: 12.5, height: 1.45, color: p.textTertiary));
    }
    final days = StorageTrend.lastDays(history, DateTime.now(), 14);
    var top = 1;
    for (final v in days) {
      if (v > top) top = v;
    }
    final rate = perDay;
    final String line;
    if (rate == null) {
      line = '';
    } else if (rate.abs() < 1024) {
      line = 'Stable. Almost no growth.';
    } else {
      line = '${rate > 0 ? 'Growing' : 'Shrinking'} about ${formatBytes(rate.abs().round())} a day.';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 64,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Container(
                  height: 6 + 58 * (days[i] / top),
                  decoration: BoxDecoration(color: i == days.length - 1 ? p.amber : p.amber.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Text('14 days ago', style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
        const Spacer(),
        Text('today', style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
      ]),
      if (line.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(line, style: TextStyle(fontSize: 12.5, color: p.textSecondary))),
      if (cap > 0 && daysLeft != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(daysLeft == 0 ? 'The cap is already reached.' : 'At this pace the cap is reached in about $daysLeft ${daysLeft == 1 ? 'day' : 'days'}.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: daysLeft! <= 14 ? p.amber : p.textSecondary)),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// One store
// ---------------------------------------------------------------------------------------------------------------------

class _StoreCard extends StatelessWidget {
  final StoreDef def;
  final StorageReport report;
  final StoragePolicy policy;
  final VoidCallback onLimit;
  final VoidCallback onBiggest;
  final VoidCallback onClean;
  const _StoreCard({required this.def, required this.report, required this.policy, required this.onLimit, required this.onBiggest, required this.onClean});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final used = report.bytesOf(def.id);
    final files = report.filesOf(def.id);
    final limit = policy.limitOf(def.id);
    final status = limitStatus(used, limit, policy.warnAt);
    final color = _storeColor(def.id);
    final total = report.total;
    final share = def.counted && total > 0 ? (used * 100 / total) : 0.0;
    final canBiggest = def.content || def.id == 'history' || def.id == 'trash';

    return PfCard(
      onTap: onLimit,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(PfShape.r(12))), child: Icon(_kStoreIcons[def.id] ?? Icons.folder_outlined, color: color, size: 21)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(def.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text('$files ${_unit(def.id, files)}', style: TextStyle(fontSize: 12, color: p.textTertiary)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(formatBytes(used), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            if (def.counted) Text(share < 0.1 && used > 0 ? '<0.1%' : '${share.toStringAsFixed(share < 10 ? 1 : 0)}%', style: TextStyle(fontSize: 11.5, color: p.textTertiary)) else Text('outside the app', style: TextStyle(fontSize: 11, color: p.textTertiary)),
          ]),
        ]),
        const SizedBox(height: 8),
        Text(def.blurb, style: TextStyle(fontSize: 12, height: 1.4, color: p.textSecondary)),
        const SizedBox(height: 10),
        if (limit > 0) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: usedFraction(used, limit), minHeight: 8, backgroundColor: p.surface3, color: _statusColor(p, status)),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text('${formatBytes(used)} of ${formatBytes(limit)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _statusColor(p, status)))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: p.surface3, borderRadius: BorderRadius.circular(8)),
              child: Text(kModeLabels[policy.modeOf(def.id)] ?? '', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.textSecondary)),
            ),
          ]),
        ] else
          Row(children: [
            Icon(Icons.tune, size: 15, color: p.textTertiary),
            const SizedBox(width: 6),
            Text('No limit. Tap to set one.', style: TextStyle(fontSize: 12, color: p.textTertiary)),
          ]),
        if (canBiggest || def.route != null || (def.reclaimable && used > 0))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 4, children: [
              if (canBiggest && used > 0) TextButton.icon(onPressed: onBiggest, icon: const Icon(Icons.format_list_numbered, size: 17), label: const Text('Biggest')),
              if (def.reclaimable && used > 0) TextButton.icon(onPressed: onClean, icon: const Icon(Icons.cleaning_services_outlined, size: 17), label: const Text('Clean')),
              if (def.route != null) TextButton.icon(onPressed: () => context.go(def.route!), icon: const Icon(Icons.open_in_new, size: 17), label: const Text('Open')),
            ]),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Limit sheet
// ---------------------------------------------------------------------------------------------------------------------

class _LimitSheet extends ConsumerStatefulWidget {
  /// A store id, or null for the whole-app cap.
  final String? store;
  final ValueChanged<StoragePolicy> onSave;
  const _LimitSheet({required this.store, required this.onSave});

  @override
  ConsumerState<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends ConsumerState<_LimitSheet> {
  static const List<int> _presets = [10 * kMB, 25 * kMB, 50 * kMB, 100 * kMB, 200 * kMB, 250 * kMB, 500 * kMB, kGB];

  late final StoragePolicy _start = ref.read(storagePolicyProvider);
  late int _limit = widget.store == null ? _start.totalLimit : _start.limitOf(widget.store!);
  late String _mode = widget.store == null ? _start.totalMode : _start.modeOf(widget.store!);
  late int _warnAt = _start.warnAt;
  final TextEditingController _custom = TextEditingController();
  String? _error;

  List<String> get _modes => widget.store == null ? const [kModeWarn, kModeClean, kModeBlock] : storeDef(widget.store!).modes;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _save() {
    final s = widget.store;
    var policy = _start.copyWith(warnAt: _warnAt);
    if (s == null) {
      policy = policy.copyWith(totalLimit: _limit, totalMode: _limit > 0 ? _mode : kModeWarn);
    } else {
      policy = policy.withLimit(s, _limit, mode: _mode);
    }
    widget.onSave(policy);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final report = ref.watch(storageReportProvider);
    final s = widget.store;
    final used = report == null ? 0 : (s == null ? report.total : report.bytesOf(s));
    final below = _limit > 0 && used > _limit;

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              s == null ? 'The most space Prompt Forge may use in total: every store except the safety backups kept outside the app.' : storeDef(s).blurb,
              style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary),
            ),
            const SizedBox(height: 6),
            Text('Using ${formatBytes(used)} right now.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.textSecondary)),
            const SizedBox(height: 14),
            Text('Limit', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.textSecondary)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              PfChip(label: 'No limit', selected: _limit == 0, color: p.amber, onTap: () => setState(() {
                    _limit = 0;
                    _custom.clear();
                    _error = null;
                  })),
              for (final v in _presets)
                PfChip(label: formatBytes(v).replaceAll('.0 ', ' '), selected: _limit == v, color: p.amber, onTap: () => setState(() {
                      _limit = v;
                      _custom.clear();
                      _error = null;
                    })),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _custom,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(labelText: 'Or type your own', hintText: 'e.g. 150 MB, 2 GB, 800 KB', errorText: _error),
              onChanged: (v) => setState(() {
                if (v.trim().isEmpty) {
                  _error = null;
                  return;
                }
                final b = parseSize(v);
                if (b == null) {
                  _error = 'Use a number with MB, GB or KB.';
                } else {
                  _error = null;
                  _limit = b;
                }
              }),
            ),
            if (_limit > 0)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Limit: ${formatBytes(_limit)}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.amber))),
            if (_limit > 0) ...[
              const SizedBox(height: 16),
              Text('When the limit is reached', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.textSecondary)),
              const SizedBox(height: 8),
              for (final m in _modes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: _mode == m ? p.amber.withValues(alpha: 0.12) : p.surface2,
                    borderRadius: BorderRadius.circular(PfShape.r(12)),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(PfShape.r(12)),
                      onTap: () => setState(() => _mode = m),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(PfShape.r(12)), border: Border.all(color: _mode == m ? p.amber : p.borderSubtle)),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(_mode == m ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: _mode == m ? p.amber : p.textTertiary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(kModeLabels[m] ?? m, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                              const SizedBox(height: 2),
                              Text(kModeHints[m] ?? '', style: TextStyle(fontSize: 12, height: 1.4, color: p.textTertiary)),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              if (below)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _mode == kModeClean
                        ? 'This is below what is used today. Old leftovers will be cleaned right after you save.'
                        : (_mode == kModeBlock ? 'This is below what is used today. New items will be stopped until you free space.' : 'This is below what is used today. You will see a warning.'),
                    style: TextStyle(fontSize: 12, height: 1.4, color: p.amber),
                  ),
                ),
            ],
            if (s == null) ...[
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Text('Warn me at $_warnAt%', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text))),
              ]),
              Slider(value: _warnAt.toDouble(), min: 50, max: 95, divisions: 9, onChanged: (v) => setState(() => _warnAt = v.round())),
            ],
          ]),
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
        child: Row(children: [
          PfBtn(label: 'Save', icon: Icons.check, primary: true, onPressed: _error != null ? null : _save),
          const SizedBox(width: 8),
          PfBtn(label: 'Cancel', onPressed: () => Navigator.pop(context)),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Plans
// ---------------------------------------------------------------------------------------------------------------------

class _PlansSheet extends ConsumerWidget {
  final ValueChanged<StoragePolicy> onPick;
  const _PlansSheet({required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final current = ref.watch(storagePolicyProvider);
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Text('A plan sets the whole-app cap and the limits of the big stores in one tap. You can change any single limit afterwards.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary)),
      const SizedBox(height: 12),
      for (final plan in kStoragePlans)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PfCard(
            borderColor: current.totalLimit == plan.policy.totalLimit && current.totalMode == plan.policy.totalMode ? p.amber : null,
            onTap: () {
              onPick(plan.policy.copyWith(warnAt: current.warnAt));
              Navigator.pop(context);
              toast(context, '${plan.label} applied.');
            },
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(plan.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 4),
              Text(plan.blurb, style: TextStyle(fontSize: 12.5, height: 1.4, color: p.textSecondary)),
              if (plan.policy.limits.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in plan.policy.limits.entries)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: p.surface3, borderRadius: BorderRadius.circular(8)),
                      child: Text('${storeDef(e.key).label} ${formatBytes(e.value).replaceAll('.0 ', ' ')}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.textSecondary)),
                    ),
                ]),
              ],
            ]),
          ),
        ),
      PfCard(
        onTap: () {
          onPick(StoragePolicy(warnAt: current.warnAt));
          Navigator.pop(context);
          toast(context, 'All limits removed.');
        },
        child: Row(children: [
          Icon(Icons.all_inclusive, color: p.textSecondary),
          const SizedBox(width: 12),
          const Expanded(child: Text('No limits', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Clean up
// ---------------------------------------------------------------------------------------------------------------------

class _CleanSheet extends ConsumerStatefulWidget {
  const _CleanSheet();

  @override
  ConsumerState<_CleanSheet> createState() => _CleanSheetState();
}

class _CleanSheetState extends ConsumerState<_CleanSheet> {
  int _keep = 3;
  bool _busy = false;

  Future<void> _run(String title, String message, String action, {int keep = 3, int? olderThanDays}) async {
    final ok = await confirmDialog(context, title: title, message: message, confirmLabel: 'Clean up', destructive: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    int freed = 0;
    try {
      freed = await ref.read(vaultProvider.notifier).reclaimStorage(action, keep: keep, olderThanDays: olderThanDays);
    } catch (_) {
      // reported below as nothing freed
    }
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, freed > 0 ? '${formatBytes(freed)} freed.' : 'Nothing to clean there.');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final r = ref.watch(storageReportProvider);
    final trash = r?.bytesOf('trash') ?? 0;
    final history = r?.bytesOf('history') ?? 0;
    final backups = r?.bytesOf('backups') ?? 0;

    Widget row(String id, String subtitle, List<Widget> actions) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PfCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(_kStoreIcons[id], color: _storeColor(id)),
                const SizedBox(width: 10),
                Expanded(child: Text(storeDef(id).label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                Text(formatBytes(r?.bytesOf(id) ?? 0), style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 6),
              Text(subtitle, style: TextStyle(fontSize: 12.5, height: 1.4, color: p.textSecondary)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ]),
          ),
        );

    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Text('Only leftovers are listed here. Your prompts, templates, patterns, shortcuts and chains are never touched.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary)),
      const SizedBox(height: 12),
      if (_busy) LinearProgressIndicator(color: p.amber, backgroundColor: p.surface3),
      row('trash', 'Deleted items waiting in the Trash. Removing them is permanent.', [
        PfBtn(label: 'Older than 7 days', onPressed: _busy || trash == 0 ? null : () => _run('Remove old deleted items?', 'Items deleted more than 7 days ago are removed for good.', 'trash', olderThanDays: 7)),
        PfBtn(label: 'Empty the Trash', icon: Icons.delete_forever_outlined, onPressed: _busy || trash == 0 ? null : () => _run('Empty the Trash?', 'Every deleted item is removed for good. This cannot be undone.', 'trash')),
      ]),
      row('history', 'Older saved versions of your prompts. The newest ones are kept, so you can still go back a little.', [
        for (final n in const [1, 3, 5, 10]) PfChip(label: 'Keep $n', selected: _keep == n, color: p.amber, onTap: () => setState(() => _keep = n)),
        PfBtn(label: 'Trim history', icon: Icons.content_cut, onPressed: _busy || history == 0 ? null : () => _run('Trim version history?', 'For every prompt only its newest $_keep saved ${_keep == 1 ? 'version stays' : 'versions stay'}. Older versions are removed for good.', 'history', keep: _keep)),
      ]),
      if (backups > 0)
        row('backups', 'Rolling backups kept outside the app. The newest one is kept.', [
          PfBtn(label: 'Keep only the newest', onPressed: _busy ? null : () => _run('Remove old backups?', 'Only the newest safety backup stays.', 'backups', keep: 1)),
        ]),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Biggest items
// ---------------------------------------------------------------------------------------------------------------------

class _BiggestSheet extends ConsumerStatefulWidget {
  final StoreDef def;
  const _BiggestSheet({required this.def});

  @override
  ConsumerState<_BiggestSheet> createState() => _BiggestSheetState();
}

class _BiggestSheetState extends ConsumerState<_BiggestSheet> {
  late final Future<List<(String, int)>> _future = _load();

  String _stem(String path) {
    final name = path.split('/').last;
    return name.endsWith('.md') ? name.substring(0, name.length - 3) : name;
  }

  Future<List<(String, int)>> _load() async {
    final vn = ref.read(vaultProvider.notifier);
    final items = await vn.largestInStore(widget.def.id);
    final data = ref.read(vaultProvider).data;
    var trashTitles = <String, String>{};
    if (widget.def.id == 'trash') {
      try {
        trashTitles = {for (final t in await vn.trashItems()) t.entryId: t.title.isEmpty ? t.originalName : t.title};
      } catch (_) {
        // names are a nicety; ids are shown instead
      }
    }
    String label(BigItem b) {
      switch (widget.def.id) {
        case 'history':
          final pr = data.prompts[b.path];
          return pr == null ? 'A deleted prompt' : pr.displayTitle;
        case 'trash':
          return trashTitles[b.path] ?? 'Deleted item';
        default:
          return _stem(b.path);
      }
    }

    return [for (final b in items) (label(b), b.bytes)];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return FutureBuilder<List<(String, int)>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Padding(padding: const EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: p.amber)));
        }
        final list = snap.data ?? const <(String, int)>[];
        if (list.isEmpty) {
          return Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 30), child: Text('Nothing here yet.', style: TextStyle(color: p.textTertiary)));
        }
        final top = list.first.$2 <= 0 ? 1 : list.first.$2;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(
            widget.def.id == 'history' ? 'Prompts with the most saved versions, by size.' : 'The biggest files in ${widget.def.label}.',
            style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary),
          ),
          const SizedBox(height: 12),
          for (final e in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(e.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                  const SizedBox(width: 8),
                  Text(formatBytes(e.$2), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _storeColor(widget.def.id))),
                ]),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(value: e.$2 / top, minHeight: 6, backgroundColor: p.surface3, color: _storeColor(widget.def.id)),
                ),
              ]),
            ),
        ]);
      },
    );
  }
}
