import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/nav_history.dart';
import '../../app/shell.dart';
import '../../core/util.dart';
import '../../data/vault/frontmatter.dart' show ParsedNote;
import '../../data/vault/vault_repository.dart' show TrashItem;
import '../../state/device_settings.dart';
import '../../state/trash_provider.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/pf_charts.dart';
import '../widgets/pf_chrome.dart';

// ---------------------------------------------------------------------------------------------------------------------
// Kinds
// ---------------------------------------------------------------------------------------------------------------------

const List<String> _kKinds = ['prompt', 'template', 'pattern', 'snippet', 'chain'];
const Color _kTeal = Color(0xFF2FB5B0);

class _KindInfo {
  final String label;
  final String plural;
  final IconData icon;
  final Color color;
  const _KindInfo(this.label, this.plural, this.icon, this.color);
}

_KindInfo _kindInfo(PfPalette p, String kind) {
  switch (kind) {
    case 'template':
      return _KindInfo('Template', 'Templates', Icons.web_asset_outlined, p.blue);
    case 'pattern':
      return _KindInfo('Pattern', 'Patterns', Icons.bubble_chart_outlined, p.violet);
    case 'snippet':
      return const _KindInfo('Shortcut', 'Shortcuts', Icons.bolt_outlined, _kTeal);
    case 'chain':
      return _KindInfo('Chain', 'Chains', Icons.account_tree_outlined, p.green);
    default:
      return _KindInfo('Prompt', 'Prompts', Icons.description_outlined, p.amber);
  }
}

class _Retention {
  final int days;
  final String label;
  final String hint;
  const _Retention(this.days, this.label, this.hint);
}

const List<_Retention> _kRetentions = [
  _Retention(7, '7 days', 'Keeps the Trash small'),
  _Retention(14, '14 days', 'Two weeks to change your mind'),
  _Retention(30, '30 days', 'Recommended'),
  _Retention(60, '60 days', 'Extra breathing room'),
  _Retention(90, '90 days', 'A full quarter'),
  _Retention(0, 'Never', 'Items stay until you empty the Trash yourself'),
];

// ---------------------------------------------------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------------------------------------------------

