import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../state/customize.dart';
import '../../state/device_settings.dart';
import '../theme/app_theme.dart';
import '../theme/section_theme.dart';
import '../widgets/brand_logo.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';
import '../widgets/pf_charts.dart' show PfPill;
import '../widgets/pf_chrome.dart';
import 'customize_chips.dart';
import 'customize_colors.dart';
import 'customize_parts.dart';
import 'dna_settings.dart';

export 'customize_chips.dart' show showQuickChipsEditor;

/// [hidden] with [id] shown (removed) or hidden (added).
Set<String> _flag(Set<String> hidden, String id, bool show) => show ? ({...hidden}..remove(id)) : {...hidden, id};

/// The colours of a palette in the order [CzStyleCard] reads them.
List<int> _swatchOf(PfPalette p) => [p.bg, p.surface, p.surface2, p.surface3, p.raised, p.borderSubtle, p.border].map((c) => c.toARGB32()).toList();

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
  late final TextEditingController _drawerTitle = TextEditingController(text: ref.read(customizeProvider).drawerTitle);
  late final TextEditingController _dashTitle = TextEditingController(text: ref.read(customizeProvider).dashTitle);
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _tagline.dispose();
    _drawerTitle.dispose();
    _dashTitle.dispose();
    _search.dispose();
    super.dispose();
  }

  CustomizeNotifier get _n => ref.read(customizeProvider.notifier);
  Customization get _c => ref.read(customizeProvider);

  /// Changes the settings from their latest value (never from a stale copy).
  void _upd(Customization Function(Customization x) f) => _n.set(f(_c));

  /// Text fields follow the settings after something replaced many of them at once (undo, reset, a pasted look).
  void _syncFields() {
    final c = _c;
    _tagline.text = c.tagline;
    _drawerTitle.text = c.drawerTitle;
    _dashTitle.text = c.dashTitle;
  }

  Future<void> _resetAll() async {
    final ok = await confirmDialog(context, title: 'Reset everything?', message: 'Colours, menu, dashboard, editor and library choices all go back to the defaults. Your saved looks and your prompts are not touched. You can undo this.', confirmLabel: 'Reset', destructive: true);
    if (!ok || !mounted) return;
    _n.reset();
    _syncFields();
    toast(context, 'Customize reset to the defaults.');
  }

  Future<void> _customAccent() async {
    final v = await showPfColorPicker(context, initial: _c.accent, title: 'Accent colour', allowReset: _c.accent != kDefaultAccent);
    if (v == null) return;
    _upd((x) => x.copyWith(accent: v == kPfColorReset ? kDefaultAccent : v));
  }

  Future<void> _pickLoaderColor() async {
    final v = await showPfColorPicker(context, initial: _c.loaderColor != 0 ? _c.loaderColor : _c.accent, title: 'Loading animation colour', allowReset: _c.loaderColor != 0);
    if (v == null) return;
    _upd((x) => x.copyWith(loaderColor: v == kPfColorReset ? 0 : v));
  }

  Future<void> _copyLook() async {
    final text = const JsonEncoder.withIndent('  ').convert(_c.lookJson());
    await copyToClipboard(context, text, message: 'Your look is copied. Paste it on another device.');
  }

  Future<void> _copyEverything() async {
    final text = const JsonEncoder.withIndent('  ').convert(_c.toJson());
    await copyToClipboard(context, text, message: 'Your whole setup is copied. Paste it on another device.');
  }

  Future<String?> _clipboard(String emptyMessage) async {
    final data = await Clipboard.getData('text/plain');
    final raw = data?.text?.trim() ?? '';
    if (!mounted) return null;
    if (raw.isEmpty) {
      toast(context, emptyMessage);
      return null;
    }
    return raw;
  }

  Future<void> _pasteLook() async {
    final raw = await _clipboard('The clipboard is empty. Copy a look first.');
    if (raw == null) return;
    try {
      _n.applyLook(raw);
      _syncFields();
      toast(context, 'Look applied.');
    } catch (_) {
      toast(context, 'That is not a Prompt Forge look.');
    }
  }

  Future<void> _pasteEverything() async {
    final raw = await _clipboard('The clipboard is empty. Copy your setup first.');
    if (raw == null) return;
    try {
      _n.applyEverything(raw);
      _syncFields();
      toast(context, 'Setup applied.');
    } catch (_) {
      toast(context, 'That is not a Prompt Forge setup.');
    }
  }

  Future<void> _saveLook() async {
    final name = await textPrompt(context, title: 'Save this look', label: 'Name', confirmLabel: 'Save');
    if (name == null || !mounted) return;
    _n.saveLook(name);
    toast(context, 'Saved in My looks.');
  }

  Future<void> _lookActions(SavedLook l) {
    return showPfSheet<void>(
      context,
      title: l.name,
      builder: (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 16), children: [
        ListTile(
          leading: const Icon(Icons.check_circle_outline),
          title: const Text('Use this look'),
          onTap: () {
            Navigator.pop(ctx);
            _n.applySavedLook(l.id);
            _syncFields();
          },
        ),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Rename'),
          onTap: () async {
            Navigator.pop(ctx);
            final name = await textPrompt(context, title: 'Rename look', label: 'Name', initial: l.name);
            if (name != null) _n.renameLook(l.id, name);
          },
        ),
        ListTile(
          leading: const Icon(Icons.copy_all_outlined),
          title: const Text('Copy as text'),
          onTap: () {
            Navigator.pop(ctx);
            copyToClipboard(context, const JsonEncoder.withIndent('  ').convert(l.look), message: 'Look copied.');
          },
        ),
        ListTile(
          leading: Icon(Icons.delete_outline, color: context.pf.red),
          title: Text('Delete', style: TextStyle(color: context.pf.red)),
          onTap: () {
            Navigator.pop(ctx);
            _n.deleteLook(l.id);
          },
        ),
      ]),
    );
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

  bool _show(String text) => _query.isEmpty || text.toLowerCase().contains(_query);

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final ds = ref.watch(deviceSettingsProvider);
    final dev = ref.read(deviceSettingsProvider.notifier);
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final accent = Color(c.accent);
    final searching = _query.isNotEmpty;

    // which areas hold a change of yours (shows the dot, and enables "Reset this section")
    final appearanceChanged = c.accent != kDefaultAccent || c.darkStyle != 'midnight' || c.lightStyle != 'paper' || c.dim != 1.0 || c.warmth != 0 || c.density != 'comfortable' || c.motion != 'full' || c.highContrast;
    final colorsChanged = c.darkColors.isNotEmpty || c.lightColors.isNotEmpty;
    final screensChanged = c.sections.isNotEmpty;
    final typeChanged = c.uiFont != 'inter' || c.corners != 'rounded';
    final loaderChanged = c.loader != 'orbit' || c.loaderColor != 0 || c.splashMs != 2600 || c.tagline != Customization.kDefaultTagline;
    final menuChanged = c.navOrder.isNotEmpty || c.navHidden.isNotEmpty || c.navLabels.isNotEmpty || c.startRoute != '/dashboard' || c.drawerTitle != Customization.kDefaultDrawerTitle;
    final dashChanged = c.dashHidden.isNotEmpty || c.dashRecent != 5 || c.dashTitle != Customization.kDefaultDashTitle;
    final editorChanged = c.editorHidden.isNotEmpty || c.toolsHidden.isNotEmpty || c.chips.isNotEmpty || c.chipStyle != 'soft';
    final libraryChanged = c.libSort != 'updated' || c.libPerPage != 0;

    final groups = <Widget>[
      // ---------------------------------------------------------------- appearance
      if (_show('appearance theme dark light accent colour brightness night light interface text size density animations motion contrast surfaces'))
        CzGroup(
          icon: Icons.palette_outlined,
          title: 'Appearance',
          subtitle: 'Theme, colour, brightness, size and motion',
          open: true,
          changed: appearanceChanged,
          onReset: () => _upd((x) => x.copyWith(accent: kDefaultAccent, darkStyle: 'midnight', lightStyle: 'paper', dim: 1.0, warmth: 0.0, density: 'comfortable', motion: 'full', highContrast: false)),
          children: [
            const CzLabel('Theme'),
            CzChoice<ThemeMode>(options: const [(ThemeMode.dark, 'Dark'), (ThemeMode.light, 'Light'), (ThemeMode.system, 'Follow system')], value: ds.themeMode, onChanged: (v) => dev.update(ds.copyWith(themeMode: v))),
            const CzLabel('Accent colour', hint: 'Buttons, selections and highlights. Tap the rainbow circle for any colour.'),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in kAccentSwatches)
                GestureDetector(
                  onTap: () => _upd((x) => x.copyWith(accent: s)),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: Color(s), borderRadius: BorderRadius.circular(PfShape.r(11)), border: Border.all(color: c.accent == s ? p.text : Colors.transparent, width: 2.5)),
                    child: c.accent == s ? Icon(Icons.check, size: 19, color: ThemeData.estimateBrightnessForColor(Color(s)) == Brightness.dark ? Colors.white : const Color(0xFF111111)) : null,
                  ),
                ),
              GestureDetector(
                onTap: _customAccent,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: kAccentSwatches.contains(c.accent) ? null : accent,
                    borderRadius: BorderRadius.circular(PfShape.r(11)),
                    border: Border.all(color: kAccentSwatches.contains(c.accent) ? p.borderStrong : p.text, width: kAccentSwatches.contains(c.accent) ? 1 : 2.5),
                    gradient: kAccentSwatches.contains(c.accent) ? const SweepGradient(colors: [Color(0xFFE5527A), Color(0xFFF2C94C), Color(0xFF4FAE7A), Color(0xFF3FB8D9), Color(0xFF9B7FE0), Color(0xFFE5527A)]) : null,
                  ),
                  child: Icon(kAccentSwatches.contains(c.accent) ? Icons.add : Icons.edit, size: 18, color: Colors.white),
                ),
              ),
            ]),
            const CzLabel('Dark surfaces'),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final s in kDarkStyles)
                  Padding(padding: const EdgeInsets.only(right: 10), child: CzStyleCard(label: s.label, colors: PfPalette.darkStyles[s.id]!, accent: accent, selected: c.darkStyle == s.id, onTap: () => _upd((x) => x.copyWith(darkStyle: s.id)))),
              ]),
            ),
            const CzLabel('Light surfaces'),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final s in kLightStyles)
                  Padding(padding: const EdgeInsets.only(right: 10), child: CzStyleCard(label: s.label, colors: PfPalette.lightStyles[s.id]!, accent: accent, selected: c.lightStyle == s.id, onTap: () => _upd((x) => x.copyWith(lightStyle: s.id)))),
              ]),
            ),
            const SizedBox(height: 14),
            CzSliderRow(label: 'Brightness', valueText: '${(c.dim * 100).round()}%', value: c.dim, min: Customization.kMinDim, max: 1.0, onChanged: (v) => _upd((x) => x.copyWith(dim: v)), onReset: c.dim == 1.0 ? null : () => _upd((x) => x.copyWith(dim: 1.0))),
            CzSliderRow(label: 'Night light', valueText: c.warmth <= 0 ? 'Off' : '${(c.warmth * 100).round()}%', value: c.warmth, min: 0, max: 1, onChanged: (v) => _upd((x) => x.copyWith(warmth: v)), onReset: c.warmth == 0 ? null : () => _upd((x) => x.copyWith(warmth: 0))),
            CzSliderRow(label: 'Interface size', valueText: '${(ds.uiZoom * 100).round()}%', value: ds.uiZoom, min: kMinUiZoom, max: kMaxUiZoom, divisions: 16, onChanged: (v) => dev.update(ds.copyWith(uiZoom: double.parse(v.toStringAsFixed(2)))), onReset: ds.uiZoom == kDefaultUiZoom ? null : () => dev.update(ds.copyWith(uiZoom: kDefaultUiZoom))),
            CzSliderRow(label: 'Text size', valueText: '${(ds.uiScale * 100).round()}%', value: ds.uiScale, min: 0.7, max: 1.5, divisions: 16, onChanged: (v) => dev.update(ds.copyWith(uiScale: double.parse(v.toStringAsFixed(2)))), onReset: ds.uiScale == 1.0 ? null : () => dev.update(ds.copyWith(uiScale: 1.0))),
            const CzLabel('Density', hint: 'How much room there is around controls.'),
            CzChoice<String>(options: const [('compact', 'Compact'), ('comfortable', 'Comfortable'), ('spacious', 'Spacious')], value: c.density, onChanged: (v) => _upd((x) => x.copyWith(density: v))),
            const CzLabel('Animations', hint: 'Page transitions and the loading screen.'),
            CzChoice<String>(options: const [('full', 'Full'), ('reduced', 'Reduced'), ('off', 'Off')], value: c.motion, onChanged: (v) => _upd((x) => x.copyWith(motion: v))),
            const SizedBox(height: 6),
            CzSwitchRow(title: 'High contrast', subtitle: 'Stronger lines and clearer soft text', value: c.highContrast, onChanged: (v) => _upd((x) => x.copyWith(highContrast: v))),
            const CzLabel('Preview'),
            PfCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 38, height: 38, decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(PfShape.r(11))), child: Icon(Icons.auto_awesome, color: p.amber, size: 20)),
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

      // ---------------------------------------------------------------- colour studio
      if (_show('colour studio colors background cards text borders status success danger readability contrast accent editor'))
        CzGroup(
          icon: Icons.colorize_outlined,
          title: 'Colour studio',
          subtitle: 'Every colour of the app, any colour you like',
          open: searching,
          changed: colorsChanged,
          onReset: () => _upd((x) => x.copyWith(darkColors: const {}, lightColors: const {})),
          children: const [ColourStudio()],
        ),

      // ---------------------------------------------------------------- screens
      if (_show('screens sections colour each page dashboard editor library builder accent background cards paint'))
        CzGroup(
          icon: Icons.format_paint_outlined,
          title: 'Screen colours',
          subtitle: 'A colour set for Dashboard, Editor, Library and every other screen',
          open: searching,
          changed: screensChanged,
          onReset: () => _upd((x) => x.copyWith(sections: const {})),
          children: const [SectionColours()],
        ),

      // ---------------------------------------------------------------- type & shape
      if (_show('typography font type shape corners radius round sharp style'))
        CzGroup(
          icon: Icons.text_fields,
          title: 'Font & shape',
          subtitle: 'The app font and how round the corners are',
          open: searching,
          changed: typeChanged,
          onReset: () => _upd((x) => x.copyWith(uiFont: 'inter', corners: 'rounded')),
          children: [
            const CzLabel('App font', hint: 'Used for every screen. The editor has its own font under Editor.'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in kUiFonts)
                GestureDetector(
                  onTap: () => _upd((x) => x.copyWith(uiFont: f.id)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: c.uiFont == f.id ? p.amber.withValues(alpha: 0.16) : p.surface3, borderRadius: BorderRadius.circular(PfShape.r(10)), border: Border.all(color: c.uiFont == f.id ? p.amber : p.border)),
                    child: Text(f.label, style: TextStyle(fontFamily: AppTheme.fontStack(f.id).first, fontFamilyFallback: AppTheme.fontStack(f.id), fontSize: 13.5, fontWeight: FontWeight.w600, color: c.uiFont == f.id ? p.amber : p.textSecondary)),
                  ),
                ),
            ]),
            const CzLabel('Corners', hint: 'Cards, buttons, inputs, menus and dialogs.'),
            CzChoice<String>(options: [for (final s in kCornerStyles) (s.id, s.label)], value: c.corners, onChanged: (v) => _upd((x) => x.copyWith(corners: v))),
            const SizedBox(height: 12),
            PfCard(
              child: Row(children: [
                Expanded(child: Text('The quick brown fox jumps over the lazy dog.', style: TextStyle(fontSize: 14, color: p.textSecondary))),
                const SizedBox(width: 10),
                PfBtn(label: 'Button', primary: true, onPressed: () {}),
              ]),
            ),
          ],
        ),

      // ---------------------------------------------------------------- loading screen
      if (_show('loading screen splash animation orbit pulse forge dots tagline colour'))
        CzGroup(
          icon: Icons.hourglass_top_rounded,
          title: 'Loading screen',
          subtitle: 'Animation, colour, length and the line under the name',
          open: searching,
          changed: loaderChanged,
          onReset: () {
            _upd((x) => x.copyWith(loader: 'orbit', loaderColor: 0, splashMs: 2600, tagline: Customization.kDefaultTagline));
            _syncFields();
          },
          children: [
            const CzLabel('Animation'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final l in kLoaders) PfChip(label: l.label, selected: c.loader == l.id, color: p.amber, onTap: () => _upd((x) => x.copyWith(loader: l.id))),
            ]),
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(kLoaders.firstWhere((l) => l.id == c.loader).blurb, style: TextStyle(fontSize: 12, color: p.textTertiary))),
            const CzLabel('Animation colour', hint: 'Any colour. By default it uses your accent.'),
            CzColorRow(label: 'Loading colour', hint: c.loaderColor == 0 ? 'Same as the accent' : 'Your colour', color: c.loaderColor != 0 ? Color(c.loaderColor) : accent, changed: c.loaderColor != 0, onTap: _pickLoaderColor, onReset: () => _upd((x) => x.copyWith(loaderColor: 0))),
            const CzLabel('How long it stays', hint: 'At least this long on every launch. "Instant" opens as soon as your vault is ready.'),
            CzChoice<int>(options: const [(0, 'Instant'), (1200, 'Quick'), (2600, 'Normal'), (4000, 'Relaxed')], value: c.splashMs, onChanged: (v) => _upd((x) => x.copyWith(splashMs: v))),
            const CzLabel('Line under the name'),
            TextField(
              controller: _tagline,
              maxLength: 60,
              decoration: const InputDecoration(hintText: Customization.kDefaultTagline, counterText: ''),
              onChanged: (v) => _upd((x) => x.copyWith(tagline: v.trim().isEmpty ? Customization.kDefaultTagline : v.trim())),
            ),
            const SizedBox(height: 10),
            Container(
              height: 250,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(PfShape.r(14)), border: Border.all(color: p.borderSubtle)),
              child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: 340, height: 440, child: BrandSplash(key: ValueKey('${c.loader}|${c.tagline}|${c.accent}|${c.loaderColor}'), loader: c.loader, tagline: c.tagline, messages: const ['Opening your vault…']))),
            ),
            const SizedBox(height: 10),
            PfBtn(label: 'Preview full screen', icon: Icons.fullscreen, onPressed: _previewLoader),
          ],
        ),

      // ---------------------------------------------------------------- menu
      if (_show('menu start page drawer reorder hide rename navigation open app screens'))
        CzGroup(
          icon: Icons.menu_open,
          title: 'Menu & start page',
          subtitle: 'Reorder, hide or rename screens, choose where the app opens',
          open: searching,
          changed: menuChanged,
          onReset: () {
            _upd((x) => x.copyWith(navOrder: const [], navHidden: const {}, navLabels: const {}, startRoute: '/dashboard', drawerTitle: Customization.kDefaultDrawerTitle));
            _syncFields();
          },
          children: [
            const CzLabel('Open the app on'),
            PfSelect<String>(value: c.startRoute, options: [for (final d in kNavDefs) MapEntry(d.route, c.navLabel(d.route, d.label))], onChanged: (v) => _upd((x) => x.copyWith(startRoute: v))),
            const CzLabel('Name at the top of the menu'),
            TextField(
              controller: _drawerTitle,
              maxLength: 28,
              decoration: const InputDecoration(hintText: Customization.kDefaultDrawerTitle, counterText: ''),
              onChanged: (v) => _upd((x) => x.copyWith(drawerTitle: v.trim().isEmpty ? Customization.kDefaultDrawerTitle : v.trim())),
            ),
            const CzLabel('Main menu', hint: 'Drag to reorder. Switch off what you never use. Customize and Settings always stay.'),
            const _NavList(extra: false),
            const CzLabel('More'),
            const _NavList(extra: true),
            const SizedBox(height: 4),
            CzNavTile(icon: Icons.drive_file_rename_outline, title: 'Rename menu entries', subtitle: c.navLabels.isEmpty ? 'Call Library "Vault", Learn "School" …' : '${c.navLabels.length} renamed', onTap: () => showPfSheet<void>(context, title: 'Rename menu entries', full: true, builder: (_) => const _RenameSheet())),
            Padding(padding: const EdgeInsets.only(top: 4), child: TextButton.icon(onPressed: () => _upd((x) => x.copyWith(navOrder: const [], navHidden: const {})), icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Restore the default menu order'))),
          ],
        ),

      // ---------------------------------------------------------------- dashboard
      if (_show('dashboard cards numbers momentum health recent pinned title home'))
        CzGroup(
          icon: Icons.space_dashboard_outlined,
          title: 'Dashboard',
          subtitle: 'Choose which cards you see, and the title',
          open: searching,
          changed: dashChanged,
          onReset: () {
            _upd((x) => x.copyWith(dashHidden: const {}, dashRecent: 5, dashTitle: Customization.kDefaultDashTitle));
            _syncFields();
          },
          children: [
            const CzLabel('Title'),
            TextField(
              controller: _dashTitle,
              maxLength: 40,
              decoration: const InputDecoration(hintText: Customization.kDefaultDashTitle, counterText: ''),
              onChanged: (v) => _upd((x) => x.copyWith(dashTitle: v.trim().isEmpty ? Customization.kDefaultDashTitle : v.trim())),
            ),
            const SizedBox(height: 6),
            for (final s in kDashboardSections) CzSwitchRow(title: s.label, subtitle: s.hint, value: c.dash(s.id), onChanged: (v) => _upd((x) => x.copyWith(dashHidden: _flag(x.dashHidden, s.id, v)))),
            const CzLabel('Recent prompts shown'),
            CzChoice<int>(options: const [(3, '3'), (5, '5'), (8, '8'), (12, '12')], value: c.dashRecent, onChanged: (v) => _upd((x) => x.copyWith(dashRecent: v))),
          ],
        ),

      // ---------------------------------------------------------------- editor
      if (_show('editor rows chips quick tools typing suggestions font line numbers autosave section prompt dna role task format'))
        CzGroup(
          icon: Icons.edit_outlined,
          title: 'Editor',
          subtitle: 'Rows, chips, typing and suggestions',
          open: searching,
          changed: editorChanged,
          onReset: () => _upd((x) => x.copyWith(editorHidden: const {}, toolsHidden: const {}, chips: const [], chipStyle: 'soft')),
          children: [
            for (final s in kEditorParts) CzSwitchRow(title: s.label, subtitle: s.hint, value: c.editor(s.id), onChanged: (v) => _upd((x) => x.copyWith(editorHidden: _flag(x.editorHidden, s.id, v)))),
            const SizedBox(height: 6),
            CzNavTile(icon: Icons.hub_outlined, title: 'Section chips (Prompt DNA)', subtitle: 'Add your own Role, Task, Format … edit, recolour, reorder or delete', onTap: () => showDnaElementsEditor(context)),
            CzNavTile(icon: Icons.add_circle_outline, title: 'Add a section chip', subtitle: 'Make a new + chip for the editor in a few taps', onTap: () => showDnaElementForm(context, ref)),
            CzNavTile(icon: Icons.short_text, title: 'My quick chips', subtitle: c.chips.isEmpty ? 'Create text snippets that insert with one tap' : '${c.chips.length} of your own', onTap: () => showQuickChipsEditor(context)),
            CzNavTile(icon: Icons.build_circle_outlined, title: 'Quick tools', subtitle: 'Show or hide each tool in the row', onTap: () => showPfSheet<void>(context, title: 'Quick tools', full: true, builder: (_) => const _ToolsSheet())),
            const CzLabel('Section chip style', hint: 'How the + Role, + Context … chips are drawn.'),
            CzChoice<String>(options: [for (final s in kChipStyles) (s.id, s.label)], value: c.chipStyle, onChanged: (v) => _upd((x) => x.copyWith(chipStyle: v))),
            const CzLabel('Typing'),
            PfSelect<String>(value: ds.editorFont, options: [for (final f in kEditorFonts) MapEntry(f.id, f.label)], onChanged: (v) => dev.update(ds.copyWith(editorFont: v))),
            const SizedBox(height: 8),
            CzSliderRow(label: 'Editor text size', valueText: '${ds.editorFontSize.round()} pt', value: ds.editorFontSize, min: 11, max: 24, divisions: 13, onChanged: (v) => dev.update(ds.copyWith(editorFontSize: v.roundToDouble()))),
            CzSwitchRow(title: 'Line numbers', value: ds.lineNumbers, onChanged: (v) => dev.update(ds.copyWith(lineNumbers: v))),
            CzSwitchRow(title: 'Word wrap', value: ds.wordWrap, onChanged: (v) => dev.update(ds.copyWith(wordWrap: v))),
            CzSwitchRow(title: 'Syntax highlighting', value: ds.highlight, onChanged: (v) => dev.update(ds.copyWith(highlight: v))),
            CzSwitchRow(title: 'Suggestions while typing', value: ds.suggestionsEnabled, onChanged: (v) => dev.update(ds.copyWith(suggestionsEnabled: v))),
            CzSwitchRow(title: 'Enter inserts the suggestion', subtitle: 'Instead of starting a new line', value: ds.enterAccepts, onChanged: ds.suggestionsEnabled ? (v) => dev.update(ds.copyWith(enterAccepts: v)) : (_) {}),
            CzSwitchRow(title: 'Live analyzer score', value: ds.analyzerLive, onChanged: (v) => dev.update(ds.copyWith(analyzerLive: v))),
            const CzLabel('Line spacing'),
            CzChoice<String>(options: const [('compact', 'Compact'), ('relaxed', 'Relaxed'), ('loose', 'Loose')], value: ds.lineHeight, onChanged: (v) => dev.update(ds.copyWith(lineHeight: v))),
            const CzLabel('Autosave after'),
            CzChoice<int>(options: const [(400, '0.4 s'), (900, '0.9 s'), (1500, '1.5 s'), (3000, '3 s')], value: ds.autosaveMs, onChanged: (v) => dev.update(ds.copyWith(autosaveMs: v))),
          ],
        ),

      // ---------------------------------------------------------------- library
      if (_show('library sort list page prompts'))
        CzGroup(
          icon: Icons.menu_book_outlined,
          title: 'Library',
          subtitle: 'How the list starts out',
          open: searching,
          changed: libraryChanged,
          onReset: () => _upd((x) => x.copyWith(libSort: 'updated', libPerPage: 0)),
          children: [
            const CzLabel('Sort by'),
            CzChoice<String>(options: const [('updated', 'Recently updated'), ('created', 'Newest'), ('title', 'Title'), ('used', 'Most used')], value: c.libSort, onChanged: (v) => _upd((x) => x.copyWith(libSort: v))),
            const CzLabel('Show', hint: 'Scrolling the whole list stays smooth: only the rows on screen are drawn.'),
            CzChoice<int>(options: const [(0, 'Scroll all'), (25, '25 per page'), (50, '50 per page'), (100, '100 per page')], value: c.libPerPage, onChanged: (v) => _upd((x) => x.copyWith(libPerPage: v))),
          ],
        ),

      // ---------------------------------------------------------------- share + reset
      if (_show('share reset copy paste export import backup look setup undo my looks'))
        CzGroup(
          icon: Icons.ios_share,
          title: 'Share & reset',
          subtitle: 'Move your look or your whole setup to another device',
          open: searching,
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              PfBtn(label: 'Copy my look', icon: Icons.copy_all_outlined, onPressed: _copyLook),
              PfBtn(label: 'Paste a look', icon: Icons.content_paste, onPressed: _pasteLook),
              PfBtn(label: 'Copy everything', icon: Icons.inventory_2_outlined, onPressed: _copyEverything),
              PfBtn(label: 'Paste everything', icon: Icons.content_paste_go, onPressed: _pasteEverything),
              PfBtn(
                label: 'Reset the look',
                icon: Icons.restart_alt,
                onPressed: !c.lookChanged && c.loader == 'orbit' && c.loaderColor == 0
                    ? null
                    : () {
                        _n.resetLook();
                        _syncFields();
                      },
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('A look is the colours, surfaces, fonts, corners, brightness, animation and loading screen. "Everything" adds your menu, dashboard, editor chips and library choices. Neither includes your prompts.', style: TextStyle(fontSize: 12, height: 1.45, color: p.textTertiary)),
            ),
          ],
        ),
    ];

    return Scaffold(
      backgroundColor: p.bg,
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        PfPageHeader(
          title: 'Customize',
          subtitle: 'Make Prompt Forge yours. Every change applies instantly and is kept on this device.',
          actions: [
            PfBtn(label: 'Undo', icon: Icons.undo, onPressed: _n.canUndo ? () {
              _n.undo();
              _syncFields();
            } : null),
            PfBtn(label: 'Redo', icon: Icons.redo, onPressed: _n.canRedo ? () {
              _n.redo();
              _syncFields();
            } : null),
            PfBtn(label: 'Reset all', icon: Icons.restart_alt, onPressed: _resetAll),
          ],
        ),
        SearchField(controller: _search, hint: 'Search settings (colour, font, menu …)', onChanged: (v) => setState(() => _query = v.trim().toLowerCase())),

        // ---------------------------------------------------------------- looks
        if (!searching) ...[
          const CzLabel('One-tap looks'),
          SizedBox(
            height: 92,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final l in kLooks)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: CzStyleCard(
                    label: l.name,
                    colors: (l.mode == 'dark' ? PfPalette.darkStyles : PfPalette.lightStyles)[l.style]!,
                    accent: Color(l.accent),
                    selected: c.accent == l.accent && c.darkColors.isEmpty && c.lightColors.isEmpty && (l.mode == 'dark' ? (isDark && c.darkStyle == l.style) : (!isDark && c.lightStyle == l.style)),
                    onTap: () {
                      // a one-tap look starts from clean surfaces, so earlier custom colours do not mix into it
                      _upd((x) => l.mode == 'dark' ? x.copyWith(accent: l.accent, darkStyle: l.style, darkColors: const {}) : x.copyWith(accent: l.accent, lightStyle: l.style, lightColors: const {}));
                      dev.update(ds.copyWith(themeMode: l.mode == 'dark' ? ThemeMode.dark : ThemeMode.light));
                    },
                  ),
                ),
            ]),
          ),
          const CzLabel('My looks', hint: 'Save the colours you made under a name. Long-press one to rename or delete it.'),
          SizedBox(
            height: 92,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GestureDetector(
                  onTap: _saveLook,
                  child: SizedBox(
                    width: 92,
                    child: Column(children: [
                      Container(
                        height: 58,
                        decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: p.amber.withValues(alpha: 0.7))),
                        child: Center(child: Icon(Icons.add, color: p.amber, size: 26)),
                      ),
                      const SizedBox(height: 6),
                      Text('Save this look', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.amber)),
                    ]),
                  ),
                ),
              ),
              for (final l in c.savedLooks)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Builder(builder: (context) {
                    final lk = Customization.fromJson(l.look);
                    final pal = paletteFor(lk, brightness);
                    return CzStyleCard(
                      label: l.name,
                      colors: _swatchOf(pal),
                      accent: Color(lk.accent),
                      selected: jsonEncode(l.look) == jsonEncode(c.lookJson()),
                      onTap: () {
                        _n.applySavedLook(l.id);
                        _syncFields();
                      },
                      onLongPress: () => _lookActions(l),
                    );
                  }),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              PfBtn(label: 'Surprise me', icon: Icons.auto_awesome, onPressed: () => _n.set(surpriseLook(_c, math.Random()))),
              if (c.colorEdits > 0) Padding(padding: const EdgeInsets.only(top: 10), child: Text('${c.colorEdits} colour ${c.colorEdits == 1 ? 'change' : 'changes'} so far', style: TextStyle(fontSize: 12, color: p.textTertiary))),
            ]),
          ),
          const SizedBox(height: 16),
        ] else
          const SizedBox(height: 10),
        ...groups,
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('Nothing matches “$_query”. Try colour, font, menu or chips.', textAlign: TextAlign.center, style: TextStyle(color: p.textTertiary))),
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
          decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(PfShape.r(10)), border: Border.all(color: p.borderSubtle)),
          child: Row(children: [
            ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.fromLTRB(10, 12, 8, 12), child: Icon(Icons.drag_indicator, size: 19, color: p.textTertiary))),
            Expanded(child: Text(c.navLabel(d.route, d.label), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: visible ? p.text : p.textTertiary))),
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

