import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/data/vault/vault_repository.dart';
import 'package:prompt_forge/domain/engines/insights.dart';
import 'package:prompt_forge/domain/models.dart';

void main() {
  // Wednesday 2 December 2026, noon
  final now = DateTime(2026, 12, 2, 12);
  int at(int daysAgo, [int hour = 10]) => DateTime(2026, 12, 2 - daysAgo, hour).millisecondsSinceEpoch;

  VaultData vault(List<Prompt> ps) {
    final d = VaultData();
    for (final p in ps) {
      d.prompts[p.id] = p;
    }
    return d;
  }

  Prompt prompt(String id, int updatedDaysAgo, {String body = 'Write a clear plan for {{topic}}.', List<String> tags = const [], String status = 'draft', int? createdDaysAgo}) =>
      Prompt(id: id, title: id, body: body, tags: [...tags], status: status)
        ..updatedAt = at(updatedDaysAgo)
        ..createdAt = at(createdDaysAgo ?? updatedDaysAgo);

  test('streak counts consecutive days and survives a day without an edit yet today', () {
    final d = vault([prompt('a', 0), prompt('b', 1), prompt('c', 2), prompt('d', 4), prompt('e', 5)]);
    final i = VaultInsights.compute(d, now: now, withScores: false);
    expect(i.streakDays, 3);
    expect(i.bestStreak, 3);

    final noToday = vault([prompt('a', 1), prompt('b', 2)]);
    expect(VaultInsights.compute(noToday, now: now, withScores: false).streakDays, 2);

    final broken = vault([prompt('a', 2), prompt('b', 3)]);
    expect(VaultInsights.compute(broken, now: now, withScores: false).streakDays, 0);
    expect(VaultInsights.compute(broken, now: now, withScores: false).bestStreak, 2);
  });

  test('week totals, creation count and 30-day series', () {
    final d = vault([prompt('a', 0), prompt('b', 0), prompt('c', 3), prompt('d', 8), prompt('e', 9, createdDaysAgo: 40), prompt('f', 20)]);
    final i = VaultInsights.compute(d, now: now, withScores: false);
    expect(i.editsThisWeek, 3);
    expect(i.editsLastWeek, 2);
    expect(i.createdThisWeek, 3);
    expect(i.last30.length, 30);
    expect(i.last30.last, 2);
    expect(i.last30[29 - 3], 1);
    expect(i.activeDays30, 5);
  });

  test('heatmap is whole Monday-first weeks and marks the future', () {
    final i = VaultInsights.compute(vault([prompt('a', 0)]), now: now, withScores: false);
    expect(i.heat.length, 84);
    expect(i.heat.first.day.weekday, DateTime.monday);
    expect(i.heat[i.heat.length - 5].edits, 1, reason: 'today (a Wednesday) is the 3rd cell of the last week');
    expect(i.heat.last.edits, -1, reason: 'Sunday has not happened yet');
    expect(i.heat.where((h) => h.edits == -1).length, 4);
  });

  test('health counts and attention list', () {
    final d = vault([
      prompt('empty', 1, body: ''),
      prompt('old', 90, tags: ['x']),
      prompt('ok', 1, tags: ['x', 'y'], status: 'production'),
      prompt('rev', 2, tags: ['y'], status: 'review'),
    ]);
    d.prompts['ok']!.needsRevisit = null;
    final i = VaultInsights.compute(d, now: now, withScores: false);
    expect(i.emptyCount, 1);
    expect(i.untaggedCount, 1);
    expect(i.staleCount, 1);
    expect(i.draftCount, 2);
    expect(i.reviewCount, 1);
    expect(i.productionCount, 1);
    expect(i.topTags.first.key, 'x');
    expect(i.topTags.first.value, 2);
    expect(i.needsAttention.first.id, 'empty');
    expect(i.needsAttention.map((p) => p.id), contains('old'));
    expect(i.scoreBands, isEmpty);
  });

  test('scoring fills the quality bands', () {
    final d = vault([
      prompt('weak', 1, body: 'do it'),
      prompt('strong', 1, body: 'You are a senior editor. Context: a blog for beginners. Task: rewrite the text below so a 12 year old understands it. '
          'Constraints: under 150 words, friendly tone, no jargon. Output format: a short title then 3 bullet points.'),
    ]);
    final i = VaultInsights.compute(d, now: now);
    expect(i.scoredCount, 2);
    expect(i.scoreBands.length, 4);
    expect(i.scoreBands.reduce((a, b) => a + b), 2);
  });

  test('an empty vault is all zeros and never throws', () {
    final i = VaultInsights.compute(VaultData(), now: now);
    expect(i.streakDays, 0);
    expect(i.editsThisWeek, 0);
    expect(i.needsAttention, isEmpty);
    expect(i.topTags, isEmpty);
    expect(i.heat.length, 84);
  });
}
