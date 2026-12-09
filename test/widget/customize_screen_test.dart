import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/app/app.dart';
import 'package:prompt_forge/data/vault/vault_fs.dart';
import 'package:prompt_forge/state/customize.dart';
import 'package:prompt_forge/state/device_settings.dart';
import 'package:prompt_forge/state/vault_notifier.dart';
import 'package:prompt_forge/ui/widgets/brand_logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container() async {
  SharedPreferences.setMockInitialValues({'onboardingSeen': true});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs), splashHoldProvider.overrideWith((ref) => false)]);
  addTearDown(c.dispose);
  await c.read(vaultProvider.notifier).openWithFs(MemoryVaultFs());
  return c;
}

Future<void> _pumpApp(WidgetTester tester, ProviderContainer c) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const PromptForgeApp()));
  await tester.pumpAndSettle();
}

Future<void> _openDrawer(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Toggle navigation'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Customize is in the menu and opens', (tester) async {
    final c = await _container();
    await _pumpApp(tester, c);
    await _openDrawer(tester);
    await tester.tap(find.text('Customize').last);
    await tester.pumpAndSettle();
    expect(find.text('One-tap looks'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
  });

  testWidgets('a screen hidden in Customize disappears from the menu', (tester) async {
    final c = await _container();
    c.read(customizeProvider.notifier).set(const Customization(navHidden: {'/learn'}));
    await _pumpApp(tester, c);
    await _openDrawer(tester);
    expect(find.text('Library'), findsWidgets);
    expect(find.text('Learn'), findsNothing);
  });

  testWidgets('the accent colour reaches the theme', (tester) async {
    final c = await _container();
    c.read(customizeProvider.notifier).set(const Customization(accent: 0xFF3FB8D9));
    await _pumpApp(tester, c);
    final ctx = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(ctx).colorScheme.primary, const Color(0xFF3FB8D9));
  });

  testWidgets('the search box narrows the groups', (tester) async {
    final c = await _container();
    await _pumpApp(tester, c);
    await _openDrawer(tester);
    await tester.tap(find.text('Customize').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'font');
    await tester.pumpAndSettle();
    expect(find.text('Font & shape'), findsOneWidget);
    expect(find.text('One-tap looks'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'zzzzqq');
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing matches'), findsOneWidget);
  });

  testWidgets('a renamed menu entry and menu title show in the drawer', (tester) async {
    final c = await _container();
    c.read(customizeProvider.notifier).set(const Customization(navLabels: {'/library': 'Vault'}, drawerTitle: 'My Forge'));
    await _pumpApp(tester, c);
    await _openDrawer(tester);
    expect(find.text('Vault'), findsWidgets);
    expect(find.text('My Forge'), findsOneWidget);
  });

  testWidgets('a custom page background reaches the scaffold', (tester) async {
    final c = await _container();
    c.read(customizeProvider.notifier).set(const Customization(darkColors: {'bg': 0xFF102030}));
    await _pumpApp(tester, c);
    final ctx = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(ctx).scaffoldBackgroundColor, const Color(0xFF102030));
  });

  testWidgets('the Storage icon on the dashboard opens the Storage screen', (tester) async {
    final c = await _container();
    await _pumpApp(tester, c);
    await tester.tap(find.byTooltip('Storage'));
    await tester.pumpAndSettle();
    expect(find.text('Whole-app cap'), findsOneWidget);
    expect(find.text('Plans'), findsOneWidget);
    await tester.tap(find.text('Whole-app cap'));
    await tester.pumpAndSettle();
    expect(find.text('No limit'), findsOneWidget);
    expect(find.text('Warn me'), findsNothing, reason: 'the modes only show once a limit is picked');
    await tester.tap(find.text('100 MB'));
    await tester.pumpAndSettle();
    expect(find.text('Warn me'), findsOneWidget);
    expect(find.text('Auto-clean'), findsOneWidget);
    expect(find.text('Stop new items'), findsOneWidget);
  });

  testWidgets('Storage is in the menu', (tester) async {
    final c = await _container();
    await _pumpApp(tester, c);
    await _openDrawer(tester);
    expect(find.text('Storage'), findsWidgets);
    await tester.tap(find.text('Storage').last);
    await tester.pumpAndSettle();
    expect(find.text('Whole-app cap'), findsOneWidget);
  });
}