String _count(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

String _fmtSize(int chars) {
  if (chars < 1024) return '$chars B';
  if (chars < 1048576) return '${(chars / 1024).toStringAsFixed(1)} KB';
  return '${(chars / 1048576).toStringAsFixed(1)} MB';
}

String _dayLabel(int ts) {
  if (ts <= 0) return 'Unknown date';
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '$diff days ago';
  return Utils.formatDate(ts, withTime: false);
}

String _leftText(int days) => days <= 0 ? 'Expires today' : (days == 1 ? '1 day left' : '$days days left');

Color _leftColor(PfPalette p, int days) {
  if (days <= 3) return p.red;
  if (days <= 7) return p.amber;
  return p.textTertiary;
}

String _retentionLabel(int days) => days <= 0 ? 'never' : 'after $days days';

// ---------------------------------------------------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------------------------------------------------

/// The Trash section: every deleted prompt, template, pattern, shortcut and chain, with search, filters, previews,
/// one-tap restore, multi-select, swipe actions and an auto-delete setting.
class TrashScreen extends ConsumerStatefulWidget {
  const TrashScreen({super.key});

  @override
  ConsumerState<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends ConsumerState<TrashScreen> {
  final TextEditingController _search = TextEditingController();
  String _q = '';
  String _kind = 'all';
  String _sort = 'newest';
  bool _selectMode = false;
  bool _busy = false;
  final Set<String> _sel = <String>{};

  late final BackInterceptor _backFn = _onBackIntercept;

  VaultNotifier get _n => ref.read(vaultProvider.notifier);
  int get _days => ref.read(deviceSettingsProvider).trashDays;

  @override
  void initState() {
    super.initState();
    BackInterceptors.add(_backFn);
    _autoClean();
  }

  @override
  void dispose() {
    BackInterceptors.remove(_backFn);
    _search.dispose();
    super.dispose();
  }

  bool _onBackIntercept(String path) {
    if (path != '/trash' || !mounted) return false;
    if (_selectMode) {
      setState(_exitSelect);
      return true;
    }
    return false;
  }

  void _exitSelect() {
    _selectMode = false;
    _sel.clear();
  }

  /// Quietly removes what is older than the retention period (the same clean-up that runs when the vault opens).
  Future<void> _autoClean() async {
    final days = _days;
    if (days <= 0) return;
    try {
      final n = await _n.purgeTrashOlderThan(days);
      if (n > 0 && mounted) ref.invalidate(trashListProvider);
    } catch (_) {
      // housekeeping only
    }
  }

  void _snack(String message, {SnackBarAction? action}) {
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(content: Text(message), action: action, duration: const Duration(seconds: 4)));
  }

  // ------------------------------------------------------------------------------------------------ data

  List<TrashItem> _visible(List<TrashItem> all) {
    final q = _q.trim().toLowerCase();
    final out = all.where((t) {
      if (_kind != 'all' && t.kind != _kind) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) || t.preview.toLowerCase().contains(q) || t.originalName.toLowerCase().contains(q);
    }).toList();
    int byName(TrashItem a, TrashItem b) => a.title.toLowerCase().compareTo(b.title.toLowerCase());
    switch (_sort) {
      case 'oldest':
        out.sort((a, b) => a.deletedAt.compareTo(b.deletedAt));
        break;
      case 'az':
        out.sort(byName);
        break;
      case 'za':
        out.sort((a, b) => byName(b, a));
        break;
      case 'big':
        out.sort((a, b) => b.chars.compareTo(a.chars));
        break;
      case 'kind':
        out.sort((a, b) {
          final c = a.kind.compareTo(b.kind);
          return c != 0 ? c : b.deletedAt.compareTo(a.deletedAt);
        });
        break;
      default:
        out.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    }
    return out;
  }

  // ---------------------------------------------------------------------------------------------- actions

  Future<void> _restoreOne(TrashItem t) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? title;
    try {
      title = await _n.restoreFromTrash(t.entryId);
    } catch (_) {
      title = null;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sel.remove(t.entryId);
    });
    ref.invalidate(trashListProvider);
    if (title == null) {
      _snack('That item could not be restored.');
      return;
    }
    final canOpen = t.kind == 'prompt' && t.itemId.isNotEmpty;
    _snack(
      'Restored “$title”',
      action: canOpen
          ? SnackBarAction(
              label: 'Open',
              onPressed: () {
                if (mounted) openInEditor(context, ref, promptId: t.itemId);
              },
            )
          : null,
    );
  }

  Future<void> _restoreMany(List<TrashItem> items) async {
    if (_busy || items.isEmpty) return;
    if (items.length == 1) return _restoreOne(items.first);
    setState(() => _busy = true);
    var restored = 0;
    try {
      restored = (await _n.restoreManyFromTrash(items.map((e) => e.entryId).toList())).length;
    } catch (_) {
      restored = 0;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _exitSelect();
    });
    ref.invalidate(trashListProvider);
    final failed = items.length - restored;
    _snack(failed > 0 ? 'Restored $restored, $failed could not be restored.' : 'Restored ${_count(restored, 'item')}.');
  }

  Future<void> _deleteForever(List<TrashItem> items) async {
    if (_busy || items.isEmpty) return;
    final one = items.length == 1;
    final ok = await confirmDialog(
      context,
      title: one ? 'Delete forever?' : 'Delete ${items.length} items forever?',
      message: one ? '“${items.first.title}” will be removed for good. This cannot be undone.' : 'These ${items.length} items will be removed for good. This cannot be undone.',
      confirmLabel: 'Delete forever',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await _n.deleteManyFromTrash(items.map((e) => e.entryId).toList());
    } catch (_) {
      // reported through the refreshed list
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sel.removeAll(items.map((e) => e.entryId));
      if (_sel.isEmpty) _selectMode = false;
    });
    ref.invalidate(trashListProvider);
    _snack(one ? 'Deleted forever.' : '${_count(items.length, 'item')} deleted forever.');
  }

  Future<void> _emptyTrash(List<TrashItem> all) async {
    if (_busy || all.isEmpty) return;
    final parts = <String>[];
    for (final k in _kKinds) {
      final n = all.where((t) => t.kind == k).length;
      if (n > 0) parts.add('$n ${n == 1 ? _kindInfo(context.pf, k).label.toLowerCase() : _kindInfo(context.pf, k).plural.toLowerCase()}');
    }
    final ok = await confirmDialog(
      context,
      title: 'Empty the Trash?',
      message: '${parts.join(', ')} will be removed for good. This cannot be undone.',
      confirmLabel: 'Empty Trash',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await _n.emptyTrash();
    } catch (_) {
      // reported through the refreshed list
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _exitSelect();
    });
    ref.invalidate(trashListProvider);
    _snack('Trash emptied.');
  }

  Future<void> _copyText(TrashItem t) async {
    ParsedNote? note;
    try {
      note = await _n.readTrashNote(t.entryId);
    } catch (_) {
      note = null;
    }
    if (!mounted) return;
    final text = note?.body ?? '';
    if (text.trim().isEmpty) {
      toast(context, 'Nothing to copy.');
      return;
    }
    await copyToClipboard(context, text, message: 'Copied “${Utils.truncate(t.title, 40)}”');
  }

  Future<void> _retentionSheet(List<TrashItem> all) async {
    final current = _days;
    final picked = await showPfSheet<int>(
      context,
      title: 'Auto-delete',
      builder: (ctx) => _RetentionSheet(current: current),
    );
    if (picked == null || picked == current || !mounted) return;
    if (picked > 0) {
      final cutoff = Utils.nowMs() - picked * 86400000;
      final affected = all.where((t) => t.deletedAt > 0 && t.deletedAt < cutoff).length;
      if (affected > 0) {
        final ok = await confirmDialog(
          context,
          title: 'Remove older items now?',
          message: '${_count(affected, 'item')} in the Trash ${affected == 1 ? 'was' : 'were'} deleted more than $picked days ago and will be removed for good right away.',
          confirmLabel: 'Remove and apply',
          destructive: true,
        );
        if (!ok || !mounted) return;
      }
    }
    ref.read(deviceSettingsProvider.notifier).update(ref.read(deviceSettingsProvider).copyWith(trashDays: picked));
    int purged = 0;
    try {
      purged = await _n.purgeTrashOlderThan(picked);
    } catch (_) {
      purged = 0;
    }
    if (!mounted) return;
    ref.invalidate(trashListProvider);
    _snack(picked == 0 ? 'Auto-delete is off. The Trash keeps everything until you empty it.' : 'Auto-delete set to $picked days${purged > 0 ? ' · ${_count(purged, 'item')} removed' : ''}.');
  }

  Future<void> _preview(TrashItem t) async {
    final noteFuture = _n.readTrashNote(t.entryId);
    await showPfSheet<void>(
      context,
      full: true,
      builder: (ctx) => _PreviewSheet(
        item: t,
        retentionDays: _days,
        note: noteFuture,
        onRestore: () {
          Navigator.pop(ctx);
          _restoreOne(t);
        },
        onCopy: () => _copyText(t),
        onDelete: () {
          Navigator.pop(ctx);
          _deleteForever([t]);
        },
      ),
    );
  }

  void _toggle(TrashItem t) {
    setState(() {
      if (!_sel.remove(t.entryId)) _sel.add(t.entryId);
    });
  }

  // ----------------------------------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final days = ref.watch(deviceSettingsProvider.select((s) => s.trashDays));
    final async = ref.watch(trashListProvider);
    final all = async.valueOrNull;

    final header = PfPageHeader(
      title: 'Trash',
      subtitle: days == 0 ? 'Deleted items stay here until you empty the Trash. Restore anything with one tap.' : 'Deleted items rest here for $days days, then are removed for good. Restore anything with one tap.',
    );

    if (all == null) {
      return Scaffold(
        backgroundColor: p.bg,
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            header,
            Expanded(
              child: async.hasError
                  ? EmptyState(icon: Icons.error_outline, title: 'Could not read the Trash', body: '${async.error}', actionLabel: 'Try again', onAction: () => ref.invalidate(trashListProvider))
                  : const Center(child: CircularProgressIndicator()),
            ),
          ]),
        ),
      );
    }

    // forget selected items that are gone
    final ids = all.map((e) => e.entryId).toSet();
    _sel.removeWhere((e) => !ids.contains(e));

    final visible = _visible(all);
    final selected = all.where((t) => _sel.contains(t.entryId)).toList();
    final groupByDay = _sort == 'newest' || _sort == 'oldest';
    final expiring = days > 0 ? all.where((t) => (t.daysLeft(days) ?? 99) <= 3).length : 0;

    final rows = <Object>[];
    if (groupByDay) {
      String? last;
      for (final t in visible) {
        final label = _dayLabel(t.deletedAt);
        if (label != last) {
          rows.add(label);
          last = label;
        }
        rows.add(t);
      }
    } else {
      rows.addAll(visible);
    }

    final kindCounts = <String, int>{for (final k in _kKinds) k: all.where((t) => t.kind == k).length};

    return Scaffold(
      backgroundColor: p.bg,
      bottomNavigationBar: _selectMode
          ? _SelectionBar(
              count: _sel.length,
              total: visible.length,
              busy: _busy,
              onAll: () => setState(() {
                final allSelected = visible.isNotEmpty && visible.every((t) => _sel.contains(t.entryId));
                if (allSelected) {
                  _sel.clear();
                } else {
                  _sel.addAll(visible.map((t) => t.entryId));
                }
              }),
              onRestore: selected.isEmpty ? null : () => _restoreMany(selected),
              onDelete: selected.isEmpty ? null : () => _deleteForever(selected),
              onClose: () => setState(_exitSelect),
            )
          : null,
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              header,
              if (_busy) Padding(padding: const EdgeInsets.only(bottom: 12), child: ClipRRect(borderRadius: BorderRadius.circular(4), child: const LinearProgressIndicator(minHeight: 3))),
              if (all.isEmpty)
                _EmptyHero(days: days, onRetention: () => _retentionSheet(all))
              else ...[
                _Summary(
                  items: all,
                  days: days,
                  kindCounts: kindCounts,
                  busy: _busy,
                  onRestoreAll: () => _restoreMany(all),
                  onEmpty: () => _emptyTrash(all),
                  onRetention: () => _retentionSheet(all),
                ),
                if (expiring > 0) ...[
                  const SizedBox(height: 12),
                  _ExpiringBanner(
                    count: expiring,
                    onReview: () => setState(() {
                      _q = '';
                      _search.clear();
                      _kind = 'all';
                      _sort = 'oldest';
                    }),
                  ),
                ],
                const SizedBox(height: 14),
                SearchField(controller: _search, hint: 'Search the Trash…', onChanged: (v) => setState(() => _q = v)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 38,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    Padding(padding: const EdgeInsets.only(right: 8), child: PfChip(label: 'All · ${all.length}', color: p.amber, selected: _kind == 'all', onTap: () => setState(() => _kind = 'all'))),
                    for (final k in _kKinds)
                      if ((kindCounts[k] ?? 0) > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: PfChip(
                            label: '${_kindInfo(p, k).plural} · ${kindCounts[k]}',
                            icon: _kindInfo(p, k).icon,
                            color: _kindInfo(p, k).color,
                            selected: _kind == k,
                            onTap: () => setState(() => _kind = _kind == k ? 'all' : k),
                          ),
                        ),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Text('Sort', style: TextStyle(color: p.textTertiary, fontSize: 13)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PfSelect<String>(
                      value: _sort,
                      options: const [
                        MapEntry('newest', 'Recently deleted'),
                        MapEntry('oldest', 'Oldest first (expires first)'),
                        MapEntry('az', 'Title A–Z'),
                        MapEntry('za', 'Title Z–A'),
                        MapEntry('big', 'Largest first'),
                        MapEntry('kind', 'By type'),
                      ],
                      onChanged: (v) => setState(() => _sort = v),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: Text(
                      visible.length == all.length ? _count(all.length, 'item') : '${visible.length} of ${_count(all.length, 'item')}',
                      style: TextStyle(color: p.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: visible.isEmpty && !_selectMode
                        ? null
                        : () => setState(() {
                              if (_selectMode) {
                                _exitSelect();
                              } else {
                                _selectMode = true;
                              }
                            }),
                    icon: Icon(_selectMode ? Icons.close : Icons.checklist_rounded, size: 17),
                    label: Text(_selectMode ? 'Done' : 'Select'),
                  ),
                ]),
                const SizedBox(height: 2),
              ],
            ]),
          ),
        ),
        if (all.isNotEmpty && visible.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: EmptyState(
                icon: Icons.search_off,
                title: 'Nothing matches',
                body: 'No deleted item fits “${_q.trim()}”${_kind == 'all' ? '' : ' in ${_kindInfo(p, _kind).plural.toLowerCase()}'}.',
                actionLabel: 'Clear filters',
                onAction: () => setState(() {
                  _q = '';
                  _search.clear();
                  _kind = 'all';
                }),
              ),
            ),
          )
        else if (all.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            sliver: SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (c, i) {
                final row = rows[i];
                if (row is String) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                    child: Text(row.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: p.textTertiary)),
                  );
                }
                final t = row as TrashItem;
                final tile = _TrashTile(
                  item: t,
                  days: days,
                  selectMode: _selectMode,
                  selected: _sel.contains(t.entryId),
                  onTap: () => _selectMode ? _toggle(t) : _preview(t),
                  onLongPress: () {
                    if (_selectMode) {
                      _toggle(t);
                    } else {
                      setState(() {
                        _selectMode = true;
                        _sel.add(t.entryId);
                      });
                    }
                  },
                  onRestore: () => _restoreOne(t),
                  onMenu: (v) {
                    if (v == 'preview') _preview(t);
                    if (v == 'copy') _copyText(t);
                    if (v == 'delete') _deleteForever([t]);
                  },
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Dismissible(
                    key: ValueKey('trash-${t.entryId}'),
                    direction: _selectMode || _busy ? DismissDirection.none : DismissDirection.horizontal,
                    background: _SwipeBg(color: p.green, icon: Icons.restore_rounded, label: 'Restore', alignment: Alignment.centerLeft),
                    secondaryBackground: _SwipeBg(color: p.red, icon: Icons.delete_forever_outlined, label: 'Delete forever', alignment: Alignment.centerRight),
                    confirmDismiss: (dir) async {
                      if (dir == DismissDirection.startToEnd) {
                        await _restoreOne(t);
                      } else {
                        await _deleteForever([t]);
                      }
                      return false; // the list refreshes itself; the row disappears when the item is gone
                    },
                    child: tile,
                  ),
                );
              },
            ),
          ),
        if (all.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline, size: 15, color: p.textTertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Swipe right to restore, left to delete forever, or long-press to select several. The Trash lives in the .promptforge/trash folder of your vault, so it moves and backs up with it.',
                    style: TextStyle(fontSize: 11.5, height: 1.5, color: p.textTertiary),
                  ),
                ),
              ]),
            ),
          )
        else
          const SliverToBoxAdapter(child: SizedBox(height: 36)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Summary card
// ---------------------------------------------------------------------------------------------------------------------

class _Summary extends StatelessWidget {
  final List<TrashItem> items;
  final int days;
  final Map<String, int> kindCounts;
  final bool busy;
  final VoidCallback onRestoreAll;
  final VoidCallback onEmpty;
  final VoidCallback onRetention;
  const _Summary({required this.items, required this.days, required this.kindCounts, required this.busy, required this.onRestoreAll, required this.onEmpty, required this.onRetention});

  String _subline() {
    var chars = 0;
    for (final t in items) {
      chars += t.chars;
    }
    final size = _fmtSize(chars);
    if (days <= 0) return '$size · auto-delete is off';
    int? soonest;
    for (final t in items) {
      final left = t.daysLeft(days);
      if (left != null && (soonest == null || left < soonest)) soonest = left;
    }
    if (soonest == null) return size;
    return '$size · ${soonest <= 0 ? 'oldest item goes today' : (soonest == 1 ? 'oldest item goes tomorrow' : 'oldest item goes in $soonest days')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final present = [for (final k in _kKinds) if ((kindCounts[k] ?? 0) > 0) k];
    return PfPanel(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: p.red.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.delete_outline, size: 24, color: p.red),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_count(items.length, 'item'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
              const SizedBox(height: 2),
              Text(_subline(), style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 8,
            child: Row(children: [
              for (final k in present)
                Expanded(flex: kindCounts[k] ?? 1, child: Container(margin: const EdgeInsets.only(right: 2), color: _kindInfo(p, k).color)),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 6, children: [
          for (final k in present)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: _kindInfo(p, k).color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text('${kindCounts[k]} ${(kindCounts[k] ?? 0) == 1 ? _kindInfo(p, k).label : _kindInfo(p, k).plural}', style: TextStyle(fontSize: 12, color: p.textSecondary)),
            ]),
        ]),
        const SizedBox(height: 14),
        Material(
          color: p.surface2,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onRetention,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borderSubtle)),
              child: Row(children: [
                Icon(Icons.timer_outlined, size: 18, color: p.textSecondary),
                const SizedBox(width: 10),
                Text('Auto-delete', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text)),
                const Spacer(),
                Text(_retentionLabel(days), style: TextStyle(fontSize: 13, color: p.amber, fontWeight: FontWeight.w700)),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right, size: 18, color: p.textTertiary),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          PfBtn(label: 'Restore all', icon: Icons.restore_rounded, primary: true, onPressed: busy ? null : onRestoreAll),
          _DangerBtn(label: 'Empty Trash', onPressed: busy ? null : onEmpty),
        ]),
      ]),
    );
  }
}

