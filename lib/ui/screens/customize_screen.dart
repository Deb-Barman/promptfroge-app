import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../state/customize.dart';
import '../../state/device_settings.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_logo.dart';
import '../widgets/common.dart';
import '../widgets/pf_charts.dart' show PfPill;
import '../widgets/pf_chrome.dart';
import 'dna_settings.dart';

/// [hidden] with [id] shown (removed) or hidden (added).
Set<String> _flag(Set<String> hidden, String id, bool show) => show ? ({...hidden}..remove(id)) : {...hidden, id};

// ---------------------------------------------------------------------------------------------------------------------
// Small building blocks
// ---------------------------------------------------------------------------------------------------------------------

/// A collapsible card for one area of customisation.
class _Group extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool open;
  final List<Widget> children;
  const _Group({required this.icon, required this.title, required this.subtitle, required this.children, this.open = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borderSubtle)),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: open,
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(11)), child: Icon(icon, size: 19, color: p.amber)),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: p.textTertiary)),
            children: children,
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  final String? hint;
  const _Label(this.text, {this.hint});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.textSecondary)),
        if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint!, style: TextStyle(fontSize: 11.5, height: 1.4, color: p.textTertiary))),
      ]),
    );
  }
}

/// A row of single-choice chips.
class _Choice<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  const _Choice({required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options) PfChip(label: o.$2, selected: o.$1 == value, color: p.amber, onTap: () => onChanged(o.$1)),
    ]);
  }
}

class _SliderRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final VoidCallback? onReset;
  const _SliderRow({required this.label, required this.valueText, required this.value, required this.min, required this.max, required this.onChanged, this.divisions, this.onReset});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text))),
        Text(valueText, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.amber)),
        if (onReset != null) IconButton(visualDensity: VisualDensity.compact, tooltip: 'Reset', icon: Icon(Icons.restart_alt, size: 18, color: p.textTertiary), onPressed: onReset),
      ]),
      Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, divisions: divisions, onChanged: onChanged),
    ]);
  }
}

class _SwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow({required this.title, required this.value, required this.onChanged, this.subtitle});

  @override
  Widget build(BuildContext context) => SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)), subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(fontSize: 12)), value: value, onChanged: onChanged);
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _NavTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, color: p.amber, size: 21),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: p.textTertiary),
      onTap: onTap,
    );
  }
}

