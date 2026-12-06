import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/nav_history.dart';
import '../../app/shell.dart';
import '../../core/util.dart';
import '../../data/vault/vault_repository.dart' show VaultData;
import '../../domain/engines/analyzer.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/diff_view.dart';
import '../widgets/pf_chrome.dart';

/// History & Versions: a compact prompt browser (only prompts that have history by default, grouped by day) and,
/// per prompt, a version timeline with scores, word diffs, compare-any-two, snapshots, notes, restore and clean-up.
class HistoryScreen extends ConsumerStatefulWidget {
  final String? initialPromptId;
  const HistoryScreen({super.key, this.initialPromptId});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

enum _HSort { recent, versions, az }

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  // ---- which prompt
  String? _promptId;
  bool _fromList = false;

  // ---- browse
  final _search = TextEditingController();
  String _q = '';
  bool? _onlyVersioned; // null = automatic (on when any prompt has history)
  _HSort _sort = _HSort.recent;
  int _shown = 25;

  // ---- detail
  final _vSearch = TextEditingController();
  String _vq = '';
  int? _open;
  bool _vsCurrent = false;
  bool _compare = false;
  final List<int> _picked = [];

  // ---- data + caches
  Future<Map<String, List<PromptVersion>>>? _all;
  final Map<String, int> _scoreCache = {};
  final Map<String, ({int added, int removed})> _diffCache = {};

  late final BackInterceptor _backFn = _onBackIntercept;

  @override
  void initState() {
    super.initState();
    _promptId = widget.initialPromptId;
    _load();
    BackInterceptors.add(_backFn);
  }

  @override
  void dispose() {
    BackInterceptors.remove(_backFn);
    _search.dispose();
    _vSearch.dispose();
    super.dispose();
  }

  void _load() => _all = ref.read(vaultProvider.notifier).allVersions();

  void _refresh() {
    setState(() {
      _scoreCache.clear();
      _diffCache.clear();
      _load();
    });
  }

  /// Back steps out of compare mode, then from a prompt back to the list, before leaving the screen.
  bool _onBackIntercept(String path) {
    if (path != '/history' || !mounted) return false;
    if (_compare) {
      setState(() {
        _compare = false;
        _picked.clear();
      });
      return true;
    }
    if (_promptId != null && _fromList) {
      setState(() {
        _promptId = null;
        _open = null;
      });
      return true;
    }
    return false;
  }

  void _select(String id) => setState(() {
        _promptId = id;
        _fromList = true;
        _open = null;
        _compare = false;
        _picked.clear();
        _vq = '';
        _vSearch.clear();
      });

  // ------------------------------------------------------------------ helpers

  int _score(PromptVersion v, String profileId) => _scoreCache.putIfAbsent('${v.promptId}-${v.versionNum}-${v.createdAt}', () => Analyzer.evaluate(v.body, profileId: profileId).overall);

  ({int added, int removed}) _diff(String key, String before, String after) => _diffCache.putIfAbsent(key, () => diffCounts(before, after));

  String _titleOf(Prompt x) {
    if (x.title.trim().isNotEmpty) return x.title.trim();
    final line = x.body.split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return line.isEmpty ? 'Untitled prompt' : 'Untitled · ${Utils.truncate(line, 40)}';
  }

  String _bucket(int ms) {
    final now = DateTime.now();
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return 'This week';
    if (diff < 31) return 'This month';
    return 'Earlier';
  }

  String _stamp(int ms) => DateTime.fromMillisecondsSinceEpoch(ms).toString().substring(0, 16);