class _DangerBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const _DangerBtn({required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: Material(
        color: p.red.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: p.red.withValues(alpha: 0.45))),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.delete_forever_outlined, size: 16, color: p.red),
              const SizedBox(width: 7),
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.red)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ExpiringBanner extends StatelessWidget {
  final int count;
  final VoidCallback onReview;
  const _ExpiringBanner({required this.count, required this.onReview});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(color: p.red.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.red.withValues(alpha: 0.35))),
      child: Row(children: [
        Icon(Icons.warning_amber_rounded, size: 20, color: p.red),
        const SizedBox(width: 10),
        Expanded(child: Text('${_count(count, 'item')} will be deleted for good within 3 days.', style: TextStyle(fontSize: 12.5, height: 1.35, color: p.text, fontWeight: FontWeight.w600))),
        TextButton(onPressed: onReview, child: Text('Review', style: TextStyle(color: p.red, fontWeight: FontWeight.w800))),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Empty state
// ---------------------------------------------------------------------------------------------------------------------

class _EmptyHero extends StatelessWidget {
  final int days;
  final VoidCallback onRetention;
  const _EmptyHero({required this.days, required this.onRetention});

  Widget _step(PfPalette p, IconData icon, Color c, String title, String body) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 34, height: 34, decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 18, color: c)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(body, style: TextStyle(fontSize: 12.5, height: 1.45, color: p.textTertiary)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return PfPanel(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: p.green.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, size: 36, color: p.green),
          ),
        ),
        const SizedBox(height: 14),
        const Center(child: Text('Trash is empty', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Deleted prompts, templates, patterns, shortcuts and chains will wait here, so a slip never costs you your work.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.5, color: p.textTertiary),
          ),
        ),
        const SizedBox(height: 6),
        _step(p, Icons.delete_outline, p.red, 'Delete without worry', 'Nothing is erased right away. Items move here together with their version history.'),
        _step(p, Icons.restore_rounded, p.green, 'Restore in one tap', 'Bring anything back exactly as it was, or open a prompt in the editor straight away.'),
        _step(p, Icons.timer_outlined, p.amber, days == 0 ? 'Kept until you empty it' : 'Cleaned up after $days days', days == 0 ? 'Auto-delete is off, so deleted items stay until you empty the Trash.' : 'Old items are removed automatically to keep your vault tidy.'),
        const SizedBox(height: 16),
        PfBtn(label: 'Auto-delete: ${_retentionLabel(days)}', icon: Icons.timer_outlined, onPressed: onRetention),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// List tile
