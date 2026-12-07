import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_settings.dart';

// ---------------------------------------------------------------------------------------------------------------------
// Catalogs: what the Customize screen offers
// ---------------------------------------------------------------------------------------------------------------------

/// The accent colour used for buttons, selection and highlights (ARGB).
const int kDefaultAccent = 0xFFE8A33D;

const List<int> kAccentSwatches = [
  0xFFE8A33D, // amber (default)
  0xFFF2C94C, // gold
  0xFFF07A3A, // orange
  0xFFE5527A, // rose
  0xFFD97BD0, // orchid
  0xFF9B7FE0, // violet
  0xFF6C74F0, // indigo
  0xFF5B8DEF, // blue
  0xFF3FB8D9, // cyan
  0xFF2FB5B0, // teal
  0xFF4FAE7A, // green
  0xFFA3C95B, // lime
];

class StyleDef {
  final String id;
  final String label;
  const StyleDef(this.id, this.label);
}

const List<StyleDef> kDarkStyles = [
  StyleDef('midnight', 'Midnight'),
  StyleDef('amoled', 'AMOLED black'),
  StyleDef('graphite', 'Graphite'),
  StyleDef('navy', 'Navy'),
  StyleDef('forest', 'Forest'),
  StyleDef('plum', 'Plum'),
];

const List<StyleDef> kLightStyles = [
  StyleDef('paper', 'Paper'),
  StyleDef('warm', 'Warm'),
  StyleDef('cool', 'Cool'),
  StyleDef('mint', 'Mint'),
];

class LoaderDef {
  final String id;
  final String label;
  final String blurb;
  const LoaderDef(this.id, this.label, this.blurb);
}

const List<LoaderDef> kLoaders = [
  LoaderDef('orbit', 'Orbit', 'A light ring circles the logo'),
  LoaderDef('pulse', 'Pulse', 'Soft rings ripple outward'),
  LoaderDef('forge', 'Forge', 'Sparks rise from the logo'),
  LoaderDef('dots', 'Dots', 'Three bouncing dots'),
  LoaderDef('minimal', 'Minimal', 'Just the logo and a thin bar'),
];

class NavDef {
  final String route;
  final String label;
  final bool extra;
  const NavDef(this.route, this.label, {this.extra = false});
}

/// Every screen reachable from the menu, in the default order.
const List<NavDef> kNavDefs = [
  NavDef('/dashboard', 'Dashboard'),
  NavDef('/editor', 'Editor'),
  NavDef('/builder', 'Builder'),
  NavDef('/library', 'Library'),
  NavDef('/compare', 'Compare'),
  NavDef('/templates', 'Templates'),
  NavDef('/shortcuts', 'Shortcuts'),
  NavDef('/patterns', 'Patterns'),
  NavDef('/chains', 'Chains'),
  NavDef('/history', 'History'),
  NavDef('/analytics', 'Analytics'),
  NavDef('/learn', 'Learn'),
  NavDef('/graph', 'Links graph', extra: true),
  NavDef('/date-search', 'Search by date', extra: true),
  NavDef('/data', 'Import / Export', extra: true),
  NavDef('/trash', 'Trash', extra: true),
];

class SectionDef {
  final String id;
  final String label;
  final String hint;
  const SectionDef(this.id, this.label, [this.hint = '']);
}

const List<SectionDef> kDashboardSections = [
  SectionDef('hero', 'Continue where you left off', 'The big card with your latest prompt'),
  SectionDef('stats', 'Numbers', 'Prompts, templates, shortcuts, words'),
  SectionDef('momentum', 'Momentum', 'Streak and edits this week'),
  SectionDef('health', 'Library health', 'Average score and status split'),
  SectionDef('jump', 'Jump to', 'Shortcut grid to the other screens'),
  SectionDef('revisit', 'Needs revisit', 'Prompts you flagged'),
  SectionDef('pinned', 'Pinned', 'Your pinned prompts'),
  SectionDef('recent', 'Recently edited', 'The latest prompts'),
  SectionDef('consistency', 'Consistency', 'Activity heat map'),
  SectionDef('categories', 'Categories', 'How your prompts are spread'),
  SectionDef('vault', 'Vault', 'Where your files live'),
];

