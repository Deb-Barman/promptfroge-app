import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/customize.dart';
import '../theme/app_theme.dart';
import '../theme/section_theme.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';
import '../widgets/pf_chrome.dart';
import 'customize_parts.dart';

// ---------------------------------------------------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------------------------------------------------

/// WCAG contrast ratio of two colours (1 = identical, 21 = black on white).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

String contrastVerdict(double r) => r >= 7 ? 'Excellent' : (r >= 4.5 ? 'Good' : (r >= 3 ? 'Big text only' : 'Hard to read'));

Color contrastColor(PfPalette p, double r) => r >= 4.5 ? p.green : (r >= 3 ? p.amber : p.red);

/// The colour a palette uses for a [kColorTokens] id.
Color tokenColor(PfPalette p, String id) {
  switch (id) {
    case 'bg':
      return p.bg;
    case 'surface':
      return p.surface;
    case 'surface3':
      return p.surface3;
    case 'border':
      return p.border;
    case 'text':
      return p.text;
    case 'textSecondary':
      return p.textSecondary;
    case 'editorBg':
      return p.editorBg;
    case 'green':
      return p.green;
    case 'red':
      return p.red;
    case 'blue':
      return p.blue;
    case 'violet':
      return p.violet;
    default:
      return p.text;
  }
}

/// A fresh random look: an accent of a random hue, matching tinted page backgrounds for dark and light, and random
/// built-in surface styles. Nothing else (menu, dashboard, editor) changes.
Customization surpriseLook(Customization c, math.Random rnd) {
  final hue = rnd.nextDouble() * 360;
  final accent = HSVColor.fromAHSV(1, hue, 0.55 + rnd.nextDouble() * 0.3, 0.85 + rnd.nextDouble() * 0.12).toColor();
  final bgDark = HSLColor.fromAHSL(1, hue, 0.3 + rnd.nextDouble() * 0.25, 0.055 + rnd.nextDouble() * 0.03).toColor();
  final bgLight = HSLColor.fromAHSL(1, hue, 0.25 + rnd.nextDouble() * 0.3, 0.94 + rnd.nextDouble() * 0.03).toColor();
  return c.copyWith(
    accent: accent.toARGB32(),
    darkStyle: kDarkStyles[rnd.nextInt(kDarkStyles.length)].id,
    lightStyle: kLightStyles[rnd.nextInt(kLightStyles.length)].id,
    darkColors: {'bg': bgDark.toARGB32()},
    lightColors: {'bg': bgLight.toARGB32()},
  );
}

const Map<String, IconData> _kScreenIcons = {
  '/dashboard': Icons.space_dashboard_outlined,
  '/editor': Icons.edit_outlined,
  '/builder': Icons.view_agenda_outlined,
  '/library': Icons.menu_book_outlined,
  '/compare': Icons.vertical_split_outlined,
  '/templates': Icons.dashboard_customize_outlined,
  '/shortcuts': Icons.bolt_outlined,
  '/patterns': Icons.bubble_chart_outlined,
  '/chains': Icons.account_tree_outlined,
  '/history': Icons.history,
  '/analytics': Icons.bar_chart_rounded,
  '/learn': Icons.school_outlined,
  '/graph': Icons.hub_outlined,
  '/date-search': Icons.event_note_outlined,
  '/data': Icons.import_export,
  '/storage': Icons.storage_outlined,
  '/trash': Icons.delete_outline,
  '/settings': Icons.settings_outlined,
  '/customize': Icons.palette_outlined,
};

// ---------------------------------------------------------------------------------------------------------------------
// Colour studio: every colour of the app
// ---------------------------------------------------------------------------------------------------------------------

/// Every colour of the app as a list: tap one to pick any colour. Dark and light colours are kept apart, with a live
/// readability check so a colour that makes the text hard to read is noticed straight away.
class ColourStudio extends ConsumerStatefulWidget {
  const ColourStudio({super.key});

  @override
  ConsumerState<ColourStudio> createState() => _ColourStudioState();
}