/// A tiny preview of a surface style: its background, a card and an accent dash.
class _StyleCard extends StatelessWidget {
  final String label;
  final List<int> colors;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;
  const _StyleCard({required this.label, required this.colors, required this.accent, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 92,
        child: Column(children: [
          Container(
            height: 58,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: Color(colors[0]), borderRadius: BorderRadius.circular(12), border: Border.all(color: selected ? p.amber : Color(colors[6]), width: selected ? 2.2 : 1)),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: Color(colors[1]), borderRadius: BorderRadius.circular(8), border: Border.all(color: Color(colors[5]))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(height: 5, width: 34, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 5),
                Container(height: 4, width: 50, decoration: BoxDecoration(color: Color(colors[3]), borderRadius: BorderRadius.circular(3))),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w500, color: selected ? p.amber : p.textSecondary)),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------------------------------------------------

/// Customize: the one place to change how Prompt Forge looks, what the menu shows and how each screen behaves.
class CustomizeScreen extends ConsumerStatefulWidget {
  const CustomizeScreen({super.key});

  @override
  ConsumerState<CustomizeScreen> createState() => _CustomizeScreenState();
}

class _CustomizeScreenState extends ConsumerState<CustomizeScreen> {
  late final TextEditingController _tagline = TextEditingController(text: ref.read(customizeProvider).tagline);

  @override
  void dispose() {
    _tagline.dispose();
    super.dispose();
  }

  CustomizeNotifier get _n => ref.read(customizeProvider.notifier);
  Customization get _c => ref.read(customizeProvider);

  void _set(Customization c) => _n.set(c);

  Future<void> _resetAll() async {
    final ok = await confirmDialog(context, title: 'Reset everything?', message: 'Colours, menu, dashboard, editor and library choices all go back to the defaults. Your prompts are not touched.', confirmLabel: 'Reset', destructive: true);
    if (!ok || !mounted) return;
    _n.reset();
    _tagline.text = Customization.kDefaultTagline;
    toast(context, 'Customize reset to the defaults.');
  }

  Future<void> _customAccent() async {
    final c = _c;
    final ctl = TextEditingController(text: '#${(c.accent & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}');
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            title: const Text('Custom accent'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Type a colour as hex, like #FF7A3D.'),
              const SizedBox(height: 12),
              TextField(controller: ctl, autofocus: true, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(errorText: error, prefixIcon: const Icon(Icons.palette_outlined))),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final t = ctl.text.trim().replaceAll('#', '');
                  final v = (t.length == 6) ? int.tryParse(t, radix: 16) : null;
                  if (v == null) {
                    setS(() => error = 'Use six hex digits, like FF7A3D.');
                    return;
                  }
                  Navigator.pop(ctx, 0xFF000000 | v);
                },
                child: const Text('Use colour'),
              ),
            ],
          ),
        );
      },
    );
    ctl.dispose();
    if (result != null) _set(_c.copyWith(accent: result));
  }

  Future<void> _copyLook() async {
    final text = const JsonEncoder.withIndent('  ').convert(_c.lookJson());
    await copyToClipboard(context, text, message: 'Your look is copied. Paste it on another device.');
  }

  Future<void> _pasteLook() async {
    final data = await Clipboard.getData('text/plain');
    final raw = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (raw.isEmpty) {
      toast(context, 'The clipboard is empty. Copy a look first.');
      return;
    }
    try {
      _n.applyLook(raw);
      _tagline.text = _c.tagline;
      toast(context, 'Look applied.');
    } catch (_) {
      toast(context, 'That is not a Prompt Forge look.');
    }
  }

  void _previewLoader() {
    final c = _c;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close preview',
      barrierColor: context.pf.bg,
      pageBuilder: (ctx, _, __) => GestureDetector(
        onTap: () => Navigator.pop(ctx),
        child: Scaffold(
          backgroundColor: context.pf.bg,
          body: SafeArea(
            child: Stack(children: [
              BrandSplash(loader: c.loader, tagline: c.tagline, tip: 'Tap anywhere to close the preview.'),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final ds = ref.watch(deviceSettingsProvider);
    final dev = ref.read(deviceSettingsProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Color(c.accent);

    return Scaffold(
      backgroundColor: p.bg,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        PfPageHeader(
          title: 'Customize',
          subtitle: 'Make Prompt Forge yours. Every change applies instantly and is kept on this device.',
          actions: [PfBtn(label: 'Reset all', icon: Icons.restart_alt, onPressed: _resetAll)],
        ),

        // ---------------------------------------------------------------- looks
        const _Label('One-tap looks'),
        SizedBox(
          height: 92,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final l in kLooks)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _StyleCard(
                  label: l.name,
                  colors: (l.mode == 'dark' ? PfPalette.darkStyles : PfPalette.lightStyles)[l.style]!,
                  accent: Color(l.accent),
                  selected: c.accent == l.accent && (l.mode == 'dark' ? (isDark && c.darkStyle == l.style) : (!isDark && c.lightStyle == l.style)),
                  onTap: () {
                    _set(l.mode == 'dark' ? c.copyWith(accent: l.accent, darkStyle: l.style) : c.copyWith(accent: l.accent, lightStyle: l.style));
                    dev.update(ds.copyWith(themeMode: l.mode == 'dark' ? ThemeMode.dark : ThemeMode.light));
                  },
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),

        // ---------------------------------------------------------------- appearance
        _Group(
          icon: Icons.palette_outlined,
          title: 'Appearance',
          subtitle: 'Theme, colour, brightness, size and motion',
          open: true,
          children: [
            const _Label('Theme'),
            _Choice<ThemeMode>(options: const [(ThemeMode.dark, 'Dark'), (ThemeMode.light, 'Light'), (ThemeMode.system, 'Follow system')], value: ds.themeMode, onChanged: (v) => dev.update(ds.copyWith(themeMode: v))),
            const _Label('Accent colour', hint: 'Buttons, selections and highlights.'),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in kAccentSwatches)
                GestureDetector(
                  onTap: () => _set(c.copyWith(accent: s)),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: Color(s), borderRadius: BorderRadius.circular(11), border: Border.all(color: c.accent == s ? p.text : Colors.transparent, width: 2.5)),
                    child: c.accent == s ? Icon(Icons.check, size: 19, color: ThemeData.estimateBrightnessForColor(Color(s)) == Brightness.dark ? Colors.white : const Color(0xFF111111)) : null,
                  ),
                ),
              GestureDetector(
                onTap: _customAccent,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), border: Border.all(color: p.borderStrong), gradient: const SweepGradient(colors: [Color(0xFFE5527A), Color(0xFFF2C94C), Color(0xFF4FAE7A), Color(0xFF3FB8D9), Color(0xFF9B7FE0), Color(0xFFE5527A)])),
                  child: kAccentSwatches.contains(c.accent) ? null : const Icon(Icons.check, size: 19, color: Colors.white),
                ),
              ),
            ]),
            const _Label('Dark surfaces'),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final s in kDarkStyles)
                  Padding(padding: const EdgeInsets.only(right: 10), child: _StyleCard(label: s.label, colors: PfPalette.darkStyles[s.id]!, accent: accent, selected: c.darkStyle == s.id, onTap: () => _set(c.copyWith(darkStyle: s.id)))),
              ]),
            ),
            const _Label('Light surfaces'),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final s in kLightStyles)
                  Padding(padding: const EdgeInsets.only(right: 10), child: _StyleCard(label: s.label, colors: PfPalette.lightStyles[s.id]!, accent: accent, selected: c.lightStyle == s.id, onTap: () => _set(c.copyWith(lightStyle: s.id)))),
              ]),
            ),
            const SizedBox(height: 14),
            _SliderRow(label: 'Brightness', valueText: '${(c.dim * 100).round()}%', value: c.dim, min: Customization.kMinDim, max: 1.0, onChanged: (v) => _set(c.copyWith(dim: v)), onReset: c.dim == 1.0 ? null : () => _set(c.copyWith(dim: 1.0))),
            _SliderRow(label: 'Night light', valueText: c.warmth <= 0 ? 'Off' : '${(c.warmth * 100).round()}%', value: c.warmth, min: 0, max: 1, onChanged: (v) => _set(c.copyWith(warmth: v)), onReset: c.warmth == 0 ? null : () => _set(c.copyWith(warmth: 0))),
            _SliderRow(label: 'Interface size', valueText: '${(ds.uiZoom * 100).round()}%', value: ds.uiZoom, min: kMinUiZoom, max: kMaxUiZoom, divisions: 16, onChanged: (v) => dev.update(ds.copyWith(uiZoom: double.parse(v.toStringAsFixed(2)))), onReset: ds.uiZoom == kDefaultUiZoom ? null : () => dev.update(ds.copyWith(uiZoom: kDefaultUiZoom))),
            _SliderRow(label: 'Text size', valueText: '${(ds.uiScale * 100).round()}%', value: ds.uiScale, min: 0.7, max: 1.5, divisions: 16, onChanged: (v) => dev.update(ds.copyWith(uiScale: double.parse(v.toStringAsFixed(2)))), onReset: ds.uiScale == 1.0 ? null : () => dev.update(ds.copyWith(uiScale: 1.0))),
            const _Label('Density', hint: 'How much room there is around controls.'),
            _Choice<String>(options: const [('compact', 'Compact'), ('comfortable', 'Comfortable'), ('spacious', 'Spacious')], value: c.density, onChanged: (v) => _set(c.copyWith(density: v))),
            const _Label('Animations', hint: 'Page transitions and the loading screen.'),
            _Choice<String>(options: const [('full', 'Full'), ('reduced', 'Reduced'), ('off', 'Off')], value: c.motion, onChanged: (v) => _set(c.copyWith(motion: v))),
            const _Label('Preview'),
            PfCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 38, height: 38, decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(11)), child: Icon(Icons.auto_awesome, color: p.amber, size: 20)),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Summarise a long article', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5))),
                  PfPill('82', p.green),
                ]),
                const SizedBox(height: 10),
                Text('This is how cards, buttons and chips look with your choices.', style: TextStyle(fontSize: 12.5, color: p.textSecondary)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  PfBtn(label: 'Primary', icon: Icons.add, primary: true, onPressed: () {}),
                  PfBtn(label: 'Secondary', onPressed: () {}),
                  PfChip(label: 'Selected', selected: true, color: p.amber, onTap: () {}),
                  PfChip(label: 'Chip', color: p.blue, onTap: () {}),
                ]),
              ]),
            ),
          ],
        ),

        // ---------------------------------------------------------------- loading screen
        _Group(
          icon: Icons.hourglass_top_rounded,
          title: 'Loading screen',
          subtitle: 'Animation, length and the line under the name',
          children: [
            const _Label('Animation'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final l in kLoaders) PfChip(label: l.label, selected: c.loader == l.id, color: p.amber, onTap: () => _set(c.copyWith(loader: l.id))),
            ]),
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(kLoaders.firstWhere((l) => l.id == c.loader).blurb, style: TextStyle(fontSize: 12, color: p.textTertiary))),
            const _Label('How long it stays', hint: 'At least this long on every launch. "Instant" opens as soon as your vault is ready.'),
            _Choice<int>(options: const [(0, 'Instant'), (1200, 'Quick'), (2600, 'Normal'), (4000, 'Relaxed')], value: c.splashMs, onChanged: (v) => _set(c.copyWith(splashMs: v))),
            const _Label('Line under the name'),
            TextField(
              controller: _tagline,
              maxLength: 60,
              decoration: const InputDecoration(hintText: Customization.kDefaultTagline, counterText: ''),
              onChanged: (v) => _set(c.copyWith(tagline: v.trim().isEmpty ? Customization.kDefaultTagline : v.trim())),
            ),
            const SizedBox(height: 10),
            Container(
              height: 250,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.borderSubtle)),
              child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: 340, height: 440, child: BrandSplash(key: ValueKey('${c.loader}|${c.tagline}|${c.accent}'), loader: c.loader, tagline: c.tagline, messages: const ['Opening your vault…']))),
            ),
            const SizedBox(height: 10),
            PfBtn(label: 'Preview full screen', icon: Icons.fullscreen, onPressed: _previewLoader),
          ],
        ),

        // ---------------------------------------------------------------- menu
        _Group(
          icon: Icons.menu_open,
          title: 'Menu & start page',
          subtitle: 'Reorder or hide screens, choose where the app opens',
          children: [
            const _Label('Open the app on'),
            PfSelect<String>(value: c.startRoute, options: [for (final d in kNavDefs) MapEntry(d.route, d.label)], onChanged: (v) => _set(c.copyWith(startRoute: v))),
            const _Label('Main menu', hint: 'Drag to reorder. Switch off what you never use. Customize and Settings always stay.'),
            _NavList(extra: false),
            const _Label('More'),
            _NavList(extra: true),
            Padding(padding: const EdgeInsets.only(top: 8), child: TextButton.icon(onPressed: () => _set(c.copyWith(navOrder: const [], navHidden: const {})), icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Restore the default menu'))),
          ],
        ),

        // ---------------------------------------------------------------- dashboard
        _Group(
          icon: Icons.space_dashboard_outlined,
          title: 'Dashboard',
          subtitle: 'Choose which cards you see',
          children: [
            for (final s in kDashboardSections) _SwitchRow(title: s.label, subtitle: s.hint, value: c.dash(s.id), onChanged: (v) => _set(c.copyWith(dashHidden: _flag(c.dashHidden, s.id, v)))),
            const _Label('Recent prompts shown'),
            _Choice<int>(options: const [(3, '3'), (5, '5'), (8, '8'), (12, '12')], value: c.dashRecent, onChanged: (v) => _set(c.copyWith(dashRecent: v))),
          ],
        ),

        // ---------------------------------------------------------------- editor
        _Group(
          icon: Icons.edit_outlined,
          title: 'Editor',
          subtitle: 'Rows, chips, typing and suggestions',
          children: [
            for (final s in kEditorParts) _SwitchRow(title: s.label, subtitle: s.hint, value: c.editor(s.id), onChanged: (v) => _set(c.copyWith(editorHidden: _flag(c.editorHidden, s.id, v)))),
            const SizedBox(height: 6),
            _NavTile(icon: Icons.build_circle_outlined, title: 'Quick tools', subtitle: 'Show or hide each tool in the row', onTap: () => _showToolsSheet(context)),
            _NavTile(icon: Icons.hub_outlined, title: 'Section chips (Prompt DNA)', subtitle: 'Add, edit, reorder or delete + Role, + Context …', onTap: () => showDnaElementsEditor(context)),
            _NavTile(icon: Icons.short_text, title: 'My quick chips', subtitle: c.chips.isEmpty ? 'Create text snippets that insert with one tap' : '${c.chips.length} of your own', onTap: () => showQuickChipsEditor(context)),
            const _Label('Typing'),
            PfSelect<String>(value: ds.editorFont, options: [for (final f in kEditorFonts) MapEntry(f.id, f.label)], onChanged: (v) => dev.update(ds.copyWith(editorFont: v))),
            const SizedBox(height: 8),
            _SliderRow(label: 'Editor text size', valueText: '${ds.editorFontSize.round()} pt', value: ds.editorFontSize, min: 11, max: 24, divisions: 13, onChanged: (v) => dev.update(ds.copyWith(editorFontSize: v.roundToDouble()))),
            _SwitchRow(title: 'Line numbers', value: ds.lineNumbers, onChanged: (v) => dev.update(ds.copyWith(lineNumbers: v))),
            _SwitchRow(title: 'Word wrap', value: ds.wordWrap, onChanged: (v) => dev.update(ds.copyWith(wordWrap: v))),
            _SwitchRow(title: 'Syntax highlighting', value: ds.highlight, onChanged: (v) => dev.update(ds.copyWith(highlight: v))),
            _SwitchRow(title: 'Suggestions while typing', value: ds.suggestionsEnabled, onChanged: (v) => dev.update(ds.copyWith(suggestionsEnabled: v))),
            _SwitchRow(title: 'Enter inserts the suggestion', subtitle: 'Instead of starting a new line', value: ds.enterAccepts, onChanged: ds.suggestionsEnabled ? (v) => dev.update(ds.copyWith(enterAccepts: v)) : (_) {}),
            _SwitchRow(title: 'Live analyzer score', value: ds.analyzerLive, onChanged: (v) => dev.update(ds.copyWith(analyzerLive: v))),
            const _Label('Line spacing'),
            _Choice<String>(options: const [('compact', 'Compact'), ('relaxed', 'Relaxed'), ('loose', 'Loose')], value: ds.lineHeight, onChanged: (v) => dev.update(ds.copyWith(lineHeight: v))),
            const _Label('Autosave after'),
            _Choice<int>(options: const [(400, '0.4 s'), (900, '0.9 s'), (1500, '1.5 s'), (3000, '3 s')], value: ds.autosaveMs, onChanged: (v) => dev.update(ds.copyWith(autosaveMs: v))),
          ],
        ),

        // ---------------------------------------------------------------- library
        _Group(
          icon: Icons.menu_book_outlined,
          title: 'Library',
          subtitle: 'How the list starts out',
          children: [
            const _Label('Sort by'),
            _Choice<String>(options: const [('updated', 'Recently updated'), ('created', 'Newest'), ('title', 'Title'), ('used', 'Most used')], value: c.libSort, onChanged: (v) => _set(c.copyWith(libSort: v))),
            const _Label('Show', hint: 'Scrolling the whole list stays smooth: only the rows on screen are drawn.'),
            _Choice<int>(options: const [(0, 'Scroll all'), (25, '25 per page'), (50, '50 per page'), (100, '100 per page')], value: c.libPerPage, onChanged: (v) => _set(c.copyWith(libPerPage: v))),
          ],
        ),

        // ---------------------------------------------------------------- share + reset
        _Group(
          icon: Icons.ios_share,
          title: 'Share & reset',
          subtitle: 'Move your look to another device',
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              PfBtn(label: 'Copy my look', icon: Icons.copy_all_outlined, onPressed: _copyLook),
              PfBtn(label: 'Paste a look', icon: Icons.content_paste, onPressed: _pasteLook),
              PfBtn(
                label: 'Reset the look',
                icon: Icons.restart_alt,
                onPressed: !c.lookChanged && c.loader == 'orbit'
                    ? null
                    : () {
                        _n.resetLook();
                        _tagline.text = Customization.kDefaultTagline;
                      },
              ),
            ]),
            Padding(padding: const EdgeInsets.only(top: 10), child: Text('A look is the colours, surfaces, brightness, density, animation and loading screen. It does not include your prompts or menu.', style: TextStyle(fontSize: 12, height: 1.45, color: p.textTertiary))),
          ],
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Menu reorder list
// ---------------------------------------------------------------------------------------------------------------------