// ---------------------------------------------------------------------------------------------------------------------

class _TrashTile extends StatelessWidget {
  final TrashItem item;
  final int days;
  final bool selectMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onRestore;
  final ValueChanged<String> onMenu;
  const _TrashTile({required this.item, required this.days, required this.selectMode, required this.selected, required this.onTap, required this.onLongPress, required this.onRestore, required this.onMenu});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final info = _kindInfo(p, item.kind);
    final left = item.daysLeft(days);
    final meta = <String>[
      if (item.deletedAt > 0) 'deleted ${Utils.timeAgo(item.deletedAt)}',
      if (item.words > 0) _count(item.words, 'word'),
      if (item.versionCount > 0) _count(item.versionCount, 'version'),
      _fmtSize(item.chars),
    ];
    return Material(
      color: selected ? p.amber.withValues(alpha: 0.09) : p.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: EdgeInsets.fromLTRB(12, 11, selectMode ? 12 : 2, 11),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: selected ? p.amber : p.borderSubtle)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: selectMode
                  ? Container(
                      key: const ValueKey('check'),
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      child: Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked, size: 24, color: selected ? p.amber : p.textTertiary),
                    )
                  : Container(
                      key: const ValueKey('kind'),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: info.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(11)),
                      child: Icon(info.icon, size: 20, color: info.color),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.title.isEmpty ? 'Untitled' : item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                if (item.preview.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(item.preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textSecondary)),
                ],
                const SizedBox(height: 7),
                Wrap(spacing: 6, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  PfPill(info.label, info.color),
                  if (left != null) PfPill(_leftText(left), _leftColor(p, left), icon: Icons.schedule),
                ]),
                const SizedBox(height: 6),
                Text(meta.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
              ]),
            ),
            if (!selectMode)
              Column(children: [
                IconButton(
                  tooltip: 'Restore',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.restore_rounded, color: p.green, size: 22),
                  onPressed: onRestore,
                ),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_vert, size: 20, color: p.textTertiary),
                  onSelected: onMenu,
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'preview', child: Text('Preview')),
                    const PopupMenuItem(value: 'copy', child: Text('Copy text')),
                    PopupMenuItem(value: 'delete', child: Text('Delete forever', style: TextStyle(color: p.red))),
                  ],
                ),
              ]),
          ]),
        ),
      ),
    );
  }
}

