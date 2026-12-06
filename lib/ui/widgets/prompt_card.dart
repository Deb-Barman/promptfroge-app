import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/util.dart';
import '../../domain/engines/analyzer.dart';
import '../../domain/models.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// The quick actions a library card offers without opening a menu.
class PromptCardActions {
  final String profileId;
  final VoidCallback onCopy;
  final VoidCallback onFavorite;
  final VoidCallback onBestOf;
  final VoidCallback onPin;
  final VoidCallback onDuplicate;
  final VoidCallback onArchive;
  const PromptCardActions({
    required this.profileId,
    required this.onCopy,
    required this.onFavorite,
    required this.onBestOf,
    required this.onPin,
    required this.onDuplicate,
    required this.onArchive,
  });
}

final Map<String, int> _scoreCache = {};

/// Analyzer score for a prompt, cached until the prompt (or the scoring profile) changes.
int promptScore(Prompt p, String profileId) {
  final key = '${p.id}|${p.updatedAt}|$profileId';
  final hit = _scoreCache[key];
  if (hit != null) return hit;
  if (_scoreCache.length > 8000) _scoreCache.clear();
  return _scoreCache[key] = Analyzer.evaluateCached(p, profileId).overall;
}

/// The cached score, or null when it has not been worked out yet. Never computes anything.
int? peekPromptScore(Prompt p, String profileId) => _scoreCache['${p.id}|${p.updatedAt}|$profileId'];

class _ScoreJob {
  final Prompt prompt;
  final String profile;
  final void Function(int score) done;
  bool cancelled = false;
  _ScoreJob(this.prompt, this.profile, this.done);
}

/// Works out card scores a few milliseconds at a time, newest request first, so fast scrolling through a huge library
/// never stalls a frame on the analyzer. Cards that scroll away cancel their request.
class ScoreQueue {
  ScoreQueue._();
  static final List<_ScoreJob> _jobs = [];
  static bool _busy = false;

  static _ScoreJob enqueue(Prompt p, String profile, void Function(int) done) {
    final job = _ScoreJob(p, profile, done);
    _jobs.add(job);
    if (!_busy) {
      _busy = true;
      Timer(const Duration(milliseconds: 6), _step);
    }
    return job;
  }

  static void _step() {
    final sw = Stopwatch()..start();
    while (_jobs.isNotEmpty && sw.elapsedMilliseconds < 5) {
      final j = _jobs.removeLast();
      if (j.cancelled) continue;
      j.done(promptScore(j.prompt, j.profile));
    }
    if (_jobs.isNotEmpty) {
      Timer(const Duration(milliseconds: 4), _step);
    } else {
      _busy = false;
    }
  }
}

class _CardMeta {
  final String preview;
  final int words;
  const _CardMeta(this.preview, this.words);
}

final Map<String, _CardMeta> _metaCache = {};
final RegExp _ws = RegExp(r'\s+');

/// The two-line preview and word count of a card, worked out once per edit and from only the start of the text.
_CardMeta _metaFor(Prompt p) {
  final key = '${p.id}|${p.updatedAt}';
  final hit = _metaCache[key];
  if (hit != null) return hit;
  if (_metaCache.length > 6000) _metaCache.clear();
  final head = p.body.length > 500 ? p.body.substring(0, 500) : p.body;
  return _metaCache[key] = _CardMeta(head.trim().replaceAll(_ws, ' '), Utils.countWords(p.body));
}

/// A prompt as a card. With [actions] it becomes the full library card: score badge, "date · words · used"
/// line, one-tap favourite / best-of / pin / duplicate / archive and a Copy button. Without it (dashboard) it
/// stays the compact summary.
class PromptCard extends StatelessWidget {
  final Prompt prompt;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMenu;
  final bool selected;
  final bool selectionMode;
  final PromptCardActions? actions;

