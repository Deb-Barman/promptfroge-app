import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/shell.dart';
import '../../core/date_parse.dart';
import '../../core/util.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/fill_variables.dart';
import '../widgets/pf_chrome.dart';
import '../widgets/prompt_preview.dart';

enum _Kind { prompts, templates, patterns, chains, history }

const Map<_Kind, String> _kindLabel = {
  _Kind.prompts: 'Prompts',
  _Kind.templates: 'Templates',
  _Kind.patterns: 'Patterns',
  _Kind.chains: 'Chains',
  _Kind.history: 'Versions',
};

const Map<_Kind, IconData> _kindIcon = {
  _Kind.prompts: Icons.article_outlined,
  _Kind.templates: Icons.dashboard_customize_outlined,
  _Kind.patterns: Icons.extension_outlined,
  _Kind.chains: Icons.account_tree_outlined,
  _Kind.history: Icons.history,
};

Color _kindColor(PfPalette p, _Kind k) {
  switch (k) {
    case _Kind.prompts:
      return p.amber;
    case _Kind.templates:
      return p.blue;
    case _Kind.patterns:
      return p.violet;
    case _Kind.chains:
      return p.green;
    case _Kind.history:
      return p.red;
  }
}

class _Hit {
  final _Kind kind;
  final String id;
  final String? promptId;
  final String title;
  final String haystack;
  final int ts;
  final int size;
  const _Hit(this.kind, this.id, this.title, this.haystack, this.ts, this.size, {this.promptId});
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _dayLabel(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} ${kMonthNames[d.month - 1].substring(0, 3)} ${d.year}';
String _hhmm(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// "Search by date": everything you created or changed on a day or across a range, across every content type,
/// with quick presets, an activity strip for the last 30 days, created/updated basis, text filter and export.
class DateSearchScreen extends ConsumerStatefulWidget {
  const DateSearchScreen({super.key});

  @override
  ConsumerState<DateSearchScreen> createState() => _DateSearchScreenState();
}

class _DateSearchScreenState extends ConsumerState<DateSearchScreen> {
  final _fromCtl = TextEditingController();
  final _toCtl = TextEditingController();
  final _filterCtl = TextEditingController();

  late DateTime _from;
  late DateTime _to;
  bool _range = false;
  String? _preset = 'today';
  String _basis = 'updated'; // updated | created | either
  String _sort = 'newest';
  String _filter = '';
  final Set<_Kind> _types = {..._Kind.values};
  String? _error;
  bool _busy = false;

  List<_Hit> _hits = const [];
  Map<_Kind, int> _counts = const {};
  List<int> _activity = List<int>.filled(30, 0);
  Map<String, List<PromptVersion>>? _versions;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    final today = _day(DateTime.now());
    _from = today;
    _to = today;
    _syncFields();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run();
    });
  }

  @override
  void dispose() {
    _fromCtl.dispose();
    _toCtl.dispose();
    _filterCtl.dispose();
    super.dispose();
  }

  void _syncFields() {
    _fromCtl.text = dateToFlexibleText(_from);
    _toCtl.text = dateToFlexibleText(_to);
  }

  void _applyPreset(String id) {
    final today = _day(DateTime.now());
    switch (id) {
      case 'today':
        _from = today;
        _to = today;
      case 'yesterday':
        _from = today.subtract(const Duration(days: 1));
        _to = _from;
      case '7':
        _from = today.subtract(const Duration(days: 6));
        _to = today;
      case '30':
        _from = today.subtract(const Duration(days: 29));
        _to = today;
      case 'month':
        _from = DateTime(today.year, today.month, 1);
        _to = today;
      case 'lastmonth':
        _from = DateTime(today.year, today.month - 1, 1);
        _to = DateTime(today.year, today.month, 0);
      case 'year':
        _from = DateTime(today.year, 1, 1);
        _to = today;
    }
    setState(() {
      _preset = id;
      _range = _from != _to;
      _error = null;
      _syncFields();
    });
    _run();
  }

  void _pickBar(int i) {
    final day = _day(DateTime.now()).subtract(Duration(days: 29 - i));
    setState(() {
      _from = day;
      _to = day;
      _range = false;
      _preset = null;
      _error = null;
      _syncFields();
    });
    _run();
  }

  Future<void> _pick(bool isFrom) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: isFrom ? _from : _to,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (d == null) return;
    setState(() {
      if (isFrom) {
        _from = _day(d);
        if (!_range || _to.isBefore(_from)) _to = _from;
      } else {
        _to = _day(d);
      }
      _preset = null;
      _syncFields();
    });
    _run();
  }

  void _submitText() {
    final f = parseFlexibleDate(_fromCtl.text);
    final t = _range ? parseFlexibleDate(_toCtl.text) : f;
    if (f == null || t == null) {
      setState(() => _error = 'That date was not understood. Try “12 September 2026”, “today” or “12/9/2026”.');
      return;
    }
    setState(() {
      _from = _day(f);
      _to = _day(t);
      _preset = null;
      _error = null;
    });
    _run();
  }

  int _tsFor(int created, int updated, int start, int end) {
    bool inR(int t) => t >= start && t <= end;
    switch (_basis) {
      case 'created':
        return inR(created) ? created : -1;
      case 'either':
        if (inR(updated)) return updated;
        return inR(created) ? created : -1;
      default:
        return inR(updated) ? updated : -1;
    }
  }

  Future<void> _run() async {
    if (_to.isBefore(_from)) {
      setState(() => _error = 'The end date is before the start date. Swap them?');
      return;
    }
    final d = ref.read(vaultProvider).data;
    setState(() {
      _busy = true;
      _error = null;
    });
    if (_types.contains(_Kind.history) && _versions == null) {
      _versions = await ref.read(vaultProvider.notifier).allVersions();
      if (!mounted) return;
    }
    final start = _from.millisecondsSinceEpoch;
    final end = DateTime(_to.year, _to.month, _to.day, 23, 59, 59, 999).millisecondsSinceEpoch;
    final items = <_Hit>[];
    final counts = <_Kind, int>{};
    void add(_Hit h) {
      items.add(h);
      counts[h.kind] = (counts[h.kind] ?? 0) + 1;
    }

    if (_types.contains(_Kind.prompts)) {
      for (final x in d.prompts.values) {
        final ts = _tsFor(x.createdAt, x.updatedAt, start, end);
        if (ts >= 0) add(_Hit(_Kind.prompts, x.id, x.displayTitle, '${x.title} ${x.body}'.toLowerCase(), ts, x.body.length));
      }
    }
    if (_types.contains(_Kind.templates)) {
      for (final x in d.templates.values) {
        final ts = _tsFor(x.createdAt, x.updatedAt, start, end);
        if (ts >= 0) add(_Hit(_Kind.templates, x.id, x.displayName, '${x.name} ${x.body}'.toLowerCase(), ts, x.body.length));
      }
    }
    if (_types.contains(_Kind.patterns)) {
      for (final x in d.customPatterns.values) {
        final ts = _tsFor(x.createdAt, x.updatedAt, start, end);
        if (ts >= 0) add(_Hit(_Kind.patterns, x.id, x.name.isEmpty ? 'Untitled pattern' : x.name, '${x.name} ${x.template}'.toLowerCase(), ts, x.template.length));
      }
    }
    if (_types.contains(_Kind.chains)) {
      for (final x in d.chains.values) {
        final ts = _tsFor(x.createdAt, x.updatedAt, start, end);
        if (ts >= 0) add(_Hit(_Kind.chains, x.id, x.name.isEmpty ? 'Untitled chain' : x.name, '${x.name} ${x.description}'.toLowerCase(), ts, x.steps.length));
      }
    }
    if (_types.contains(_Kind.history) && _versions != null) {
      for (final list in _versions!.values) {
        for (final v in list) {
          if (v.createdAt >= start && v.createdAt <= end) {
            final t = '${v.title.isEmpty ? 'Untitled' : v.title} — v${v.versionNum}';
            add(_Hit(_Kind.history, v.id, t, '${v.title} ${v.note} ${v.body}'.toLowerCase(), v.createdAt, v.body.length, promptId: v.promptId));
          }
        }
      }
    }

    // 30-day activity strip (prompts, templates, patterns, chains by last change).
    final today = _day(DateTime.now());
    final act = List<int>.filled(30, 0);
    void bump(int ts) {
      final diff = today.difference(_day(DateTime.fromMillisecondsSinceEpoch(ts))).inDays;
      if (diff >= 0 && diff < 30) act[29 - diff]++;
    }

    for (final x in d.prompts.values) {
      bump(x.updatedAt);
    }
    for (final x in d.templates.values) {
      bump(x.updatedAt);
    }
    for (final x in d.customPatterns.values) {
      bump(x.updatedAt);
    }
    for (final x in d.chains.values) {
      bump(x.updatedAt);
    }

    if (!mounted) return;
    setState(() {
      _hits = items;
      _counts = counts;
      _activity = act;
      _busy = false;
    });
  }

  List<_Hit> _visible() {
    final q = _filter.trim().toLowerCase();
    final list = q.isEmpty ? [..._hits] : _hits.where((h) => h.haystack.contains(q)).toList();
    int cmp(_Hit a, _Hit b) {
      switch (_sort) {
        case 'oldest':
          return a.ts.compareTo(b.ts);
        case 'az':
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case 'za':
          return b.title.toLowerCase().compareTo(a.title.toLowerCase());
        case 'big':
          return b.size.compareTo(a.size);
        case 'small':
          return a.size.compareTo(b.size);
        default:
          return b.ts.compareTo(a.ts);
      }
    }

    list.sort(cmp);
    return list;
  }

  Future<void> _open(_Hit h) async {
    final d = ref.read(vaultProvider).data;
    switch (h.kind) {
      case _Kind.prompts:
        await showPromptPreview(context, ref, h.id);
      case _Kind.history:
        if (h.promptId != null && d.prompts.containsKey(h.promptId)) context.push('/history?id=${h.promptId}');
      case _Kind.templates:
        final t = d.templates[h.id];
        if (t == null) return;
        final text = await fillVariables(context, t.body, title: t.displayName, actionLabel: 'Open in editor');
        if (text == null || !mounted) return;
        await ref.read(vaultProvider.notifier).incrementTemplateUse(t.id);
        if (mounted) openInEditor(context, ref, seedBody: text, seedTitle: t.displayName);
      case _Kind.patterns:
        context.push('/patterns');
      case _Kind.chains:
        context.push('/chains');
    }
  }

  String _rangeLabel() => _from == _to ? _dayLabel(_from) : '${_dayLabel(_from)} → ${_dayLabel(_to)}';

  Future<void> _copyList(List<_Hit> list) async {
    final b = StringBuffer('# Activity: ${_rangeLabel()}\n\n');
    for (final h in list) {
      final d = DateTime.fromMillisecondsSinceEpoch(h.ts).toString().substring(0, 16);
      b.writeln('- **${_kindLabel[h.kind]}** · ${h.title} · $d');
    }
    await copyToClipboard(context, b.toString(), message: 'Copied ${list.length} result${list.length == 1 ? '' : 's'} as Markdown');
  }

  // ------------------------------------------------------------------ widgets

  Widget _pill(PfPalette p, String label, bool on, VoidCallback onTap, {Color? color, int? count, IconData? icon}) {
    final c = color ?? p.amber;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(color: on ? c.withValues(alpha: 0.16) : p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: on ? c : p.border, width: on ? 1.4 : 1)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 15, color: on ? c : p.textTertiary), const SizedBox(width: 6)],
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? p.text : p.textSecondary)),
            if (count != null && on) ...[
              const SizedBox(width: 6),
              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1), decoration: BoxDecoration(color: c.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(8)), child: Text('$count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: p.text))),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _activityStrip(PfPalette p) {
    final maxV = _activity.fold<int>(1, (a, b) => b > a ? b : a);
    final today = _day(DateTime.now());
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Last 30 days', style: TextStyle(fontSize: 12, color: p.textTertiary))),
          Text('tap a bar to jump to that day', style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          height: 46,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 30; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pickBar(i),
                  child: Tooltip(
                    message: '${_dayLabel(today.subtract(Duration(days: 29 - i)))}: ${_activity[i]} changed',
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        height: _activity[i] == 0 ? 3 : 6 + 40 * _activity[i] / maxV,
                        decoration: BoxDecoration(
                          color: () {
                            final day = today.subtract(Duration(days: 29 - i));
                            final sel = !day.isBefore(_from) && !day.isAfter(_to);
                            if (sel) return p.amber;
                            return _activity[i] == 0 ? p.surface3 : p.blue.withValues(alpha: 0.55);
                          }(),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _dateField(String label, TextEditingController c, bool isFrom) => TextField(
        controller: c,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _submitText(),
        decoration: InputDecoration(
          labelText: label,
          hintText: 'Today, 12 September 2026, 12/9/2026…',
          suffixIcon: IconButton(tooltip: 'Pick a date', icon: const Icon(Icons.calendar_month_outlined), onPressed: () => _pick(isFrom)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final visible = _visible();
    final groupByDay = _sort == 'newest' || _sort == 'oldest';
    final items = <Object>[];
    if (groupByDay) {
      String? last;
      for (final h in visible) {
        final day = _dayLabel(DateTime.fromMillisecondsSinceEpoch(h.ts));
        if (day != last) {
          items.add(day);
          last = day;
        }
        items.add(h);
      }
    } else {
      items.addAll(visible);
    }

    Widget row(_Hit h) {
      final c = _kindColor(p, h.kind);
      return InkWell(
        onTap: () => _open(h),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Row(children: [
            Container(width: 36, height: 36, decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)), child: Icon(_kindIcon[h.kind], size: 19, color: c)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 2),
                Text('${_kindLabel[h.kind]} · ${h.kind == _Kind.chains ? '${h.size} steps' : '${h.size} chars'}', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_hhmm(h.ts), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.textSecondary, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback)),
              Text(Utils.timeAgo(h.ts), style: TextStyle(fontSize: 10.5, color: p.textTertiary)),
            ]),
          ]),
        ),
      );
    }

    return Scaffold(
      backgroundColor: p.bg,
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const PfPageHeader(title: 'Search by date', subtitle: 'Find everything you created or changed on a day or across a range.'),
              SizedBox(
                height: 38,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  _pill(p, 'Today', _preset == 'today', () => _applyPreset('today')),
                  _pill(p, 'Yesterday', _preset == 'yesterday', () => _applyPreset('yesterday')),
                  _pill(p, 'Last 7 days', _preset == '7', () => _applyPreset('7')),
                  _pill(p, 'Last 30 days', _preset == '30', () => _applyPreset('30')),
                  _pill(p, 'This month', _preset == 'month', () => _applyPreset('month')),
                  _pill(p, 'Last month', _preset == 'lastmonth', () => _applyPreset('lastmonth')),
                  _pill(p, 'This year', _preset == 'year', () => _applyPreset('year')),
                ]),
              ),
              const SizedBox(height: 12),
              _activityStrip(p),
              const SizedBox(height: 14),
              PfTabs<bool>(
                value: _range,
                options: const [MapEntry(false, 'On a date'), MapEntry(true, 'Date range')],
                onChanged: (v) => setState(() {
                  _range = v;
                  if (!v) _to = _from;
                  _preset = null;
                  _syncFields();
                  _run();
                }),
              ),
              const SizedBox(height: 12),
              _dateField(_range ? 'From' : 'Date', _fromCtl, true),
              if (_range) ...[const SizedBox(height: 10), _dateField('To', _toCtl, false)],
              const SizedBox(height: 14),
              Text('Match on', style: TextStyle(fontSize: 12, color: p.textTertiary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              PfTabs<String>(
                value: _basis,
                options: const [MapEntry('updated', 'Changed'), MapEntry('created', 'Created'), MapEntry('either', 'Either')],
                onChanged: (v) {
                  setState(() => _basis = v);
                  _run();
                },
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final k in _Kind.values)
                    _pill(p, _kindLabel[k]!, _types.contains(k), () {
                      setState(() => _types.contains(k) ? _types.remove(k) : _types.add(k));
                      _run();
                    }, color: _kindColor(p, k), count: _counts[k], icon: _kindIcon[k]),
                ]),
              ),
              const SizedBox(height: 12),
              SearchField(controller: _filterCtl, hint: 'Filter these results by title or text…', onChanged: (v) => setState(() => _filter = v)),
              const SizedBox(height: 12),
              Row(children: [
                Text('Sort', style: TextStyle(color: p.textTertiary, fontSize: 13)),
                const SizedBox(width: 10),
                Expanded(
                  child: PfSelect<String>(
                    value: _sort,
                    options: const [
                      MapEntry('newest', 'Newest first'),
                      MapEntry('oldest', 'Oldest first'),
                      MapEntry('az', 'Title A–Z'),
                      MapEntry('za', 'Title Z–A'),
                      MapEntry('big', 'Largest first'),
                      MapEntry('small', 'Smallest first'),
                    ],
                    onChanged: (v) => setState(() => _sort = v),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: Text(_busy ? 'Searching…' : '${visible.length} result${visible.length == 1 ? '' : 's'} · ${_rangeLabel()}', style: TextStyle(color: p.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
                if (visible.isNotEmpty) TextButton.icon(onPressed: () => _copyList(visible), icon: const Icon(Icons.ios_share, size: 16), label: const Text('Copy list')),
              ]),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 4, bottom: 8), child: Text(_error!, style: TextStyle(color: p.amber, fontSize: 13))),
              const SizedBox(height: 4),
            ]),
          ),
        ),
        if (!_busy && visible.isEmpty && _error == null)
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(24), child: EmptyState(icon: Icons.event_busy, title: 'Nothing in this period', body: 'Try a wider range, another “Match on” option or more content types.')))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            sliver: DecoratedSliver(
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
              sliver: SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final it = items[i];
                    if (it is String) return Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 4), child: Text(it.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: p.textTertiary)));
                    return row(it as _Hit);
                  },
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