class _ColourStudioState extends ConsumerState<ColourStudio> {
  bool? _dark; // null = the mode the app is in right now

  CustomizeNotifier get _n => ref.read(customizeProvider.notifier);

  void _setToken(bool dark, String id, int? value) {
    final cur = ref.read(customizeProvider);
    final m = Map<String, int>.from(dark ? cur.darkColors : cur.lightColors);
    if (value == null) {
      m.remove(id);
    } else {
      m[id] = value;
    }
    _n.set(dark ? cur.copyWith(darkColors: m) : cur.copyWith(lightColors: m));
  }

  Future<void> _pickAccent() async {
    final cur = ref.read(customizeProvider);
    final v = await showPfColorPicker(context, initial: cur.accent, title: 'Accent colour', allowReset: cur.accent != kDefaultAccent);
    if (v == null) return;
    _n.set(ref.read(customizeProvider).copyWith(accent: v == kPfColorReset ? kDefaultAccent : v));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final dark = _dark ?? (Theme.of(context).brightness == Brightness.dark);
    final overrides = dark ? c.darkColors : c.lightColors;
    final pal = PfPalette.make(dark ? Brightness.dark : Brightness.light, dark ? c.darkStyle : c.lightStyle, Color(c.accent), overrides: overrides, highContrast: c.highContrast);

    final checks = <(String, Color, Color)>[
      ('Text on the page', pal.text, pal.bg),
      ('Soft text on cards', pal.textSecondary, pal.surface),
      ('Button label on the accent', pal.onAccent, pal.amber),
      ('Accent on the page', pal.amber, pal.bg),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Tap any colour to change it. Pick only a page background and the cards, lines and text follow it automatically.', style: TextStyle(fontSize: 12.5, height: 1.45, color: p.textTertiary)),
      const CzLabel('Colours for'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        PfChip(label: 'Dark theme', icon: Icons.dark_mode_outlined, selected: dark, color: p.amber, onTap: () => setState(() => _dark = true)),
        PfChip(label: 'Light theme', icon: Icons.light_mode_outlined, selected: !dark, color: p.amber, onTap: () => setState(() => _dark = false)),
      ]),
      if (dark != (Theme.of(context).brightness == Brightness.dark))
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('You are editing the ${dark ? 'dark' : 'light'} colours. Switch the theme to see them on screen.', style: TextStyle(fontSize: 12, color: p.amber))),
      const CzLabel('Accent'),
      CzColorRow(label: 'Accent colour', hint: 'Buttons, selections and highlights', color: Color(c.accent), changed: c.accent != kDefaultAccent, onTap: _pickAccent, onReset: () => _n.set(ref.read(customizeProvider).copyWith(accent: kDefaultAccent))),
      const CzLabel('Surfaces & text'),
      for (final t in kColorTokens.take(7))
        CzColorRow(
          label: t.label,
          hint: t.hint,
          color: tokenColor(pal, t.id),
          changed: overrides.containsKey(t.id),
          onTap: () async {
            final v = await showPfColorPicker(context, initial: tokenColor(pal, t.id).toARGB32(), title: t.label, allowReset: overrides.containsKey(t.id));
            if (v == null) return;
            _setToken(dark, t.id, v == kPfColorReset ? null : v);
          },
          onReset: () => _setToken(dark, t.id, null),
        ),
      const CzLabel('Status colours', hint: 'Used for scores, warnings, links and badges across the app.'),
      for (final t in kColorTokens.skip(7))
        CzColorRow(
          label: t.label,
          hint: t.hint,
          color: tokenColor(pal, t.id),
          changed: overrides.containsKey(t.id),
          onTap: () async {
            final v = await showPfColorPicker(context, initial: tokenColor(pal, t.id).toARGB32(), title: t.label, allowReset: overrides.containsKey(t.id));
            if (v == null) return;
            _setToken(dark, t.id, v == kPfColorReset ? null : v);
          },
          onReset: () => _setToken(dark, t.id, null),
        ),
      const CzLabel('Readability check', hint: 'Aim for “Good” or better. Below that, text gets tiring to read.'),
      for (final k in checks)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Builder(builder: (context) {
            final r = contrastRatio(k.$2, k.$3);
            final col = contrastColor(p, r);
            return Container(
              padding: const EdgeInsets.fromLTRB(8, 7, 10, 7),
              decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(PfShape.r(10)), border: Border.all(color: p.borderSubtle)),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: k.$3, borderRadius: BorderRadius.circular(PfShape.r(8)), border: Border.all(color: p.border)),
                  child: Text('Aa', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: k.$2)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(k.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                Text('${r.toStringAsFixed(1)} : 1', style: TextStyle(fontSize: 12, color: p.textSecondary)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: col.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                  child: Text(contrastVerdict(r), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: col)),
                ),
              ]),
            );
          }),
        ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        PfBtn(label: 'Surprise me', icon: Icons.auto_awesome, onPressed: () => _n.set(surpriseLook(ref.read(customizeProvider), math.Random()))),
        PfBtn(
          label: 'Reset these colours',
          icon: Icons.restart_alt,
          onPressed: overrides.isEmpty
              ? null
              : () {
                  final cur = ref.read(customizeProvider);
                  _n.set(dark ? cur.copyWith(darkColors: const {}) : cur.copyWith(lightColors: const {}));
                },
        ),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Screen colours: a colour set for every screen