class _NavList extends ConsumerWidget {
  final bool extra;
  const _NavList({required this.extra});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final items = c.orderedNav(extra: extra);
    final n = ref.read(customizeProvider.notifier);

    List<String> fullOrder(List<NavDef> changed) {
      final other = c.orderedNav(extra: !extra);
      return [for (final d in (extra ? [...other, ...changed] : [...changed, ...other])) d.route];
    }

    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: items.length,
      onReorder: (from, to) {
        if (to > from) to -= 1;
        final list = [...items];
        list.insert(to, list.removeAt(from));
        n.set(c.copyWith(navOrder: fullOrder(list)));
      },
      itemBuilder: (context, i) {
        final d = items[i];
        final visible = c.navVisible(d.route);
        return Container(
          key: ValueKey(d.route),
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.borderSubtle)),
          child: Row(children: [
            ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.fromLTRB(10, 12, 8, 12), child: Icon(Icons.drag_indicator, size: 19, color: p.textTertiary))),
            Expanded(child: Text(d.label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: visible ? p.text : p.textTertiary))),
            Switch(
              value: visible,
              onChanged: (v) => n.set(c.copyWith(navHidden: v ? ({...c.navHidden}..remove(d.route)) : {...c.navHidden, d.route})),
            ),
          ]),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Sheets
