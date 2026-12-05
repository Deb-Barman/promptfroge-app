import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/app/app.dart';
import 'package:prompt_forge/data/vault/vault_fs.dart';
import 'package:prompt_forge/domain/models.dart';
import 'package:prompt_forge/state/device_settings.dart';
import 'package:prompt_forge/state/vault_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container(MemoryVaultFs fs) async {
  SharedPreferences.setMockInitialValues({'onboardingSeen': true});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs), splashHoldProvider.overrideWith((ref) => false)]);
  addTearDown(c.dispose);
  await c.read(vaultProvider.notifier).openWithFs(fs);
  return c;
}

Future<void> _pumpApp(WidgetTester tester, ProviderContainer c) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const PromptForgeApp()));
  await tester.pumpAndSettle();
}

Future<void> _openTrash(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Toggle navigation'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Trash').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an empty Trash explains how it works', (tester) async {
    final c = await _container(MemoryVaultFs());
    await _pumpApp(tester, c);
    await _openTrash(tester);
    expect(find.text('Trash is empty'), findsOneWidget);
    expect(find.textContaining('Restore in one tap'), findsOneWidget);
  });

  testWidgets('a deleted prompt shows up in the Trash and one tap brings it back', (tester) async {
    final c = await _container(MemoryVaultFs());
    final n = c.read(vaultProvider.notifier);
    final p = await n.savePrompt(Prompt(title: 'Doomed prompt', body: 'You are a careful reviewer.'));
    await n.deletePrompt(p.id);
    expect(c.read(vaultProvider).data.prompts, isEmpty);

    await _pumpApp(tester, c);
    await _openTrash(tester);
    expect(find.text('Doomed prompt'), findsOneWidget);
    expect(find.text('1 item'), findsWidgets);

    await tester.tap(find.byTooltip('Restore').first);
    await tester.pumpAndSettle();
    expect(c.read(vaultProvider).data.prompts.values.single.title, 'Doomed prompt');
    expect(find.text('Trash is empty'), findsOneWidget);
  });
}