  const PromptCard({
    super.key,
    required this.prompt,
    required this.onTap,
    this.onLongPress,
    this.onMenu,
    this.selected = false,
    this.selectionMode = false,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final cat = categoryById(prompt.category);
    final st = statusById(prompt.status);
    final rich = actions != null && !selectionMode;
    final meta = _metaFor(prompt);
    return PfCard(
      onTap: onTap,
      onLongPress: onLongPress,
      borderColor: selected ? p.amber : null,
      color: selected ? p.amber.withValues(alpha: 0.07) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (selectionMode) ...[
            Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked, size: 20, color: selected ? p.amber : p.textTertiary),
            const SizedBox(width: 10),
          ],
          Container(width: 9, height: 9, decoration: BoxDecoration(color: pfColor(cat.color), shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(prompt.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
          if (!rich) ...[
            if (prompt.pinned) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.push_pin, size: 15, color: p.amber)),
            if (prompt.favorite) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.star, size: 16, color: p.amber)),
            if (prompt.bestOf) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.emoji_events, size: 15, color: p.violet)),
          ],
          if (prompt.needsRevisit != null) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.flag, size: 15, color: p.red)),
          if (onMenu != null && !selectionMode)
            InkWell(
              onTap: onMenu,
              borderRadius: BorderRadius.circular(20),
              child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.more_vert, size: 20, color: p.textTertiary)),
            ),
        ]),
        if (meta.preview.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(meta.preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.35, color: p.textSecondary)),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          StatusBadge(cat.label, pfColor(cat.color)),
          if (prompt.status != 'draft') StatusBadge(st.label, pfColor(st.color)),
          for (final t in prompt.tags.take(3)) Text('#$t', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
          if (prompt.tags.length > 3) Text('+${prompt.tags.length - 3}', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
          if (!rich) Text('v${prompt.currentVersion} · ${Utils.timeAgo(prompt.updatedAt)}', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
        ]),
        if (rich) ...[
          const SizedBox(height: 10),
          _MetaRow(prompt: prompt, profileId: actions!.profileId, words: meta.words),
          const SizedBox(height: 8),
          _ActionRow(prompt: prompt, actions: actions!),
        ],
      ]),
    );
  }
}

class _MetaRow extends StatefulWidget {
  final Prompt prompt;
  final String profileId;
  final int words;
  const _MetaRow({required this.prompt, required this.profileId, required this.words});

  @override
  State<_MetaRow> createState() => _MetaRowState();
}

class _MetaRowState extends State<_MetaRow> {
  int? _score;
  _ScoreJob? _job;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_MetaRow old) {
    super.didUpdateWidget(old);
    if (old.prompt.id != widget.prompt.id || old.prompt.updatedAt != widget.prompt.updatedAt || old.profileId != widget.profileId) _load();
  }

  @override
  void dispose() {
    _job?.cancelled = true;
    super.dispose();
  }

  void _load() {
    _job?.cancelled = true;
    _score = peekPromptScore(widget.prompt, widget.profileId);
    if (_score == null) {
      _job = ScoreQueue.enqueue(widget.prompt, widget.profileId, (v) {
        if (mounted) setState(() => _score = v);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final prompt = widget.prompt;
    final score = _score;
    final c = score == null ? p.textTertiary : scoreColor(context, score);
    final words = widget.words;
    return Row(children: [
      Tooltip(
        message: 'Analyzer score',
        child: Container(
          constraints: const BoxConstraints(minWidth: 34),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8), border: Border.all(color: c.withValues(alpha: 0.55))),
          child: Text(score == null ? '··' : '$score', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c)),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          '${Utils.formatDate(prompt.updatedAt, withTime: false)} · ${words}w${prompt.useCount > 0 ? ' · used ${prompt.useCount}×' : ''} · v${prompt.currentVersion}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: p.textTertiary, fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback),
        ),
      ),
    ]);
  }
}

class _ActionRow extends StatelessWidget {
  final Prompt prompt;
  final PromptCardActions actions;
  const _ActionRow({required this.prompt, required this.actions});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    Widget btn(IconData icon, IconData onIcon, bool on, Color onColor, String tip, VoidCallback fn) => Tooltip(
          message: tip,
          child: InkResponse(
            onTap: fn,
            radius: 20,
            child: SizedBox(width: 36, height: 36, child: Icon(on ? onIcon : icon, size: 20, color: on ? onColor : p.textTertiary)),
          ),
        );
    return Row(children: [
      btn(Icons.star_border, Icons.star, prompt.favorite, p.amber, prompt.favorite ? 'Remove favorite' : 'Favorite', actions.onFavorite),
      btn(Icons.emoji_events_outlined, Icons.emoji_events, prompt.bestOf, p.violet, prompt.bestOf ? 'Remove “best of”' : 'Mark as best of', actions.onBestOf),
      btn(Icons.push_pin_outlined, Icons.push_pin, prompt.pinned, p.blue, prompt.pinned ? 'Unpin' : 'Pin to top', actions.onPin),
      btn(Icons.copy_all_outlined, Icons.copy_all_outlined, false, p.text, 'Duplicate', actions.onDuplicate),
      btn(prompt.archived ? Icons.unarchive_outlined : Icons.archive_outlined, Icons.archive, false, p.text, prompt.archived ? 'Unarchive' : 'Archive', actions.onArchive),
      const Spacer(),
      FilledButton.tonalIcon(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14), visualDensity: VisualDensity.compact),
        icon: const Icon(Icons.content_copy, size: 16),
        label: const Text('Copy'),
        onPressed: actions.onCopy,
      ),
    ]);
  }
}