// ---------------------------------------------------------------------------------------------------------------------

Future<void> _showToolsSheet(BuildContext context) {
  return showPfSheet<void>(context, title: 'Quick tools', full: true, builder: (_) => const _ToolsSheet());
}

class _ToolsSheet extends ConsumerWidget {
  const _ToolsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final n = ref.read(customizeProvider.notifier);
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('The row under the editor toolbar. Switch off the tools you never use.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary))),
      for (final t in kQuickTools) _SwitchRow(title: t.label, value: c.tool(t.id), onChanged: (v) => n.set(c.copyWith(toolsHidden: _flag(c.toolsHidden, t.id, v)))),
      Padding(padding: const EdgeInsets.only(top: 8), child: TextButton.icon(onPressed: () => n.set(c.copyWith(toolsHidden: const {})), icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Show all tools'))),
    ]);
  }
}

/// Add, edit, reorder and delete the text chips that sit at the end of the editor's quick tools row.
Future<void> showQuickChipsEditor(BuildContext context) {
  return showPfSheet<void>(context, title: 'My quick chips', full: true, builder: (_) => const _ChipsSheet());
}

class _ChipsSheet extends ConsumerWidget {
  const _ChipsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final n = ref.read(customizeProvider.notifier);

    Future<void> edit(QuickChip? existing) async {
      final result = await showPfSheet<QuickChip>(context, title: existing == null ? 'New chip' : 'Edit chip', full: true, builder: (_) => _ChipForm(existing: existing));
      if (result == null) return;
      final list = [...ref.read(customizeProvider).chips];
      final i = list.indexWhere((x) => x.id == result.id);
      if (i >= 0) {
        list[i] = result;
      } else {
        list.add(result);
      }
      n.set(ref.read(customizeProvider).copyWith(chips: list));
    }

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: Text('A chip inserts its text at the cursor with one tap. Use them for phrases, role lines or formats you type again and again.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary)),
      ),
      if (c.chips.isEmpty)
        Padding(padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 24), child: Text('No chips yet. Add your first one.', style: TextStyle(color: p.textTertiary)))
      else
        Flexible(
          child: ReorderableListView.builder(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            itemCount: c.chips.length,
            onReorder: (from, to) {
              if (to > from) to -= 1;
              final list = [...c.chips];
              list.insert(to, list.removeAt(from));
              n.set(c.copyWith(chips: list));
            },
            itemBuilder: (context, i) {
              final chip = c.chips[i];
              return Container(
                key: ValueKey(chip.id),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderSubtle)),
                child: Row(children: [
                  ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.fromLTRB(12, 14, 8, 14), child: Icon(Icons.drag_indicator, size: 20, color: p.textTertiary))),
                  Expanded(
                    child: InkWell(
                      onTap: () => edit(chip),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(chip.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                          const SizedBox(height: 2),
                          Text(chip.text.replaceAll('\n', ' ⏎ '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                        ]),
                      ),
                    ),
                  ),
                  IconButton(tooltip: 'Edit', icon: Icon(Icons.edit_outlined, size: 19, color: p.textSecondary), onPressed: () => edit(chip)),
                  IconButton(
                    tooltip: 'Delete',
                    icon: Icon(Icons.delete_outline, size: 20, color: p.red),
                    onPressed: () async {
                      final ok = await confirmDialog(context, title: 'Delete “${chip.label}”?', message: 'The chip is removed from the editor.', confirmLabel: 'Delete', destructive: true);
                      if (ok) n.set(ref.read(customizeProvider).copyWith(chips: [for (final x in ref.read(customizeProvider).chips) if (x.id != chip.id) x]));
                    },
                  ),
                ]),
              );
            },
          ),
        ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
        child: Row(children: [PfBtn(label: 'Add chip', icon: Icons.add, primary: true, onPressed: () => edit(null))]),
      ),
    ]);
  }
}