class _SwipeBg extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;
  final Alignment alignment;
  const _SwipeBg({required this.color, required this.icon, required this.label, required this.alignment});

  @override
  Widget build(BuildContext context) {
    final left = alignment == Alignment.centerLeft;
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (left) ...[Icon(icon, color: color), const SizedBox(width: 8)],
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13)),
        if (!left) ...[const SizedBox(width: 8), Icon(icon, color: color)],
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Selection bar
// ---------------------------------------------------------------------------------------------------------------------

class _SelectionBar extends StatelessWidget {
  final int count;
  final int total;
  final bool busy;
  final VoidCallback onAll;
  final VoidCallback? onRestore;
  final VoidCallback? onDelete;
  final VoidCallback onClose;
  const _SelectionBar({required this.count, required this.total, required this.busy, required this.onAll, required this.onRestore, required this.onDelete, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final allSelected = total > 0 && count >= total;
    return Material(
      color: p.raised,
      elevation: 8,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
        child: Row(children: [
          IconButton(tooltip: 'Cancel selection', icon: const Icon(Icons.close), onPressed: onClose),
          Expanded(child: Text(count == 0 ? 'Select items' : '$count selected', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5))),
          TextButton(onPressed: onAll, child: Text(allSelected ? 'None' : 'All')),
          const SizedBox(width: 4),
          PfBtn(label: 'Restore', icon: Icons.restore_rounded, primary: true, onPressed: busy ? null : onRestore),
          const SizedBox(width: 8),
          PfIconBtn(icon: Icons.delete_forever_outlined, tooltip: 'Delete forever', onPressed: busy || onDelete == null ? () {} : onDelete!),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Auto-delete sheet
// ---------------------------------------------------------------------------------------------------------------------

class _RetentionSheet extends StatelessWidget {
  final int current;
  const _RetentionSheet({required this.current});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Text('How long should deleted items stay in the Trash before they are removed for good?', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary)),
      ),
      for (final r in _kRetentions)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: r.days == current ? p.amber.withValues(alpha: 0.10) : p.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.pop(context, r.days),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: r.days == current ? p.amber : p.borderSubtle)),
                child: Row(children: [
                  Icon(r.days == current ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20, color: r.days == current ? p.amber : p.textTertiary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                      const SizedBox(height: 2),
                      Text(r.hint, style: TextStyle(fontSize: 12, color: p.textTertiary)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Preview sheet
// ---------------------------------------------------------------------------------------------------------------------

const int _kPreviewChars = 20000;
const List<String> _kDetailKeys = ['category', 'status', 'format', 'trigger', 'tags', 'description'];

class _PreviewSheet extends StatelessWidget {
  final TrashItem item;
  final int retentionDays;
  final Future<ParsedNote?> note;
  final VoidCallback onRestore;
  final VoidCallback onCopy;
  final VoidCallback onDelete;
  const _PreviewSheet({required this.item, required this.retentionDays, required this.note, required this.onRestore, required this.onCopy, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final info = _kindInfo(p, item.kind);
    final left = item.daysLeft(retentionDays);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 46, height: 46, decoration: BoxDecoration(color: info.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(13)), child: Icon(info.icon, size: 23, color: info.color)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.title.isEmpty ? 'Untitled' : item.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.25)),
                  const SizedBox(height: 4),
                  Text(item.originalName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.textTertiary, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              PfPill(info.label, info.color, icon: info.icon),
              if (item.deletedAt > 0) PfPill('Deleted ${Utils.formatDate(item.deletedAt)}', p.textSecondary, icon: Icons.delete_outline),
              if (left != null) PfPill(_leftText(left), _leftColor(p, left), icon: Icons.schedule),
              if (item.words > 0) PfPill(_count(item.words, 'word'), p.textSecondary, icon: Icons.notes),
              if (item.versionCount > 0) PfPill('${_count(item.versionCount, 'version')} kept', p.violet, icon: Icons.history),
              PfPill(_fmtSize(item.chars), p.textSecondary, icon: Icons.sd_storage_outlined),
            ]),
            const SizedBox(height: 16),
            FutureBuilder<ParsedNote?>(
              future: note,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: CircularProgressIndicator()));
                }
                final n = snap.data;
                if (n == null) {
                  return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('The saved text of this item could not be read, but it can still be restored.', style: TextStyle(color: p.textTertiary, fontSize: 13)));
                }
                final details = <MapEntry<String, String>>[];
                for (final k in _kDetailKeys) {
                  final v = n.meta[k];
                  if (v == null) continue;
                  final text = v is List ? v.join(', ') : '$v';
                  if (text.trim().isEmpty || text.length > 160) continue;
                  details.add(MapEntry(k[0].toUpperCase() + k.substring(1), text));
                }
                var body = n.body.trim();
                var cut = false;
                if (body.length > _kPreviewChars) {
                  body = body.substring(0, _kPreviewChars);
                  cut = true;
                }
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (details.isNotEmpty) ...[
                    for (final d in details) KeyValueRow(d.key, d.value),
                    const SizedBox(height: 10),
                  ],
                  if (body.isEmpty)
                    Text('This item has no text body.', style: TextStyle(color: p.textTertiary, fontSize: 13))
                  else
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxHeight: 340),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: p.editorBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderSubtle)),
                      child: SingleChildScrollView(
                        child: SelectableText(body, style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 12.5, height: 1.55, color: p.text)),
                      ),
                    ),
                  if (cut) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Showing the first $_kPreviewChars characters. Restore the item to see all of it.', style: TextStyle(fontSize: 11.5, color: p.textTertiary))),
                ]);
              },
            ),
          ]),
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
        child: Row(children: [
          Expanded(child: _SheetBtn(label: 'Restore', icon: Icons.restore_rounded, color: p.green, filled: true, onPressed: onRestore)),
          const SizedBox(width: 8),
          PfIconBtn(icon: Icons.content_copy_outlined, tooltip: 'Copy text', onPressed: onCopy),
          const SizedBox(width: 8),
          PfIconBtn(icon: Icons.delete_forever_outlined, tooltip: 'Delete forever', onPressed: onDelete),
        ]),
      ),
    ]);
  }
}

class _SheetBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool filled;
  final VoidCallback onPressed;
  const _SheetBtn({required this.label, required this.icon, required this.color, required this.filled, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? color : color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onPressed,
        child: SizedBox(
          height: 40,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 18, color: filled ? const Color(0xFF07120C) : color),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: filled ? const Color(0xFF07120C) : color)),
          ]),
        ),
      ),
    );
  }
}
