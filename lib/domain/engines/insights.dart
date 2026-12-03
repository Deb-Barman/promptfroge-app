import '../../core/util.dart';
import '../../data/vault/vault_repository.dart';
import '../models.dart';
import 'analyzer.dart';

/// One calendar day of the activity heatmap. [edits] is -1 for days that have not happened yet.
class HeatDay {
  final DateTime day;
  final int edits;
  const HeatDay(this.day, this.edits);
}

/// Extra numbers for the Dashboard and Analytics pages, computed from the vault only (nothing leaves the device).
class VaultInsights {
  /// Days in a row (ending today, or yesterday if today has no edit yet) with at least one edit.
  final int streakDays;
  final int bestStreak;
  final int editsThisWeek;
  final int editsLastWeek;
  final int createdThisWeek;
  final int activeDays30;

  /// Oldest first, a whole number of Monday-to-Sunday weeks ending with the current one.
  final List<HeatDay> heat;
  final int heatWeeks;

  /// Edits per day for the last 30 days, oldest first.
  final List<int> last30;

  /// Prompts per quality band: below 40, 40-59, 60-79, 80 and up. Empty when scoring was skipped.
  final List<int> scoreBands;
  final int scoredCount;
  final List<MapEntry<String, int>> topTags;
  final int emptyCount;
  final int untaggedCount;
  final int staleCount;
  final int draftCount;
  final int reviewCount;
  final int productionCount;

  /// Prompts that most deserve a look: empty, low scoring or not touched for a long time. Worst first.
  final List<Prompt> needsAttention;
  final List<Prompt> bestScored;
  final int longestPromptWords;
  final Map<String, int> wordsByCategory;

  const VaultInsights({
    required this.streakDays,
    required this.bestStreak,
    required this.editsThisWeek,
    required this.editsLastWeek,
    required this.createdThisWeek,
    required this.activeDays30,
    required this.heat,
    required this.heatWeeks,
    required this.last30,
    required this.scoreBands,
    required this.scoredCount,
    required this.topTags,
    required this.emptyCount,
    required this.untaggedCount,
    required this.staleCount,
    required this.draftCount,
    required this.reviewCount,
    required this.productionCount,
    required this.needsAttention,
    required this.bestScored,
    required this.longestPromptWords,
    required this.wordsByCategory,
  });

  static const int staleDays = 60;

  static int _key(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  /// [withScores] runs the prompt analyzer on every prompt (slower; the Analytics page uses it, the Dashboard does not).
  static VaultInsights compute(VaultData d, {String? profileId, DateTime? now, bool withScores = true}) {
    final today = _dayStart(now ?? DateTime.now());
    final active = d.prompts.values.where((p) => !p.archived).toList();

    // edits per calendar day
    final perDay = <int, int>{};
    for (final p in active) {
      final k = _key(DateTime.fromMillisecondsSinceEpoch(p.updatedAt));
      perDay[k] = (perDay[k] ?? 0) + 1;
    }

    int editsOn(DateTime day) => perDay[_key(day)] ?? 0;
    DateTime back(int n) => DateTime(today.year, today.month, today.day - n);

    // streaks
    var streak = 0;
    var cursor = editsOn(today) > 0 ? today : back(1);
    while (editsOn(cursor) > 0) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    var longestRun = 0;
    var run = 0;
    final sortedKeys = perDay.keys.toList()..sort();
    DateTime? prev;
    for (final k in sortedKeys) {
      final day = DateTime(k ~/ 10000, (k ~/ 100) % 100, k % 100);
      if (prev != null && DateTime(prev.year, prev.month, prev.day + 1) == day) {
        run++;
      } else {
        run = 1;
      }
      if (run > longestRun) longestRun = run;
      prev = day;
    }

    var thisWeek = 0;
    var lastWeek = 0;
    for (var i = 0; i < 7; i++) {
      thisWeek += editsOn(back(i));
      lastWeek += editsOn(back(i + 7));
    }
    final weekAgo = back(6).millisecondsSinceEpoch;
    final created = active.where((p) => p.createdAt >= weekAgo).length;

    final last30 = [for (var i = 29; i >= 0; i--) editsOn(back(i))];

    // heatmap: whole Monday-first weeks, 12 of them, ending with this week
    const weeks = 12;
    final mondayThis = DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final first = DateTime(mondayThis.year, mondayThis.month, mondayThis.day - 7 * (weeks - 1));
    final heat = <HeatDay>[];
    for (var i = 0; i < weeks * 7; i++) {
      final day = DateTime(first.year, first.month, first.day + i);
      heat.add(HeatDay(day, day.isAfter(today) ? -1 : editsOn(day)));
    }

    // content health
    var empty = 0;
    var untagged = 0;
    var stale = 0;
    var drafts = 0;
    var review = 0;
    var production = 0;
    var longest = 0;
    final tagCount = <String, int>{};
    final wordsByCat = <String, int>{};
    final staleCut = today.subtract(const Duration(days: staleDays)).millisecondsSinceEpoch;
    for (final p in active) {
      final words = Utils.countWords(p.body);
      if (words > longest) longest = words;
      wordsByCat[p.category] = (wordsByCat[p.category] ?? 0) + words;
      if (p.body.trim().isEmpty) empty++;
      if (p.tags.isEmpty) untagged++;
      if (p.updatedAt < staleCut) stale++;
      switch (p.status) {
        case 'production':
          production++;
        case 'review':
          review++;
        default:
          drafts++;
      }
      for (final t in p.tags) {
        tagCount[t] = (tagCount[t] ?? 0) + 1;
      }
    }
    final tags = tagCount.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.compareTo(b.key);
      });

    // quality bands + attention list
    final bands = <int>[0, 0, 0, 0];
    var scored = 0;
    final scores = <String, int>{};
    if (withScores) {
      for (final p in active) {
        if (p.body.trim().isEmpty) continue;
        final s = Analyzer.analyze(p.body, profileId: profileId).overall;
        scores[p.id] = s;
        scored++;
        bands[s < 40 ? 0 : (s < 60 ? 1 : (s < 80 ? 2 : 3))]++;
      }
    }
    int urgency(Prompt p) {
      var u = 0;
      if (p.body.trim().isEmpty) u += 100;
      final s = scores[p.id];
      if (s != null && s < 40) u += 60 - s ~/ 2;
      if (p.updatedAt < staleCut) u += 15;
      if (p.needsRevisit != null) u += 40;
      return u;
    }

    final attention = active.where((p) => urgency(p) > 0).toList()
      ..sort((a, b) {
        final c = urgency(b).compareTo(urgency(a));
        return c != 0 ? c : a.updatedAt.compareTo(b.updatedAt);
      });
    final topScores = scores.entries.where((e) => e.value >= 60).toList()..sort((a, b) => b.value.compareTo(a.value));

    return VaultInsights(
      streakDays: streak,
      bestStreak: longestRun,
      editsThisWeek: thisWeek,
      editsLastWeek: lastWeek,
      createdThisWeek: created,
      activeDays30: last30.where((c) => c > 0).length,
      heat: heat,
      heatWeeks: weeks,
      last30: last30,
      scoreBands: withScores ? bands : const <int>[],
      scoredCount: scored,
      topTags: tags.take(8).toList(),
      emptyCount: empty,
      untaggedCount: untagged,
      staleCount: stale,
      draftCount: drafts,
      reviewCount: review,
      productionCount: production,
      needsAttention: attention.take(5).toList(),
      bestScored: [for (final e in topScores.take(3)) d.prompts[e.key]!],
      longestPromptWords: longest,
      wordsByCategory: wordsByCat,
    );
  }
}