const List<SectionDef> kEditorParts = [
  SectionDef('quickTools', 'Quick tools row', 'Clean, Improve, Security check, Copy as…'),
  SectionDef('blockChips', 'Section chips', '+ Role, + Context, … and your own elements'),
  SectionDef('myChips', 'My quick chips', 'Text snippets you add yourself'),
  SectionDef('dock', 'Suggestion dock', 'Suggest, / shortcut, // prompt, … under the editor'),
  SectionDef('scorePill', 'Live score badge', 'The small score at the end of the footer'),
];

/// The quick tools in the editor's tool row (ids are what is stored when one is hidden).
const List<SectionDef> kQuickTools = [
  SectionDef('clean', 'Clean'),
  SectionDef('improve', 'Improve'),
  SectionDef('security', 'Security check'),
  SectionDef('copyas', 'Copy as…'),
  SectionDef('xml', 'Wrap XML'),
  SectionDef('adapt', 'Adapt for…'),
  SectionDef('vars', 'Extract variables'),
  SectionDef('shorten', 'Shorten'),
  SectionDef('bullets', 'Bulletify'),
  SectionDef('reasoning', 'Reasoning'),
  SectionDef('more', 'More tools'),
  SectionDef('shortcuts', 'Shortcuts'),
];

/// A text snippet chip the user made for the editor: tap it and the text is inserted at the cursor.
class QuickChip {
  final String id;
  final String label;
  final String text;
  const QuickChip({required this.id, required this.label, required this.text});

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'text': text};

  factory QuickChip.fromJson(Map<String, dynamic> m) => QuickChip(
        id: '${m['id'] ?? DateTime.now().microsecondsSinceEpoch}',
        label: '${m['label'] ?? 'Chip'}',
        text: '${m['text'] ?? ''}',
      );
}

/// A one-tap look: mode + surface style + accent.
class LookDef {
  final String name;
  final String mode; // dark | light
  final String style;
  final int accent;
  const LookDef(this.name, this.mode, this.style, this.accent);
}

const List<LookDef> kLooks = [
  LookDef('Forge', 'dark', 'midnight', 0xFFE8A33D),
  LookDef('Gold on black', 'dark', 'amoled', 0xFFF2C94C),
  LookDef('Deep ocean', 'dark', 'navy', 0xFF3FB8D9),
  LookDef('Evergreen', 'dark', 'forest', 0xFFA3C95B),
  LookDef('Plum night', 'dark', 'plum', 0xFFD97BD0),
  LookDef('Slate', 'dark', 'graphite', 0xFF5B8DEF),
  LookDef('Paper', 'light', 'paper', 0xFFE8A33D),
  LookDef('Sunrise', 'light', 'warm', 0xFFF07A3A),
  LookDef('Sky', 'light', 'cool', 0xFF5B8DEF),
  LookDef('Mint', 'light', 'mint', 0xFF2FB5B0),
];

// ---------------------------------------------------------------------------------------------------------------------
// The settings
// ---------------------------------------------------------------------------------------------------------------------

/// Everything the user can change in the Customize section (apart from the device settings that already exist, such
/// as theme mode and editor font size). Immutable; [Customization.fromJson] fills in defaults for anything missing,
/// so older saves and hand-edited JSON never break the app.
class Customization {
  // appearance
  final int accent;
  final String darkStyle;
  final String lightStyle;

  /// Screen dimming: 1.0 = off, down to [kMinDim].
  final double dim;

  /// Warm "night light" tint, 0 = off .. 1 = strongest.
  final double warmth;

  /// compact | comfortable | spacious
  final String density;

  /// full | reduced | off
  final String motion;

  // loading screen
  final String loader;

  /// How long the loading screen is held on launch (0 = as soon as the vault is ready).
  final int splashMs;
  final String tagline;

  // navigation
  final String startRoute;
  final List<String> navOrder;
  final Set<String> navHidden;

  // dashboard
  final Set<String> dashHidden;
  final int dashRecent;

  // editor
  final Set<String> editorHidden;
  final Set<String> toolsHidden;
  final List<QuickChip> chips;

  // library
  final String libSort;
  final int libPerPage;

  static const double kMinDim = 0.3;
  static const String kDefaultTagline = 'Local-first prompt workspace';