class _ChipForm extends StatefulWidget {
  final QuickChip? existing;
  const _ChipForm({required this.existing});

  @override
  State<_ChipForm> createState() => _ChipFormState();
}

class _ChipFormState extends State<_ChipForm> {
  late final TextEditingController _label = TextEditingController(text: widget.existing?.label ?? '');
  late final TextEditingController _text = TextEditingController(text: widget.existing?.text ?? '');
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final label = _label.text.trim();
    if (label.isEmpty) {
      setState(() => _error = 'Give the chip a short name.');
      return;
    }
    if (_text.text.isEmpty) {
      setState(() => _error = 'Add the text it should insert.');
      return;
    }
    Navigator.pop(context, QuickChip(id: widget.existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(), label: label, text: _text.text));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label('Name on the chip'),
            TextField(controller: _label, maxLength: 24, decoration: const InputDecoration(hintText: 'e.g. Be concise', counterText: ''), onChanged: (_) => setState(() => _error = null)),
            const _Label('Text to insert', hint: 'Line breaks are kept. It is inserted where your cursor is.'),
            TextField(controller: _text, minLines: 4, maxLines: 10, decoration: InputDecoration(hintText: 'Answer in at most three sentences.', errorText: _error), onChanged: (_) => setState(() => _error = null)),
          ]),
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
        child: Row(children: [
          PfBtn(label: 'Save', icon: Icons.check, primary: true, onPressed: _save),
          const SizedBox(width: 8),
          PfBtn(label: 'Cancel', onPressed: () => Navigator.pop(context)),
        ]),
      ),
    ]);
  }
}