  Widget _chip(PfPalette p, String label, bool on, VoidCallback onTap, {IconData? icon}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? p.amber.withValues(alpha: 0.16) : p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? p.amber.withValues(alpha: 0.8) : p.border)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 15, color: on ? p.amber : p.textSecondary), const SizedBox(width: 5)],
              Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: on ? p.amber : p.textSecondary)),
            ]),
          ),
        ),
      );

  Widget _stat(PfPalette p, IconData icon, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderSubtle)),
          child: Row(children: [
            Icon(icon, size: 18, color: p.amber),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: p.textTertiary)),
              ]),
            ),
          ]),
        ),
      );

  // ------------------------------------------------------------------ browse

  Widget _browse(PfPalette p, VaultData d) {
    return FutureBuilder<Map<String, List<PromptVersion>>>(
      future: _all,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final all = snap.data ?? const <String, List<PromptVersion>>{};
        final counts = {for (final e in all.entries) e.key: e.value.length};
        final withHist = counts.values.where((c) => c > 0).length;
        final total = counts.values.fold<int>(0, (a, b) => a + b);
        var lastSnap = 0;
        for (final l in all.values) {
          for (final v in l) {
            if (v.createdAt > lastSnap) lastSnap = v.createdAt;
          }
        }
        final onlyV = _onlyVersioned ?? withHist > 0;
        final q = _q.trim().toLowerCase();
        var list = d.prompts.values.where((x) {
          if (onlyV && (counts[x.id] ?? 0) == 0) return false;
          if (q.isEmpty) return true;
          return x.title.toLowerCase().contains(q) || x.body.toLowerCase().contains(q);
        }).toList();
        switch (_sort) {
          case _HSort.recent:
            list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          case _HSort.versions:
            list.sort((a, b) {
              final c = (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0);
              return c != 0 ? c : b.updatedAt.compareTo(a.updatedAt);
            });
          case _HSort.az:
            list.sort((a, b) => _titleOf(a).toLowerCase().compareTo(_titleOf(b).toLowerCase()));
        }
        final visible = list.take(_shown).toList();
        final items = <Object>[];
        String? lastBucket;
        for (final x in visible) {
          if (_sort == _HSort.recent) {
            final b = _bucket(x.updatedAt);
            if (b != lastBucket) {
              items.add(b);
              lastBucket = b;
            }
          }
          items.add(x);
        }

        Widget row(Prompt x) {
          final c = counts[x.id] ?? 0;
          final words = Utils.countWords(x.body);
          return InkWell(
            onTap: () => _select(x.id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borderSubtle))),
              child: Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c > 0 ? p.amber.withValues(alpha: 0.14) : p.surface3, borderRadius: BorderRadius.circular(10)),
                  child: c > 0 ? Text('$c', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: p.amber)) : Icon(Icons.remove, size: 16, color: p.textTertiary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_titleOf(x), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 1),
                    Text('${c == 0 ? 'No versions' : '$c version${c == 1 ? '' : 's'}'} · ${Utils.timeAgo(x.updatedAt)} · $words words', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                  ]),
                ),
                Icon(Icons.chevron_right, size: 20, color: p.textTertiary),
              ]),
            ),
          );
        }

        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const PfPageHeader(title: 'History & Versions', subtitle: 'Every saved snapshot of your prompts: compare, restore, clean up.'),
                Row(children: [
                  _stat(p, Icons.history, loading ? '…' : '$withHist', 'with history'),
                  const SizedBox(width: 8),
                  _stat(p, Icons.layers_outlined, loading ? '…' : '$total', 'versions'),
                  const SizedBox(width: 8),
                  _stat(p, Icons.schedule, loading ? '…' : (lastSnap == 0 ? '—' : Utils.timeAgo(lastSnap)), 'last snapshot'),
                ]),
                const SizedBox(height: 12),
                SearchField(controller: _search, hint: 'Search ${d.prompts.length} prompts…', onChanged: (v) => setState(() {
                      _q = v;
                      _shown = 25;
                    })),
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    _chip(p, 'With history', onlyV, () => setState(() => _onlyVersioned = true), icon: Icons.history),
                    _chip(p, 'All prompts', !onlyV, () => setState(() => _onlyVersioned = false)),
                    Container(width: 1, height: 22, margin: const EdgeInsets.only(right: 8, top: 6), color: p.border),
                    _chip(p, 'Recent', _sort == _HSort.recent, () => setState(() => _sort = _HSort.recent)),
                    _chip(p, 'Most versions', _sort == _HSort.versions, () => setState(() => _sort = _HSort.versions)),
                    _chip(p, 'A–Z', _sort == _HSort.az, () => setState(() => _sort = _HSort.az)),
                  ]),
                ),
                const SizedBox(height: 12),
                if (!loading && withHist == 0)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.amber.withValues(alpha: 0.35))),
                    child: Text('No snapshots yet. Open a prompt in the editor and choose “Save version…”, or pick a prompt below and tap “Save snapshot”.', style: TextStyle(fontSize: 12.5, color: p.textSecondary, height: 1.4)),
                  ),
              ]),
            ),
          ),
          if (items.isEmpty)
            SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(24), child: EmptyState(icon: Icons.history, title: loading ? 'Loading history…' : (d.prompts.isEmpty ? 'No prompts yet' : 'No prompts match'), body: loading ? 'Reading your saved versions.' : 'Try “All prompts” or clear the search.')))
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: DecoratedSliver(
                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final it = items[i];
                    if (it is String) {
                      return Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 6), child: Text(it.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: p.textTertiary)));
                    }
                    return row(it as Prompt);
                  },
                ),
              ),
            ),
          if (list.length > _shown)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: OutlinedButton(onPressed: () => setState(() => _shown += 25), child: Text('Show ${list.length - _shown > 25 ? 25 : list.length - _shown} more  (${list.length - _shown} left)')),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ]);
      },
    );
  }

  // ------------------------------------------------------------------ detail actions

  Future<void> _snapshot(Prompt prompt) async {
    final note = await textPrompt(context, title: 'Save snapshot', label: 'Note (optional), e.g. “before the rewrite”', initial: '');
    if (note == null) return;
    await ref.read(vaultProvider.notifier).createVersion(prompt.id, note: note);
    if (!mounted) return;
    _refresh();
    toast(context, 'Snapshot saved');
  }

  Future<void> _editNote(Prompt prompt, PromptVersion v) async {
    final n = await textPrompt(context, title: 'Note for v${v.versionNum}', label: 'What changed in this version?', initial: v.note, maxLines: 3);
    if (n == null) return;
    await ref.read(vaultProvider.notifier).updateVersionNote(prompt.id, v.versionNum, n);
    if (mounted) _refresh();
  }

  Future<void> _keepLatest(Prompt prompt, List<PromptVersion> versionsDesc) async {
    final n = await showPfSheet<int>(
      context,
      title: 'Keep only the latest…',
      builder: (ctx) => ListView(shrinkWrap: true, children: [
        for (final k in const [3, 5, 10, 20])
          ListTile(
            enabled: versionsDesc.length > k,
            leading: const Icon(Icons.cleaning_services_outlined),
            title: Text('Latest $k versions'),
            subtitle: Text(versionsDesc.length > k ? '${versionsDesc.length - k} older ${versionsDesc.length - k == 1 ? 'version is' : 'versions are'} deleted' : 'You only have ${versionsDesc.length}'),
            onTap: () => Navigator.pop(ctx, k),
          ),
      ]),
    );
    if (n == null || !mounted) return;
    final old = versionsDesc.skip(n).toList();
    final ok = await confirmDialog(context, title: 'Delete ${old.length} older version${old.length == 1 ? '' : 's'}?', message: 'The latest $n are kept. This can’t be undone.', confirmLabel: 'Delete', destructive: true);
    if (!ok) return;
    final vn = ref.read(vaultProvider.notifier);
    for (final v in old) {
      await vn.deleteVersion(prompt.id, v.versionNum);
    }
    if (mounted) {
      _refresh();
      toast(context, 'Deleted ${old.length} older version${old.length == 1 ? '' : 's'}');
    }
  }

  Future<void> _deleteAll(Prompt prompt, List<PromptVersion> versions) async {
    final ok = await confirmDialog(context, title: 'Delete all ${versions.length} versions?', message: 'The prompt itself is kept; only its snapshots are removed.', confirmLabel: 'Delete all', destructive: true);
    if (!ok) return;
    final vn = ref.read(vaultProvider.notifier);
    for (final v in versions) {
      await vn.deleteVersion(prompt.id, v.versionNum);
    }
    if (mounted) {
      _refresh();
      toast(context, 'History cleared');
    }
  }

  String _markdown(Prompt prompt, List<PromptVersion> versionsDesc) {
    final b = StringBuffer('# ${_titleOf(prompt)} — version history\n\n');
    for (final v in versionsDesc) {
      b.writeln('## v${v.versionNum} · ${_stamp(v.createdAt)}${v.note.isEmpty ? '' : ' — ${v.note}'}\n');
      b.writeln('```text');
      b.writeln(v.body);
      b.writeln('```\n');
    }
    return b.toString();
  }

  Future<void> _showCompare(Prompt prompt, List<PromptVersion> versionsDesc, String profileId) async {
    final a = versionsDesc.firstWhere((v) => v.versionNum == _picked.first);
    final b = versionsDesc.firstWhere((v) => v.versionNum == _picked.last);
    final older = a.versionNum <= b.versionNum ? a : b;
    final newer = identical(older, a) ? b : a;
    final counts = diffCounts(older.body, newer.body);
    final so = _score(older, profileId);
    final sn = _score(newer, profileId);
    final wo = Utils.countWords(older.body);
    final wn = Utils.countWords(newer.body);
    await showPfSheet<void>(
      context,
      title: 'v${older.versionNum}  →  v${newer.versionNum}',
      full: true,
      builder: (ctx) {
        final p = ctx.pf;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            StatusBadge('+${counts.added} words', p.green),
            StatusBadge('−${counts.removed} words', p.red),
            StatusBadge('$wo → $wn words', p.blue),
            StatusBadge('score $so → $sn (${sn - so >= 0 ? '+' : ''}${sn - so})', sn >= so ? p.green : p.red),
          ]),
          const SizedBox(height: 12),
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderSubtle)), child: DiffView(before: older.body, after: newer.body)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(icon: const Icon(Icons.copy, size: 16), label: Text('Copy v${newer.versionNum}'), onPressed: () => copyToClipboard(ctx, newer.body)),
            OutlinedButton.icon(icon: const Icon(Icons.copy, size: 16), label: Text('Copy v${older.versionNum}'), onPressed: () => copyToClipboard(ctx, older.body)),
          ]),
        ]);
      },
    );
  }

  // ------------------------------------------------------------------ detail

  Widget _detail(PfPalette p, VaultState vault, Prompt prompt) {
    final vn = ref.read(vaultProvider.notifier);
    final profileId = vault.data.settings.scoringProfile;
    return FutureBuilder<Map<String, List<PromptVersion>>>(
      future: _all,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        final versions = [...(snap.data?[prompt.id] ?? const <PromptVersion>[])]..sort((a, b) => b.versionNum.compareTo(a.versionNum));
        final vq = _vq.trim().toLowerCase();
        final shown = vq.isEmpty ? versions : versions.where((v) => v.note.toLowerCase().contains(vq) || v.body.toLowerCase().contains(vq) || 'v${v.versionNum}' == vq).toList();

        // flatten with day headers
        final items = <Object>[];
        String? lastDay;
        for (final v in shown) {
          final day = _bucket(v.createdAt) == 'Today' || _bucket(v.createdAt) == 'Yesterday' ? _bucket(v.createdAt) : _stamp(v.createdAt).substring(0, 10);
          if (day != lastDay) {
            items.add(day);
            lastDay = day;
          }
          items.add(v);
        }

        Widget versionRow(PromptVersion v) {
          final idx = versions.indexOf(v);
          final older = idx + 1 < versions.length ? versions[idx + 1] : null;
          final open = _open == v.versionNum && !_compare;
          final before = _vsCurrent ? v.body : (older?.body ?? '');
          final after = _vsCurrent ? prompt.body : v.body;
          final counts = _diff('${v.versionNum}|$_vsCurrent|${prompt.updatedAt}|${older?.versionNum}', before, after);
          final score = _score(v, profileId);
          final delta = older == null ? null : score - _score(older, profileId);
          final picked = _picked.contains(v.versionNum);
          final words = Utils.countWords(v.body);
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(color: picked ? p.amber.withValues(alpha: 0.07) : p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: picked ? p.amber : p.borderSubtle)),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(
                onTap: () {
                  if (_compare) {
                    setState(() {
                      if (picked) {
                        _picked.remove(v.versionNum);
                      } else if (_picked.length < 2) {
                        _picked.add(v.versionNum);
                      } else {
                        _picked
                          ..removeAt(0)
                          ..add(v.versionNum);
                      }
                    });
                  } else {
                    setState(() => _open = open ? null : v.versionNum);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      if (_compare) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(picked ? Icons.check_circle : Icons.radio_button_unchecked, size: 20, color: picked ? p.amber : p.textTertiary)),
                      StatusBadge('v${v.versionNum}', p.amber),
                      const SizedBox(width: 8),
                      Expanded(child: Text(v.note.isEmpty ? 'No note' : v.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: v.note.isEmpty ? p.textTertiary : p.text))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: scoreColor(context, score).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                        child: Text('$score${delta == null || delta == 0 ? '' : ' ${delta > 0 ? '▲' : '▼'}${delta.abs()}'}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: scoreColor(context, score), fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
                      ),
                    ]),
                    const SizedBox(height: 5),
                    Row(children: [
                      Text('${Utils.timeAgo(v.createdAt)} · $words words', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                      const Spacer(),
                      Text('+${counts.added}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.green, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
                      const SizedBox(width: 8),
                      Text('−${counts.removed}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.red, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
                      if (!_compare) Icon(open ? Icons.expand_less : Icons.expand_more, size: 18, color: p.textTertiary),
                    ]),
                  ]),
                ),
              ),
              if (open)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Divider(height: 1, color: p.borderSubtle),
                    const SizedBox(height: 10),
                    Text(_vsCurrent ? 'Changes needed to reach the current text' : 'Changes since the previous version', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                    const SizedBox(height: 6),
                    DiffView(before: before, after: after),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      OutlinedButton.icon(icon: const Icon(Icons.copy, size: 16), label: const Text('Copy'), onPressed: () => copyToClipboard(context, v.body)),
                      OutlinedButton.icon(icon: const Icon(Icons.edit_note, size: 18), label: const Text('Note'), onPressed: () => _editNote(prompt, v)),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.note_add_outlined, size: 16),
                        label: const Text('Open as new'),
                        onPressed: () => openInEditor(context, ref, seedBody: v.body, seedTitle: '${v.title.isEmpty ? prompt.displayTitle : v.title} (v${v.versionNum})'),
                      ),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.restore, size: 16),
                        label: const Text('Restore'),
                        onPressed: () async {
                          final ok = await confirmDialog(context, title: 'Restore v${v.versionNum}?', message: 'The current text is replaced. It is saved as a version first, so nothing is lost.', confirmLabel: 'Restore');
                          if (!ok) return;
                          await vn.restoreVersion(prompt.id, v.versionNum);
                          if (mounted) {
                            _refresh();
                            toast(context, 'Restored v${v.versionNum}');
                          }
                        },
                      ),
                      TextButton.icon(
                        icon: Icon(Icons.delete_outline, size: 16, color: p.red),
                        label: Text('Delete', style: TextStyle(color: p.red)),
                        onPressed: () async {
                          final ok = await confirmDialog(context, title: 'Delete v${v.versionNum}?', message: 'Only this snapshot is removed.', confirmLabel: 'Delete', destructive: true);
                          if (!ok) return;
                          await vn.deleteVersion(prompt.id, v.versionNum);
                          if (mounted) {
                            setState(() => _open = null);
                            _refresh();
                          }
                        },
                      ),
                    ]),
                  ]),
                ),
            ]),
          );
        }

        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (_fromList)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.arrow_back, size: 18),
                      label: const Text('All prompts'),
                      onPressed: () => setState(() {
                        _promptId = null;
                        _open = null;
                        _compare = false;
                        _picked.clear();
                      }),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_titleOf(prompt), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text('${versions.length} saved version${versions.length == 1 ? '' : 's'} · ${Utils.countWords(prompt.body)} words now · edited ${Utils.timeAgo(prompt.updatedAt)}', style: TextStyle(color: p.textSecondary, fontSize: 12)),
                      ]),
                    ),
                    TextButton(onPressed: () => openInEditor(context, ref, promptId: prompt.id), child: const Text('Open')),
                  ]),
                ),
                if (versions.length >= 2) _ScoreSpark(versions: versions.reversed.toList(), profileId: profileId, score: _score),
                const SizedBox(height: 12),
                SizedBox(
                  height: 34,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    _chip(p, 'Save snapshot', false, () => _snapshot(prompt), icon: Icons.add_a_photo_outlined),
                    if (versions.length >= 2)
                      _chip(p, 'Compare', _compare, () => setState(() {
                            _compare = !_compare;
                            _picked.clear();
                            _open = null;
                          }), icon: Icons.compare_arrows),
                    if (versions.isNotEmpty) _chip(p, _vsCurrent ? 'Diff: vs current' : 'Diff: vs previous', _vsCurrent, () => setState(() => _vsCurrent = !_vsCurrent), icon: Icons.difference_outlined),
                    if (versions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: PopupMenuButton<String>(
                          tooltip: 'More',
                          onSelected: (v) {
                            switch (v) {
                              case 'md':
                                copyToClipboard(context, _markdown(prompt, versions), message: 'History copied as Markdown');
                              case 'keep':
                                _keepLatest(prompt, versions);
                              case 'clear':
                                _deleteAll(prompt, versions);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'md', child: Text('Copy history as Markdown')),
                            PopupMenuItem(value: 'keep', child: Text('Keep only the latest…')),
                            PopupMenuItem(value: 'clear', child: Text('Delete all versions')),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.border)),
                            child: Icon(Icons.more_horiz, size: 18, color: p.textSecondary),
                          ),
                        ),
                      ),
                  ]),
                ),
                if (versions.length > 6) ...[
                  const SizedBox(height: 10),
                  SearchField(controller: _vSearch, hint: 'Search notes and text in ${versions.length} versions…', onChanged: (v) => setState(() => _vq = v)),
                ],
                if (_compare)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_picked.isEmpty ? 'Compare mode: tap two versions.' : _picked.length == 1 ? 'Pick one more version to compare with v${_picked.first}.' : 'Ready: tap “Compare v${_picked.first} ↔ v${_picked.last}” below.', style: TextStyle(fontSize: 12.5, color: p.amber)),
                  ),
                const SizedBox(height: 12),
              ]),
            ),
          ),
          if (versions.isEmpty)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: EmptyState(icon: Icons.history_toggle_off, title: 'No versions yet', body: 'Tap “Save snapshot” above, or use “Save version…” in the editor menu.')))
          else if (shown.isEmpty)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: EmptyState(icon: Icons.search_off, title: 'No match', body: 'No version matches that search.')))
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, _compare ? 96 : 32),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (c, i) {
                  final it = items[i];
                  if (it is String) {
                    return Padding(padding: const EdgeInsets.fromLTRB(2, 4, 2, 8), child: Text(it.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: p.textTertiary)));
                  }
                  return versionRow(it as PromptVersion);
                },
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
    final prompt = _promptId == null ? null : d.prompts[_promptId];

    Widget? bar;
    if (prompt != null && _compare) {
      bar = SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.border))),
          child: Row(children: [
            TextButton(onPressed: () => setState(() {
                  _compare = false;
                  _picked.clear();
                }), child: const Text('Cancel')),
            const Spacer(),
            FilledButton.icon(
              icon: const Icon(Icons.compare_arrows, size: 18),
              label: Text(_picked.length == 2 ? 'Compare v${_picked.first} ↔ v${_picked.last}' : 'Pick ${2 - _picked.length} more'),
              onPressed: _picked.length == 2
                  ? () async {
                      final versions = [...((await _all)?[prompt.id] ?? const <PromptVersion>[])]..sort((a, b) => b.versionNum.compareTo(a.versionNum));
                      if (mounted) await _showCompare(prompt, versions, d.settings.scoringProfile);
                    }
                  : null,
            ),
          ]),
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.bg,
      bottomNavigationBar: bar,
      body: prompt == null ? _browse(p, d) : _detail(p, vault, prompt),
    );
  }
}