  const Customization({
    this.accent = kDefaultAccent,
    this.darkStyle = 'midnight',
    this.lightStyle = 'paper',
    this.dim = 1.0,
    this.warmth = 0.0,
    this.density = 'comfortable',
    this.motion = 'full',
    this.loader = 'orbit',
    this.splashMs = 2600,
    this.tagline = kDefaultTagline,
    this.startRoute = '/dashboard',
    this.navOrder = const [],
    this.navHidden = const {},
    this.dashHidden = const {},
    this.dashRecent = 5,
    this.editorHidden = const {},
    this.toolsHidden = const {},
    this.chips = const [],
    this.libSort = 'updated',
    this.libPerPage = 0,
  });

  /// Menu entries in the order the user wants them (new screens that an old save does not know about go last).
  List<NavDef> orderedNav({required bool extra}) {
    final known = {for (final d in kNavDefs) d.route: d};
    final out = <NavDef>[];
    for (final r in navOrder) {
      final d = known.remove(r);
      if (d != null && d.extra == extra) out.add(d);
    }
    // anything not placed yet keeps its default position, appended
    for (final d in kNavDefs) {
      if (d.extra == extra && !out.any((x) => x.route == d.route)) out.add(d);
    }
    return out;
  }

  bool navVisible(String route) => !navHidden.contains(route);
  bool dash(String id) => !dashHidden.contains(id);
  bool editor(String id) => !editorHidden.contains(id);
  bool tool(String id) => !toolsHidden.contains(id);

  /// True when anything about the look (not behaviour) differs from the defaults.
  bool get lookChanged => accent != kDefaultAccent || darkStyle != 'midnight' || lightStyle != 'paper' || dim != 1.0 || warmth != 0 || density != 'comfortable' || motion != 'full';

  Customization copyWith({
    int? accent,
    String? darkStyle,
    String? lightStyle,
    double? dim,
    double? warmth,
    String? density,
    String? motion,
    String? loader,
    int? splashMs,
    String? tagline,
    String? startRoute,
    List<String>? navOrder,
    Set<String>? navHidden,
    Set<String>? dashHidden,
    int? dashRecent,
    Set<String>? editorHidden,
    Set<String>? toolsHidden,
    List<QuickChip>? chips,
    String? libSort,
    int? libPerPage,
  }) =>
      Customization(
        accent: accent ?? this.accent,
        darkStyle: darkStyle ?? this.darkStyle,
        lightStyle: lightStyle ?? this.lightStyle,
        dim: dim ?? this.dim,
        warmth: warmth ?? this.warmth,
        density: density ?? this.density,
        motion: motion ?? this.motion,
        loader: loader ?? this.loader,
        splashMs: splashMs ?? this.splashMs,
        tagline: tagline ?? this.tagline,
        startRoute: startRoute ?? this.startRoute,
        navOrder: navOrder ?? this.navOrder,
        navHidden: navHidden ?? this.navHidden,
        dashHidden: dashHidden ?? this.dashHidden,
        dashRecent: dashRecent ?? this.dashRecent,
        editorHidden: editorHidden ?? this.editorHidden,
        toolsHidden: toolsHidden ?? this.toolsHidden,
        chips: chips ?? this.chips,
        libSort: libSort ?? this.libSort,
        libPerPage: libPerPage ?? this.libPerPage,
      );

  /// The look only (colours, surfaces, brightness, density, motion): what "Copy my look" shares.
  Map<String, dynamic> lookJson() => {
        'accent': accent,
        'darkStyle': darkStyle,
        'lightStyle': lightStyle,
        'dim': dim,
        'warmth': warmth,
        'density': density,
        'motion': motion,
        'loader': loader,
        'tagline': tagline,
      };

  Map<String, dynamic> toJson() => {
        ...lookJson(),
        'splashMs': splashMs,
        'startRoute': startRoute,
        'navOrder': navOrder,
        'navHidden': navHidden.toList(),
        'dashHidden': dashHidden.toList(),
        'dashRecent': dashRecent,
        'editorHidden': editorHidden.toList(),
        'toolsHidden': toolsHidden.toList(),
        'chips': [for (final c in chips) c.toJson()],
        'libSort': libSort,
        'libPerPage': libPerPage,
      };

