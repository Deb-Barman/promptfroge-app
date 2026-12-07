import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/state/customize.dart';
import 'package:prompt_forge/state/device_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('defaults change nothing about the look', () {
    const d = Customization();
    expect(d.lookChanged, isFalse);
    expect(d.orderedNav(extra: false).length, 12);
    expect(d.orderedNav(extra: true).length, 4);
  });

  test('a customisation survives JSON, and junk falls back to the defaults', () {
    final c = const Customization().copyWith(
      accent: 0xFF3FB8D9,
      darkStyle: 'navy',
      navOrder: ['/library', '/editor'],
      navHidden: {'/learn'},
      dashHidden: {'vault'},
      chips: [const QuickChip(id: '1', label: 'Concise', text: 'Be brief.\n')],
      libPerPage: 50,
      startRoute: '/editor',
    );
    final back = Customization.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
    expect(back.accent, 0xFF3FB8D9);
    expect(back.darkStyle, 'navy');
    expect(back.libPerPage, 50);
    expect(back.chips.single.text, 'Be brief.\n');
    expect(back.navVisible('/learn'), isFalse);
    expect(back.dash('vault'), isFalse);
    expect(back.orderedNav(extra: false).take(3).map((e) => e.route), ['/library', '/editor', '/dashboard']);

    final junk = Customization.fromJson({'accent': 'red', 'darkStyle': 'nope', 'dim': 9, 'motion': 'wild', 'libPerPage': 7});
    expect(junk.accent, kDefaultAccent);
    expect(junk.darkStyle, 'midnight');
    expect(junk.dim, 1.0);
    expect(junk.motion, 'full');
    expect(junk.libPerPage, 0);
  });

  test('every one-tap look points at a real surface style', () {
    for (final l in kLooks) {
      expect((l.mode == 'dark' ? kDarkStyles : kLightStyles).any((s) => s.id == l.style), isTrue, reason: l.name);
    }
  });

  test('the choice is saved on the device and read back next launch', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final a = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(a.dispose);
    a.read(customizeProvider.notifier).set(const Customization(accent: 0xFF3FB8D9, loader: 'forge'));
    final b = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(b.dispose);
    expect(b.read(customizeProvider).accent, 0xFF3FB8D9);
    expect(b.read(customizeProvider).loader, 'forge');
    b.read(customizeProvider.notifier).reset();
    expect(b.read(customizeProvider).lookChanged, isFalse);
  });

  test('a shared look applies, and something else is refused', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    final n = c.read(customizeProvider.notifier);
    n.set(const Customization(navHidden: {'/learn'}));
    n.applyLook(jsonEncode(const Customization(accent: 0xFFE5527A, lightStyle: 'warm').lookJson()));
    expect(c.read(customizeProvider).accent, 0xFFE5527A);
    expect(c.read(customizeProvider).lightStyle, 'warm');
    expect(c.read(customizeProvider).navHidden, {'/learn'}, reason: 'a look never touches the menu');
    expect(() => n.applyLook('[1,2]'), throwsFormatException);
    expect(() => n.applyLook('not json'), throwsFormatException);
  });
}