// ---------------------------------------------------------------------------------------------------------------------

class SectionColours extends ConsumerWidget {
  const SectionColours({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final n = ref.read(customizeProvider.notifier);

    void rainbow() {
      final cur = ref.read(customizeProvider);
      final m = <String, SectionStyle>{};
      for (var i = 0; i < kStyleableScreens.length; i++) {
        m[kStyleableScreens[i].route] = SectionStyle(accent: kAccentSwatches[i % kAccentSwatches.length]);
      }
      n.set(cur.copyWith(sections: m));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Give any screen its own accent, page background and card colour. A screen you leave alone uses the colours above.', style: TextStyle(fontSize: 12.5, height: 1.45, color: p.textTertiary)),
      const SizedBox(height: 10),
      for (final d in kStyleableScreens)
        Builder(builder: (context) {
          final st = c.sectionOf(d.route);
          final shownAccent = st.accent != 0 ? Color(st.accent) : Color(c.accent);
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: p.surface2,
              borderRadius: BorderRadius.circular(PfShape.r(12)),
              child: InkWell(
                borderRadius: BorderRadius.circular(PfShape.r(12)),
                onTap: () => showSectionStyleSheet(context, d),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(PfShape.r(12)), border: Border.all(color: st.isEmpty ? p.borderSubtle : p.amber.withValues(alpha: 0.55))),
                  child: Row(children: [
                    Icon(_kScreenIcons[d.route] ?? Icons.crop_square, size: 20, color: st.accent != 0 ? shownAccent : p.textSecondary),
                    const SizedBox(width: 12),
                    Expanded(child: Text(c.navLabel(d.route, d.label), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                    if (st.accent != 0) _dot(shownAccent, p),
                    if (st.bg != 0) _dot(Color(st.bg), p),
                    if (st.card != 0) _dot(Color(st.card), p),
                    if (st.isEmpty) Text('App colours', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                    Icon(Icons.chevron_right, size: 20, color: p.textTertiary),
                  ]),
                ),
              ),
            ),
          );
        }),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        PfBtn(label: 'Colour every screen', icon: Icons.palette_outlined, onPressed: rainbow),
        PfBtn(label: 'Clear screen colours', icon: Icons.restart_alt, onPressed: c.sections.isEmpty ? null : () => n.set(ref.read(customizeProvider).copyWith(sections: const {}))),
      ]),
    ]);
  }

  static Widget _dot(Color color, PfPalette p) => Container(
        width: 16,
        height: 16,
        margin: const EdgeInsets.only(right: 5),
        decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: p.text.withValues(alpha: 0.3))),
      );
}

Future<void> showSectionStyleSheet(BuildContext context, NavDef def) {
  return showPfSheet<void>(context, title: '${def.label} colours', full: true, builder: (_) => _SectionSheet(def: def));
}