  static String _pick(Object? v, Iterable<String> allowed, String fallback) => v is String && allowed.contains(v) ? v : fallback;
  static Set<String> _set(Object? v) => v is List ? {for (final e in v) '$e'} : <String>{};
  static double _dbl(Object? v, double lo, double hi, double fallback) => v is num ? v.toDouble().clamp(lo, hi).toDouble() : fallback;

  factory Customization.fromJson(Map<String, dynamic> m) {
    final routes = kNavDefs.map((d) => d.route).toSet();
    return Customization(
      accent: m['accent'] is num ? (m['accent'] as num).toInt() | 0xFF000000 : kDefaultAccent,
      darkStyle: _pick(m['darkStyle'], kDarkStyles.map((e) => e.id), 'midnight'),
      lightStyle: _pick(m['lightStyle'], kLightStyles.map((e) => e.id), 'paper'),
      dim: _dbl(m['dim'], kMinDim, 1.0, 1.0),
      warmth: _dbl(m['warmth'], 0, 1, 0),
      density: _pick(m['density'], const ['compact', 'comfortable', 'spacious'], 'comfortable'),
      motion: _pick(m['motion'], const ['full', 'reduced', 'off'], 'full'),
      loader: _pick(m['loader'], kLoaders.map((e) => e.id), 'orbit'),
      splashMs: m['splashMs'] is num ? (m['splashMs'] as num).toInt().clamp(0, 8000).toInt() : 2600,
      tagline: m['tagline'] is String && (m['tagline'] as String).trim().isNotEmpty ? (m['tagline'] as String).trim() : kDefaultTagline,
      startRoute: _pick(m['startRoute'], routes, '/dashboard'),
      navOrder: m['navOrder'] is List ? [for (final e in m['navOrder'] as List) if (routes.contains('$e')) '$e'] : const [],
      navHidden: _set(m['navHidden']).where(routes.contains).toSet(),
      dashHidden: _set(m['dashHidden']),
      dashRecent: m['dashRecent'] is num ? (m['dashRecent'] as num).toInt().clamp(2, 20).toInt() : 5,
      editorHidden: _set(m['editorHidden']),
      toolsHidden: _set(m['toolsHidden']),
      chips: m['chips'] is List ? [for (final e in (m['chips'] as List).whereType<Map>()) QuickChip.fromJson(Map<String, dynamic>.from(e))] : const [],
      libSort: _pick(m['libSort'], const ['updated', 'created', 'title', 'used'], 'updated'),
      libPerPage: _pick('${m['libPerPage']}', const ['0', '25', '50', '100'], '0') == '0' ? 0 : int.parse('${m['libPerPage']}'),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------------------------------------------------

const String _kPrefKey = 'customize_v1';

class CustomizeNotifier extends Notifier<Customization> {
  SharedPreferences? _prefs;

  @override
  Customization build() {
    try {
      _prefs = ref.read(sharedPrefsProvider);
      final raw = _prefs!.getString(_kPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) return Customization.fromJson(Map<String, dynamic>.from(m));
      }
    } catch (_) {
      // no preferences available (tests) or a damaged save: start from the defaults
    }
    return const Customization();
  }

  void set(Customization c) {
    state = c;
    try {
      _prefs?.setString(_kPrefKey, jsonEncode(c.toJson()));
    } catch (_) {
      // best effort
    }
  }

  /// Everything back to the defaults.
  void reset() => set(const Customization());

  /// Only the look back to the defaults; menu, dashboard and editor choices stay.
  void resetLook() => set(state.copyWith(accent: kDefaultAccent, darkStyle: 'midnight', lightStyle: 'paper', dim: 1.0, warmth: 0.0, density: 'comfortable', motion: 'full', loader: 'orbit', tagline: Customization.kDefaultTagline));

  /// Applies a look shared as JSON (see [Customization.lookJson]). Throws a [FormatException] for anything else.
  void applyLook(String json) {
    final m = jsonDecode(json);
    if (m is! Map) throw const FormatException('That is not a Prompt Forge look.');
    final l = Customization.fromJson(Map<String, dynamic>.from(m));
    set(state.copyWith(accent: l.accent, darkStyle: l.darkStyle, lightStyle: l.lightStyle, dim: l.dim, warmth: l.warmth, density: l.density, motion: l.motion, loader: l.loader, tagline: l.tagline));
  }
}

final customizeProvider = NotifierProvider<CustomizeNotifier, Customization>(CustomizeNotifier.new);
