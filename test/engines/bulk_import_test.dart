import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/domain/engines/bulk_import.dart';
import 'package:prompt_forge/domain/models.dart';

void main() {
  sniffTests();
  group('BulkImporter shortcuts', () {
    test('reads an array, normalises triggers and skips duplicates and incomplete entries', () {
      final existing = [Snippet(trigger: '/Role', body: 'x')];
      final r = BulkImporter.parseShortcuts('[{"Trigger":"role","Text":"dup"},{"Trigger":"//Task","Text":"Do {{task}}"},{"trigger":"","text":"z"}]', existing);
      expect(r.shortcuts.map((s) => s.trigger), ['/Task']);
      expect(r.skippedDuplicates, 1);
      expect(r.skippedInvalid, 1);
    });

    test('also accepts a plain trigger-to-text map', () {
      final r = BulkImporter.parseShortcuts('{"/A":"alpha","B":"beta"}', const []);
      expect(r.shortcuts.map((s) => '${s.trigger}=${s.body}'), ['/A=alpha', '/B=beta']);
    });

    test('bad JSON gives a friendly message', () {
      expect(() => BulkImporter.parseShortcuts('nope', const []), throwsA(isA<BulkImportException>()));
    });
  });

  group('BulkImporter chains', () {
    test('links steps by title (any case), creates missing prompts once, keeps notes', () {
      final prompts = {'p1': Prompt(id: 'p1', title: 'Outline', body: 'o')};
      final r = BulkImporter.parseChains(
        '[{"Name":"Blog","Steps":["outline",{"Prompt":"Draft","Text":"Write it","Note":"n"},"Draft",{"id":"p1"}]},{"name":"incomplete"}]',
        prompts,
      );
      expect(r.chains, hasLength(1));
      expect(r.skippedInvalid, 1);
      final steps = r.chains.single.steps;
      expect(steps, hasLength(4));
      expect(steps[0].promptId, 'p1');
      expect(steps[3].promptId, 'p1');
      expect(steps[1].promptId, steps[2].promptId); // "Draft" created once, reused
      expect(steps[1].note, 'n');
      expect(r.newPrompts.map((p) => p.title), ['Draft']);
      expect(r.newPrompts.single.body, 'Write it');
    });

    test('a chain with no usable steps is rejected', () {
      expect(() => BulkImporter.parseChains('[{"name":"x","steps":[]}]', const {}), throwsA(isA<BulkImportException>()));
    });
  });
}

void sniffTests() {
  group('BulkImporter.sniffKind', () {
    test('recognises each kind', () {
      expect(BulkImporter.sniffKind('[{"Name":"x","Steps":["a"]}]'), 'chain');
      expect(BulkImporter.sniffKind('[{"Trigger":"/a","Text":"b"}]'), 'shortcut');
      expect(BulkImporter.sniffKind('{"/a":"b"}'), 'shortcut');
      expect(BulkImporter.sniffKind('[{"Name":"x","Purpose":"p","Template":"t"}]'), 'pattern');
      expect(BulkImporter.sniffKind('[{"Title":"x","Prompt":"p"}]'), 'prompt');
      expect(BulkImporter.sniffKind('{"prompts":[],"templates":[]}'), 'backup');
      expect(BulkImporter.sniffKind('not json'), isNull);
    });
  });
}