class _SectionSheet extends ConsumerWidget {
  final NavDef def;
  const _SectionSheet({required this.def});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final n = ref.read(customizeProvider.notifier);
    final st = c.sectionOf(def.route);
    final brightness = Theme.of(context).brightness;
    final base = paletteFor(c, brightness);
    final pal = paletteFor(c, brightness, path: def.route);

    void put(SectionStyle s) {
      final cur = ref.read(customizeProvider);
      final m = Map<String, SectionStyle>.from(cur.sections);
      if (s.isEmpty) {
        m.remove(def.route);
      } else {
        m[def.route] = s;
      }
      n.set(cur.copyWith(sections: m));
    }

    Future<void> pick(String title, int current, Color fallback, void Function(int) apply) async {
      final v = await showPfColorPicker(context, initial: current != 0 ? current : fallback.toARGB32(), title: title, allowReset: current != 0);
      if (v == null) return;
      apply(v == kPfColorReset ? 0 : v);
    }

    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Text('How ${def.label} looks. Only this screen changes. Leave a colour on “app colour” to keep using the global one.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary)),
      const SizedBox(height: 14),
      // live preview of this screen's colours
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: pal.bg, borderRadius: BorderRadius.circular(PfShape.r(16)), border: Border.all(color: pal.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(def.label, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: pal.text)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(PfShape.r(12)), border: Border.all(color: pal.borderSubtle)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('A card on this screen', style: TextStyle(fontWeight: FontWeight.w700, color: pal.text)),
              const SizedBox(height: 4),
              Text('Soft text, hints and captions look like this.', style: TextStyle(fontSize: 12.5, color: pal.textSecondary)),
              const SizedBox(height: 10),
              Row(children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: pal.amber, borderRadius: BorderRadius.circular(PfShape.r(8))), child: Text('Primary', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: pal.onAccent))),
                const SizedBox(width: 8),
                Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: pal.surface3, borderRadius: BorderRadius.circular(PfShape.r(8)), border: Border.all(color: pal.border)), child: Text('Secondary', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: pal.text))),
              ]),
            ]),
          ),
        ]),
      ),
      const CzLabel('Accent colour', hint: 'Buttons, highlights and selections on this screen.'),
      PfColorChoice(value: st.accent != 0 ? st.accent : c.accent, quick: kAccentSwatches, onChanged: (v) => put(st.copyWith(accent: v))),
      if (st.accent != 0) Padding(padding: const EdgeInsets.only(top: 6), child: TextButton.icon(onPressed: () => put(st.copyWith(accent: 0)), icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Use the app accent'))),
      const CzLabel('Background & cards'),
      CzColorRow(label: 'Page background', hint: st.bg == 0 ? 'App colour' : 'Cards and lines follow it', color: st.bg != 0 ? Color(st.bg) : base.bg, changed: st.bg != 0, onTap: () => pick('Page background', st.bg, base.bg, (v) => put(st.copyWith(bg: v))), onReset: () => put(st.copyWith(bg: 0))),
      CzColorRow(label: 'Cards & bars', hint: st.card == 0 ? 'App colour' : 'Your colour', color: st.card != 0 ? Color(st.card) : pal.surface, changed: st.card != 0, onTap: () => pick('Cards & bars', st.card, pal.surface, (v) => put(st.copyWith(card: v))), onReset: () => put(st.copyWith(card: 0))),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        PfBtn(
          label: 'Copy to every screen',
          icon: Icons.copy_all_outlined,
          onPressed: st.isEmpty
              ? null
              : () {
                  final cur = ref.read(customizeProvider);
                  n.set(cur.copyWith(sections: {for (final d in kStyleableScreens) d.route: st}));
                  toast(context, 'Applied to every screen.');
                },
        ),
        PfBtn(label: 'Reset this screen', icon: Icons.restart_alt, onPressed: st.isEmpty ? null : () => put(const SectionStyle())),
      ]),
    ]);
  }
}
