import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/core/lru_cache.dart';
import 'package:prompt_forge/domain/engines/analyzer.dart';
import 'package:prompt_forge/domain/engines/dna_registry.dart';
import 'package:prompt_forge/domain/models.dart';

void main() {
  tearDown(() => DnaRegistry.apply(null));

  group('displayed score', () {
    test('an empty prompt scores 0 everywhere', () {
      final r = Analyzer.evaluate('');
      expect(r.overall, 0);
      expect(r.scores.values.every((v) => v == 0), isTrue);
      expect(r.wordCount, 0);
    });

    test('one word no longer looks decent', () {
      expect(Analyzer.evaluate('Act').overall, lessThan(15));
      expect(Analyzer.analyze('Act').overall, 35, reason: 'the original port is untouched');
    });

    test('from 12 words on it is exactly the original analysis', () {
      const t = 'You are a senior editor. Context: a blog post about cats. Task: please write a summary. Output format: respond in markdown. Do not exceed 100 words.';
      expect(Analyzer.evaluate(t).overall, Analyzer.analyze(t).overall);
    });
  });

  group('Prompt DNA elements', () {
    test('headings and cue words light up the strip', () {
      final present = {for (final d in Analyzer.dnaFor('Act as an expert.\n\nObjective: ship it\n## Edge Cases\n- none', null)) if (d.strength > 0) d.id};
      expect(present, containsAll(['role', 'objective', 'edgecases']));
    });

    test('renamed, hidden and custom elements are honoured', () {
      DnaRegistry.apply([
        DnaElement(id: 'role', label: 'Persona', color: 0xFFE8A33D, keywords: ['acting as'], builtin: true),
        DnaElement(id: 'custom_x', label: 'Tone', color: 0xFF4FAE7A, keywords: ['friendly']),
        DnaElement(id: 'task', label: 'Task', color: 0xFF4FAE7A, enabled: false, builtin: true),
      ]);
      expect(DnaRegistry.active.first.label, 'Persona');
      expect(DnaRegistry.active.any((e) => e.id == 'task'), isFalse);
      final present = {for (final d in Analyzer.dnaFor('We are acting as a poet. Keep a friendly voice.', null)) if (d.strength > 0) d.id};
      expect(present, containsAll(['role', 'custom_x']));
      DnaRegistry.apply(null);
      expect(DnaRegistry.active.length, 11);
    });

    test('settings keep the elements through a save and load', () {
      final s = VaultSettings(dnaElements: [DnaElement(id: 'custom_x', label: 'Tone', color: 0xFF4FAE7A, keywords: ['a'], seed: 'Tone:\n')]);
      final back = VaultSettings.fromMap(Map<String, dynamic>.from(s.toMap()));
      expect(back.dnaElements!.single.keywords, ['a']);
      expect(VaultSettings().toMap().containsKey('dnaElements'), isFalse);
    });
  });

  test('LruCache drops the oldest entries first', () {
    final c = LruCache<int>(2);
    c.getOrPut('a', () => 1);
    c.getOrPut('b', () => 2);
    c.getOrPut('a', () => 99); // touch a
    c.getOrPut('c', () => 3); // evicts b
    expect(c.peek('a'), 1);
    expect(c.peek('b'), isNull);
    expect(c.peek('c'), 3);
  });
}