class _ToolsSheet extends ConsumerWidget {
  const _ToolsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final n = ref.read(customizeProvider.notifier);
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('The row under the editor toolbar. Switch off the tools you never use.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary))),
      for (final t in kQuickTools) CzSwitchRow(title: t.label, value: c.tool(t.id), onChanged: (v) => n.set(c.copyWith(toolsHidden: _flag(c.toolsHidden, t.id, v)))),
      Padding(padding: const EdgeInsets.only(top: 8), child: TextButton.icon(onPressed: () => n.set(c.copyWith(toolsHidden: const {})), icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Show all tools'))),
    ]);
  }
}

/// Give any menu entry a name of your own. Leave a field empty to keep the original name.
class _RenameSheet extends ConsumerStatefulWidget {
  const _RenameSheet();

  @override
  ConsumerState<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends ConsumerState<_RenameSheet> {
  late final Map<String, TextEditingController> _ctl = {
    for (final d in kStyleableScreens) d.route: TextEditingController(text: ref.read(customizeProvider).navLabels[d.route] ?? ''),
  };

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _put(String route, String value) {
    final cur = ref.read(customizeProvider);
    final m = Map<String, String>.from(cur.navLabels);
    final v = value.trim();
    if (v.isEmpty) {
      m.remove(route);
    } else {
      m[route] = v.length > 24 ? v.substring(0, 24) : v;
    }
    ref.read(customizeProvider.notifier).set(cur.copyWith(navLabels: m));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Only the menu changes. Leave a field empty to keep the original name.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary))),
      for (final d in kStyleableScreens)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: _ctl[d.route],
            maxLength: 24,
            decoration: InputDecoration(labelText: d.label, hintText: d.label, counterText: ''),
            onChanged: (v) => _put(d.route, v),
          ),
        ),
      TextButton.icon(
        onPressed: () {
          for (final c in _ctl.values) {
            c.clear();
          }
          final cur = ref.read(customizeProvider);
          ref.read(customizeProvider.notifier).set(cur.copyWith(navLabels: const {}));
        },
        icon: const Icon(Icons.restart_alt, size: 18),
        label: const Text('Use the original names'),
      ),
    ]);
  }
}