/// "Score across versions": one bar per saved version coloured by its Analyzer score, with the net change.
class _ScoreSpark extends StatelessWidget {
  final List<PromptVersion> versions; // oldest first
  final String profileId;
  final int Function(PromptVersion, String) score;
  const _ScoreSpark({required this.versions, required this.profileId, required this.score});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final scores = [for (final v in versions) score(v, profileId)];
    final net = scores.last - scores.first;
    final netLabel = net > 0 ? '+$net' : (net == 0 ? '±0' : '$net');
    final netColor = net > 0 ? p.green : (net < 0 ? p.red : p.textTertiary);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Score across versions', style: TextStyle(color: p.textTertiary, fontSize: 12))),
            Text('$netLabel since v${versions.first.versionNum}', style: TextStyle(color: netColor, fontSize: 12, fontWeight: FontWeight.w700, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < scores.length; i++)
                Expanded(
                  child: Tooltip(
                    message: 'v${versions[i].versionNum}: ${scores[i]}/100${i > 0 ? ' (${scores[i] - scores[i - 1] >= 0 ? '+' : ''}${scores[i] - scores[i - 1]})' : ''}',
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      height: 36 * (scores[i] < 6 ? 6 : scores[i]) / 100,
                      decoration: BoxDecoration(color: scoreColor(context, scores[i]), borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
