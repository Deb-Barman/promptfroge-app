import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prompt_forge/state/customize.dart';
import 'package:prompt_forge/state/device_settings.dart';
import 'package:prompt_forge/ui/theme/app_theme.dart';
import 'package:prompt_forge/ui/theme/section_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('defaults change nothing about the look', () {
    const d = Customization();
    expect(d.lookChanged, isFalse);
    expect(d.orderedNav(extra: false).length, 12);
    expect(d.orderedNav(extra: true).length, 5);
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

  test('colours, screens, fonts and chips survive JSON', () {
    final c = const Customization().copyWith(
      darkColors: {'bg': 0xFF101820, 'text': 0xFFEEEEEE},
      lightColors: {'surface': 0xFFFFFFF0},
      sections: {'/library': const SectionStyle(accent: 0xFFE5527A, bg: 0xFF202030)},
      uiFont: 'plex',
      corners: 'sharp',
      highContrast: true,
      loaderColor: 0xFF4FAE7A,
      chipStyle: 'solid',
      navLabels: {'/library': 'Vault', '/settings': 'Prefs'},
      drawerTitle: 'My Forge',
      dashTitle: 'Hello Deb',
      chips: [const QuickChip(id: '1', label: 'Tone', text: 'Be kind.\n', color: 0xFFE5527A)],
    );
    final back = Customization.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
    expect(back.darkColors['bg'], 0xFF101820);
    expect(back.lightColors['surface'], 0xFFFFFFF0);
    expect(back.sectionOf('/library').accent, 0xFFE5527A);
    expect(back.sectionOf('/library').bg, 0xFF202030);
    expect(back.sectionOf('/editor').isEmpty, isTrue);
    expect(back.uiFont, 'plex');
    expect(back.corners, 'sharp');
    expect(back.highContrast, isTrue);
    expect(back.loaderColor, 0xFF4FAE7A);
    expect(back.chipStyle, 'solid');
    expect(back.navLabel('/library', 'Library'), 'Vault');
    expect(back.navLabel('/settings', 'Settings'), 'Prefs');
    expect(back.navLabel('/learn', 'Learn'), 'Learn');
    expect(back.drawerTitle, 'My Forge');
    expect(back.dashTitle, 'Hello Deb');
    expect(back.chips.single.color, 0xFFE5527A);
    expect(back.lookChanged, isTrue);
  });

  test('junk colours, screens and fonts are ignored', () {
    final j = Customization.fromJson({
      'darkColors': {'bg': 'red', 'nope': 0xFF111111, 'text': 0xFF222222},
      'sections': {'/nowhere': {'accent': 0xFF111111}, '/library': {'accent': 'x'}},
      'uiFont': 'comic',
      'corners': 'blob',
      'chipStyle': 'neon',
    });
    expect(j.darkColors, {'text': 0xFF222222});
    expect(j.sections, isEmpty);
    expect(j.uiFont, 'inter');
    expect(j.corners, 'rounded');
    expect(j.chipStyle, 'soft');
  });

  test('a custom page background gives readable cards and text', () {
    final bright = PfPalette.make(Brightness.dark, 'midnight', const Color(0xFFE8A33D), overrides: {'bg': 0xFFFFF8E1});
    expect(bright.bg, const Color(0xFFFFF8E1));
    expect(bright.text.computeLuminance(), lessThan(0.2), reason: 'dark text on a bright page');
    final dim = PfPalette.make(Brightness.light, 'paper', const Color(0xFFE8A33D), overrides: {'bg': 0xFF101820});
    expect(dim.text.computeLuminance(), greaterThan(0.6), reason: 'light text on a dark page');
    final own = PfPalette.make(Brightness.dark, 'midnight', const Color(0xFFE8A33D), overrides: {'text': 0xFF00FF00, 'green': 0xFF123456});
    expect(own.text, const Color(0xFF00FF00));
    expect(own.green, const Color(0xFF123456));
    expect(PfPalette.make(Brightness.dark, 'midnight', const Color(0xFFE8A33D)).bg, Color(PfPalette.darkStyles['midnight']![0]));
  });

  test('a screen colour reaches that screen only, and themes are cached', () {
    final c = const Customization().copyWith(sections: {'/library': const SectionStyle(accent: 0xFFE5527A, bg: 0xFF202030)});
    final lib = paletteFor(c, Brightness.dark, path: '/library');
    expect(lib.amber, const Color(0xFFE5527A));
    expect(lib.bg, const Color(0xFF202030));
    expect(paletteFor(c, Brightness.dark, path: '/editor').amber, const Color(kDefaultAccent));
    expect(identical(appThemeFor(c, Brightness.dark), appThemeFor(c, Brightness.dark)), isTrue);
    expect(appThemeFor(c, Brightness.dark, path: '/library').colorScheme.primary, const Color(0xFFE5527A));
    expect(appThemeFor(c, Brightness.dark, path: '/editor').colorScheme.primary, const Color(kDefaultAccent));
  });

  test('undo and redo walk back through changes', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    final n = c.read(customizeProvider.notifier);
    expect(n.canUndo, isFalse);
    n.set(c.read(customizeProvider).copyWith(accent: 0xFF3FB8D9));
    n.set(c.read(customizeProvider).copyWith(dim: 0.6)); // a quick second change joins the same step
    expect(n.canUndo, isTrue);
    n.undo();
    expect(c.read(customizeProvider).accent, kDefaultAccent);
    expect(c.read(customizeProvider).dim, 1.0);
    expect(n.canRedo, isTrue);
    n.redo();
    expect(c.read(customizeProvider).accent, 0xFF3FB8D9);
    expect(c.read(customizeProvider).dim, 0.6);
  });

  test('saved looks can be applied, renamed and deleted, and survive a reset', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    final n = c.read(customizeProvider.notifier);
    n.set(c.read(customizeProvider).copyWith(accent: 0xFF3FB8D9, darkColors: {'bg': 0xFF101820}));
    n.saveLook('Ocean');
    final id = c.read(customizeProvider).savedLooks.single.id;
    n.set(c.read(customizeProvider).copyWith(accent: 0xFFE5527A, darkColors: const {}));
    n.applySavedLook(id);
    expect(c.read(customizeProvider).accent, 0xFF3FB8D9);
    expect(c.read(customizeProvider).darkColors['bg'], 0xFF101820);
    n.renameLook(id, 'Deep sea');
    expect(c.read(customizeProvider).savedLooks.single.name, 'Deep sea');
    n.reset();
    expect(c.read(customizeProvider).lookChanged, isFalse);
    expect(c.read(customizeProvider).savedLooks, hasLength(1));
    n.deleteLook(id);
    expect(c.read(customizeProvider).savedLooks, isEmpty);
  });

  test('a whole setup can be copied to another device', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    addTearDown(c.dispose);
    final n = c.read(customizeProvider.notifier);
    final json = jsonEncode(const Customization(navHidden: {'/learn'}, dashTitle: 'Hi', accent: 0xFFE5527A).toJson());
    n.applyEverything(json);
    expect(c.read(customizeProvider).navHidden, {'/learn'});
    expect(c.read(customizeProvider).dashTitle, 'Hi');
    expect(c.read(customizeProvider).accent, 0xFFE5527A);
    expect(() => n.applyEverything('[1]'), throwsFormatException);
  });
}
