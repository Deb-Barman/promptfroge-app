import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/domain/engines/storage.dart';

void main() {
  group('sizes', () {
    test('formatBytes picks a sensible unit', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(20 * kKB), '20 KB');
      expect(formatBytes(5 * kMB), '5.0 MB');
      expect(formatBytes(250 * kMB), '250 MB');
      expect(formatBytes(kGB + kGB ~/ 2), '1.50 GB');
    });

    test('parseSize understands units, commas and a bare number', () {
      expect(parseSize('100'), 100 * kMB);
      expect(parseSize('100 mb'), 100 * kMB);
      expect(parseSize('1.5GB'), (1.5 * kGB).round());
      expect(parseSize('1,5 gb'), (1.5 * kGB).round());
      expect(parseSize('800 K'), 800 * kKB);
      expect(parseSize('2g'), 2 * kGB);
      expect(parseSize('abc'), isNull);
      expect(parseSize('10 parsecs'), isNull);
      expect(parseSize('0'), isNull);
      expect(parseSize(''), isNull);
    });
  });

  group('limits', () {
    test('status follows the warning threshold', () {
      expect(limitStatus(10, 0, 80), 'none');
      expect(limitStatus(10, 100, 80), 'ok');
      expect(limitStatus(80, 100, 80), 'warn');
      expect(limitStatus(100, 100, 80), 'full');
      expect(limitStatus(150, 100, 80), 'full');
      expect(usedFraction(50, 100), 0.5);
      expect(usedFraction(500, 100), 1.0);
      expect(usedFraction(5, 0), 0);
    });

    test('a store only keeps a mode it supports', () {
      const p = StoragePolicy(limits: {'prompts': 100, 'trash': 100}, modes: {'prompts': kModeClean, 'trash': kModeClean});
      expect(p.modeOf('prompts'), kModeWarn, reason: 'prompts are never cleaned automatically');
      expect(p.modeOf('trash'), kModeClean);
      expect(p.modeOf('meta'), kModeWarn);
    });

    test('policy survives JSON and drops junk', () {
      final p = const StoragePolicy(totalLimit: 200 * kMB, totalMode: kModeBlock, limits: {'prompts': 100 * kMB, 'history': 50 * kMB}, modes: {'history': kModeClean}, warnAt: 70);
      final back = StoragePolicy.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
      expect(back.totalLimit, 200 * kMB);
      expect(back.totalMode, kModeBlock);
      expect(back.limitOf('prompts'), 100 * kMB);
      expect(back.modeOf('history'), kModeClean);
      expect(back.warnAt, 70);

      final junk = StoragePolicy.fromJson({
        'totalLimit': -5,
        'totalMode': 'explode',
        'limits': {'nowhere': 10, 'prompts': 'x', 'trash': 99},
        'modes': {'trash': 'block', 'nowhere': 'clean'},
        'warnAt': 5,
      });
      expect(junk.totalLimit, 0);
      expect(junk.totalMode, kModeWarn);
      expect(junk.limits, {'trash': 99});
      expect(junk.modeOf('trash'), kModeWarn, reason: 'trash cannot block');
      expect(junk.warnAt, 50);
      expect(junk.hasLimits, isTrue);
    });

    test('withLimit sets and removes a limit with its mode', () {
      final p = const StoragePolicy().withLimit('history', 50, mode: kModeClean);
      expect(p.limitOf('history'), 50);
      expect(p.modeOf('history'), kModeClean);
      final gone = p.withLimit('history', 0);
      expect(gone.limits, isEmpty);
      expect(gone.modes, isEmpty);
      expect(gone.hasLimits, isFalse);
    });

    test('every plan is valid', () {
      for (final plan in kStoragePlans) {
        final back = StoragePolicy.fromJson(plan.policy.toJson());
        expect(back.totalLimit, plan.policy.totalLimit, reason: plan.id);
        expect(back.limits, plan.policy.limits, reason: plan.id);
        for (final e in plan.policy.modes.entries) {
          expect(back.modeOf(e.key), e.value, reason: '${plan.id}: ${e.key}');
        }
      }
    });
  });

  group('report', () {
    final report = StorageReport({
      'prompts': const StoreUsage('prompts', 600, 3),
      'history': const StoreUsage('history', 300, 9),
      'trash': const StoreUsage('trash', 100, 2),
      'backups': const StoreUsage('backups', 5000, 2),
    }, 0);

    test('the total leaves out the backups kept outside the app', () {
      expect(report.total, 1000);
      expect(report.everything, 6000);
      expect(report.reclaimable, 400);
      expect(report.bytesOf('chains'), 0);
    });

    test('only stores set to "Stop new items" can block, and only when full', () {
      const none = StoragePolicy();
      expect(blockReasonFor(policy: none, report: report, store: 'prompts'), isNull);

      const warnOnly = StoragePolicy(limits: {'prompts': 100});
      expect(blockReasonFor(policy: warnOnly, report: report, store: 'prompts'), isNull);

      const block = StoragePolicy(limits: {'prompts': 700}, modes: {'prompts': kModeBlock});
      expect(blockReasonFor(policy: block, report: report, store: 'prompts'), isNull, reason: 'still room');
      expect(blockReasonFor(policy: block, report: report, store: 'prompts', extraBytes: 200), contains('Prompts'));
      expect(blockReasonFor(policy: block, report: report, store: 'templates'), isNull, reason: 'other stores are not affected');
      expect(blockReasonFor(policy: block, report: null, store: 'prompts', extraBytes: 9999), isNull, reason: 'nothing is blocked before a measurement exists');
    });

    test('a blocking cap stops every counted store, but not the backups', () {
      const cap = StoragePolicy(totalLimit: 1000, totalMode: kModeBlock);
      expect(blockReasonFor(policy: cap, report: report, store: 'prompts', extraBytes: 1), contains('cap'));
      expect(blockReasonFor(policy: cap, report: report, store: 'templates'), isNull, reason: 'exactly at the cap is still allowed');
      expect(blockReasonFor(policy: cap, report: report, store: 'backups', extraBytes: 500), isNull);
    });
  });

  group('clean-up and growth', () {
    test('pickOldest takes the oldest first until enough is freed', () {
      const items = [Reclaimable('c', 50, 30), Reclaimable('a', 50, 10), Reclaimable('b', 50, 20)];
      expect(pickOldest(items, 60).map((e) => e.path), ['a', 'b']);
      expect(pickOldest(items, 1).map((e) => e.path), ['a']);
      expect(pickOldest(items, null).map((e) => e.path), ['a', 'b', 'c']);
      expect(pickOldest(items, 0), isEmpty);
    });

    test('the trend records one value a day and estimates growth', () {
      final day1 = DateTime(2026, 12, 1);
      var h = StorageTrend.record({}, day1, 1000);
      h = StorageTrend.record(h, DateTime(2026, 12, 1, 18), 1100); // same day: replaced
      expect(h, {'2026-12-01': 1100});
      h = StorageTrend.record(h, DateTime(2026, 12, 11), 2100);
      expect(StorageTrend.bytesPerDay(h), 100);
      expect(StorageTrend.daysUntil(3100, 2100, 100), 10);
      expect(StorageTrend.daysUntil(2000, 2100, 100), 0);
      expect(StorageTrend.daysUntil(0, 2100, 100), isNull);
      expect(StorageTrend.daysUntil(5000, 2100, -5), isNull);

      final days = StorageTrend.lastDays(h, DateTime(2026, 12, 12), 3);
      expect(days, [2100, 2100, 2100]);
      final early = StorageTrend.lastDays(h, DateTime(2026, 12, 3), 3);
      expect(early, [1100, 1100, 1100], reason: 'days without a measurement carry the last one');
    });

    test('old days are dropped', () {
      var h = <String, int>{};
      for (var i = 0; i < 70; i++) {
        h = StorageTrend.record(h, DateTime(2026, 1, 1).add(Duration(days: i)), i);
      }
      expect(h.length, 60);
      expect(h.containsKey('2026-01-01'), isFalse);
    });
  });
}
