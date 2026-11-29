import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/app/nav_history.dart';
import 'package:prompt_forge/data/vault/vault_repository.dart';
import 'package:prompt_forge/domain/engines/search_engine.dart';
import 'package:prompt_forge/domain/models.dart';
import 'package:prompt_forge/ui/screens/shortcuts_screen.dart';

void main() {
  setUp(NavHistory.clear);

  group('NavHistory (back button)', () {
    test('walks back through visited screens', () {
      NavHistory.record('/dashboard');
      NavHistory.record('/library');
      NavHistory.record('/editor');
      expect(NavHistory.popPrevious(), '/library');
      expect(NavHistory.popPrevious(), '/dashboard');
      expect(NavHistory.popPrevious(), isNull);
    });

    test('ignores the setup screen and consecutive duplicates', () {
      NavHistory.record('/vault');
      NavHistory.record('/dashboard');
      NavHistory.record('/dashboard');
      expect(NavHistory.debugStack, ['/dashboard']);
    });

    test('a revisit moves to the top instead of growing the list', () {
      NavHistory.record('/dashboard');
      NavHistory.record('/library');
      NavHistory.record('/dashboard');
      expect(NavHistory.debugStack, ['/library', '/dashboard']);
    });

    test('interceptors can swallow back', () {
      var calls = 0;
      bool f(String path) {
        calls++;
        return path == '/editor';
      }

      BackInterceptors.add(f);
      expect(BackInterceptors.handle('/library'), isFalse);
      expect(BackInterceptors.handle('/editor'), isTrue);
      expect(calls, 2);
      BackInterceptors.remove(f);
      expect(BackInterceptors.handle('/editor'), isFalse);
    });
  });

  group('Shortcuts', () {
    test('trigger normalisation', () {
      expect(normalizeShortcutTrigger('Role'), '/Role');
      expect(normalizeShortcutTrigger('  //Role  '), '/Role');
      expect(normalizeShortcutTrigger('/my role'), '/myrole');
      expect(normalizeShortcutTrigger('/'), '');
      expect(normalizeShortcutTrigger('   '), '');
    });

    test('the / command finds /Role from /ro, prefix matches first, most used first', () {
      final d = VaultData();
      for (final s in [
        Snippet(id: '1', trigger: '/Role', body: 'You are a senior engineer.', useCount: 1),
        Snippet(id: '2', trigger: '/Prompt-role', body: 'x', useCount: 9),
        Snippet(id: '3', trigger: '/Rotate', body: 'y', useCount: 5),
        Snippet(id: '4', trigger: '/Task', body: 'z'),
      ]) {
        d.snippets[s.id] = s;
      }
      final kind = TriggerDetector.kindForPrefix('/')!;
      final hits = TriggerDetector.candidatesFor(kind, 'ro', d).map((x) => x.label).toList();
      expect(hits.first, '/Rotate'); // prefix match, higher use count than /Role
      expect(hits, containsAll(['/Role', '/Rotate', '/Prompt-role']));
      expect(hits, isNot(contains('/Task')));
      expect(TriggerDetector.candidatesFor(kind, '', d).first.label, '/Prompt-role');
    });
  });
}
