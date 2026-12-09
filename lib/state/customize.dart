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
  NavDef('/storage', 'Storage', extra: true),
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
  SectionDef('storage', 'Storage', 'Space used and your limits'),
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
/// [color] is 0 for the normal tool-chip colour, or any colour the user picked.
class QuickChip {
  final String id;
  final String label;
  final String text;
  final int color;
  const QuickChip({required this.id, required this.label, required this.text, this.color = 0});

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'text': text, if (color != 0) 'color': color};

  factory QuickChip.fromJson(Map<String, dynamic> m) => QuickChip(
        id: '${m['id'] ?? DateTime.now().microsecondsSinceEpoch}',
        label: '${m['label'] ?? 'Chip'}',
        text: '${m['text'] ?? ''}',
        color: m['color'] is num && m['color'] != 0 ? ((m['color'] as num).toInt() | 0xFF000000) : 0,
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

/// A colour in the app's palette that the user can replace with any colour of their own.
class ColorToken {
  final String id;
  final String label;
  final String hint;
  const ColorToken(this.id, this.label, this.hint);
}

const List<ColorToken> kColorTokens = [
  ColorToken('bg', 'Page background', 'Behind everything. Cards and borders follow it unless you set them too.'),
  ColorToken('surface', 'Cards & bars', 'Cards, the top bar and the menu'),
  ColorToken('surface3', 'Buttons & tags', 'Secondary buttons, chips and tags'),
  ColorToken('border', 'Borders', 'Lines around cards and controls'),
  ColorToken('text', 'Text', 'Titles and body text'),
  ColorToken('textSecondary', 'Soft text', 'Hints, captions and labels'),
  ColorToken('editorBg', 'Editor background', 'The writing area'),
  ColorToken('green', 'Success', 'Good scores, saved, private'),
  ColorToken('red', 'Danger', 'Errors, delete, low scores'),
  ColorToken('blue', 'Info', 'Links and info highlights'),
  ColorToken('violet', 'Highlight', 'Badges and special accents'),
];

/// The screens whose colours can be set one by one (every menu entry plus Settings and Customize).
const List<NavDef> kStyleableScreens = [
  ...kNavDefs,
  NavDef('/settings', 'Settings'),
  NavDef('/customize', 'Customize'),
];

/// UI fonts the app ships with (ids are what is stored).
const List<StyleDef> kUiFonts = [
  StyleDef('inter', 'Inter'),
  StyleDef('system', 'System'),
  StyleDef('jetbrains', 'JetBrains Mono'),
  StyleDef('plex', 'IBM Plex Mono'),
  StyleDef('fira', 'Fira Code'),
];

const List<StyleDef> kCornerStyles = [
  StyleDef('sharp', 'Sharp'),
  StyleDef('rounded', 'Rounded'),
  StyleDef('soft', 'Extra round'),
];

const List<StyleDef> kChipStyles = [
  StyleDef('soft', 'Soft'),
  StyleDef('solid', 'Solid'),
  StyleDef('outline', 'Outline'),
];

/// Colours and look of one screen. A value of 0 means "use the app colour".
class SectionStyle {
  final int accent;
  final int bg;
  final int card;
  const SectionStyle({this.accent = 0, this.bg = 0, this.card = 0});

  bool get isEmpty => accent == 0 && bg == 0 && card == 0;

  SectionStyle copyWith({int? accent, int? bg, int? card}) => SectionStyle(accent: accent ?? this.accent, bg: bg ?? this.bg, card: card ?? this.card);

  Map<String, dynamic> toJson() => {
        if (accent != 0) 'accent': accent,
        if (bg != 0) 'bg': bg,
        if (card != 0) 'card': card,
      };

  static int _c(Object? v) => v is num && v != 0 ? (v.toInt() | 0xFF000000) : 0;

  factory SectionStyle.fromJson(Map<String, dynamic> m) => SectionStyle(accent: _c(m['accent']), bg: _c(m['bg']), card: _c(m['card']));

  @override
  bool operator ==(Object other) => other is SectionStyle && other.accent == accent && other.bg == bg && other.card == card;

  @override
  int get hashCode => Object.hash(accent, bg, card);
}

/// A look the user saved under a name ("My looks").
class SavedLook {
  final String id;
  final String name;
  final Map<String, dynamic> look;
  const SavedLook({required this.id, required this.name, required this.look});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'look': look};

  factory SavedLook.fromJson(Map<String, dynamic> m) => SavedLook(
        id: '${m['id'] ?? DateTime.now().microsecondsSinceEpoch}',
        name: '${m['name'] ?? 'My look'}'.trim().isEmpty ? 'My look' : '${m['name']}'.trim(),
        look: m['look'] is Map ? Map<String, dynamic>.from(m['look'] as Map) : <String, dynamic>{},
      );
}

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

  /// Colours the user replaced, per brightness, keyed by [kColorTokens] id (ARGB).
  final Map<String, int> darkColors;
  final Map<String, int> lightColors;

  /// Colours of single screens, keyed by route.
  final Map<String, SectionStyle> sections;

  /// Screen dimming: 1.0 = off, down to [kMinDim].
  final double dim;

  /// Warm "night light" tint, 0 = off .. 1 = strongest.
  final double warmth;

  /// compact | comfortable | spacious
  final String density;

  /// full | reduced | off
  final String motion;

  /// inter | system | jetbrains | plex | fira
  final String uiFont;

  /// sharp | rounded | soft
  final String corners;

  /// Stronger borders and text for easier reading.
  final bool highContrast;

  // loading screen
  final String loader;

  /// Colour of the loading animation (0 = the accent colour).
  final int loaderColor;

  /// How long the loading screen is held on launch (0 = as soon as the vault is ready).
  final int splashMs;
  final String tagline;

  // navigation
  final String startRoute;
  final List<String> navOrder;
  final Set<String> navHidden;

  /// Menu entries the user renamed, keyed by route.
  final Map<String, String> navLabels;
  final String drawerTitle;

  // dashboard
  final Set<String> dashHidden;
  final int dashRecent;
  final String dashTitle;

  // editor
  final Set<String> editorHidden;
  final Set<String> toolsHidden;
  final List<QuickChip> chips;

  /// soft | solid | outline: how the + Role / + Context chips are drawn.
  final String chipStyle;

  // library
  final String libSort;
  final int libPerPage;

  // saved looks
  final List<SavedLook> savedLooks;

  static const double kMinDim = 0.3;
  static const String kDefaultTagline = 'Local-first prompt workspace';
  static const String kDefaultDrawerTitle = 'Prompt Forge';
  static const String kDefaultDashTitle = 'Your prompt workshop';

  const Customization({
    this.accent = kDefaultAccent,
    this.darkStyle = 'midnight',
    this.lightStyle = 'paper',
    this.darkColors = const {},
    this.lightColors = const {},
    this.sections = const {},
    this.dim = 1.0,
    this.warmth = 0.0,
    this.density = 'comfortable',
    this.motion = 'full',
    this.uiFont = 'inter',
    this.corners = 'rounded',
    this.highContrast = false,
    this.loader = 'orbit',
    this.loaderColor = 0,
    this.splashMs = 2600,
    this.tagline = kDefaultTagline,
    this.startRoute = '/dashboard',
    this.navOrder = const [],
    this.navHidden = const {},
    this.navLabels = const {},
    this.drawerTitle = kDefaultDrawerTitle,
    this.dashHidden = const {},
    this.dashRecent = 5,
    this.dashTitle = kDefaultDashTitle,
    this.editorHidden = const {},
    this.toolsHidden = const {},
    this.chips = const [],
    this.chipStyle = 'soft',
    this.libSort = 'updated',
    this.libPerPage = 0,
    this.savedLooks = const [],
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

  /// The name a menu entry shows: the user's own, or the built-in one.
  String navLabel(String route, String fallback) {
    final v = navLabels[route];
    return v == null || v.trim().isEmpty ? fallback : v;
  }

  /// The colours the user picked for a screen (empty when none).
  SectionStyle sectionOf(String route) => sections[route] ?? const SectionStyle();

  /// How many colours the user has replaced in total (palette tokens of both modes + screens + accent).
  int get colorEdits => darkColors.length + lightColors.length + sections.length + (accent != kDefaultAccent ? 1 : 0) + (loaderColor != 0 ? 1 : 0);

  /// True when anything about the look (not behaviour) differs from the defaults.
  bool get lookChanged =>
      accent != kDefaultAccent ||
      darkStyle != 'midnight' ||
      lightStyle != 'paper' ||
      dim != 1.0 ||
      warmth != 0 ||
      density != 'comfortable' ||
      motion != 'full' ||
      darkColors.isNotEmpty ||
      lightColors.isNotEmpty ||
      sections.isNotEmpty ||
      uiFont != 'inter' ||
      corners != 'rounded' ||
      highContrast ||
      chipStyle != 'soft';

  Customization copyWith({
    int? accent,
    String? darkStyle,
    String? lightStyle,
    Map<String, int>? darkColors,
    Map<String, int>? lightColors,
    Map<String, SectionStyle>? sections,
    double? dim,
    double? warmth,
    String? density,
    String? motion,
    String? uiFont,
    String? corners,
    bool? highContrast,
    String? loader,
    int? loaderColor,
    int? splashMs,
    String? tagline,
    String? startRoute,
    List<String>? navOrder,
    Set<String>? navHidden,
    Map<String, String>? navLabels,
    String? drawerTitle,
    Set<String>? dashHidden,
    int? dashRecent,
    String? dashTitle,
    Set<String>? editorHidden,
    Set<String>? toolsHidden,
    List<QuickChip>? chips,
    String? chipStyle,
    String? libSort,
    int? libPerPage,
    List<SavedLook>? savedLooks,
  }) =>
      Customization(
        accent: accent ?? this.accent,
        darkStyle: darkStyle ?? this.darkStyle,
        lightStyle: lightStyle ?? this.lightStyle,
        darkColors: darkColors ?? this.darkColors,
        lightColors: lightColors ?? this.lightColors,
        sections: sections ?? this.sections,
        dim: dim ?? this.dim,
        warmth: warmth ?? this.warmth,
        density: density ?? this.density,
        motion: motion ?? this.motion,
        uiFont: uiFont ?? this.uiFont,
        corners: corners ?? this.corners,
        highContrast: highContrast ?? this.highContrast,
        loader: loader ?? this.loader,
        loaderColor: loaderColor ?? this.loaderColor,
        splashMs: splashMs ?? this.splashMs,
        tagline: tagline ?? this.tagline,
        startRoute: startRoute ?? this.startRoute,
        navOrder: navOrder ?? this.navOrder,
        navHidden: navHidden ?? this.navHidden,
        navLabels: navLabels ?? this.navLabels,
        drawerTitle: drawerTitle ?? this.drawerTitle,
        dashHidden: dashHidden ?? this.dashHidden,
        dashRecent: dashRecent ?? this.dashRecent,
        dashTitle: dashTitle ?? this.dashTitle,
        editorHidden: editorHidden ?? this.editorHidden,
        toolsHidden: toolsHidden ?? this.toolsHidden,
        chips: chips ?? this.chips,
        chipStyle: chipStyle ?? this.chipStyle,
        libSort: libSort ?? this.libSort,
        libPerPage: libPerPage ?? this.libPerPage,
        savedLooks: savedLooks ?? this.savedLooks,
      );

  /// This customisation with the look of [l] (colours, surfaces, fonts, shapes, loader) and nothing else.
  Customization withLook(Customization l) => copyWith(
        accent: l.accent,
        darkStyle: l.darkStyle,
        lightStyle: l.lightStyle,
        darkColors: l.darkColors,
        lightColors: l.lightColors,
        sections: l.sections,
        dim: l.dim,
        warmth: l.warmth,
        density: l.density,
        motion: l.motion,
        uiFont: l.uiFont,
        corners: l.corners,
        highContrast: l.highContrast,
        loader: l.loader,
        loaderColor: l.loaderColor,
        tagline: l.tagline,
        chipStyle: l.chipStyle,
      );

  /// The look only (colours, surfaces, fonts, shapes, brightness, density, motion): what "Copy my look" shares.
  Map<String, dynamic> lookJson() => {
        'accent': accent,
        'darkStyle': darkStyle,
        'lightStyle': lightStyle,
        if (darkColors.isNotEmpty) 'darkColors': darkColors,
        if (lightColors.isNotEmpty) 'lightColors': lightColors,
        if (sections.isNotEmpty) 'sections': {for (final e in sections.entries) e.key: e.value.toJson()},
        'dim': dim,
        'warmth': warmth,
        'density': density,
        'motion': motion,
        'uiFont': uiFont,
        'corners': corners,
        'highContrast': highContrast,
        'loader': loader,
        'loaderColor': loaderColor,
        'tagline': tagline,
        'chipStyle': chipStyle,
      };

  Map<String, dynamic> toJson() => {
        ...lookJson(),
        'splashMs': splashMs,
        'startRoute': startRoute,
        'navOrder': navOrder,
        'navHidden': navHidden.toList(),
        'navLabels': navLabels,
        'drawerTitle': drawerTitle,
        'dashHidden': dashHidden.toList(),
        'dashRecent': dashRecent,
        'dashTitle': dashTitle,
        'editorHidden': editorHidden.toList(),
        'toolsHidden': toolsHidden.toList(),
        'chips': [for (final c in chips) c.toJson()],
        'libSort': libSort,
        'libPerPage': libPerPage,
        'savedLooks': [for (final l in savedLooks) l.toJson()],
      };

  static String _pick(Object? v, Iterable<String> allowed, String fallback) => v is String && allowed.contains(v) ? v : fallback;
  static Set<String> _set(Object? v) => v is List ? {for (final e in v) '$e'} : <String>{};
  static double _dbl(Object? v, double lo, double hi, double fallback) => v is num ? v.toDouble().clamp(lo, hi).toDouble() : fallback;
  static String _text(Object? v, String fallback, int max) => v is String && v.trim().isNotEmpty ? (v.trim().length > max ? v.trim().substring(0, max) : v.trim()) : fallback;

  static Map<String, int> _colors(Object? v) {
    if (v is! Map) return const {};
    final ids = kColorTokens.map((t) => t.id).toSet();
    final out = <String, int>{};
    v.forEach((k, x) {
      if (ids.contains('$k') && x is num && x != 0) out['$k'] = x.toInt() | 0xFF000000;
    });
    return out;
  }

  static Map<String, SectionStyle> _sections(Object? v) {
    if (v is! Map) return const {};
    final routes = kStyleableScreens.map((d) => d.route).toSet();
    final out = <String, SectionStyle>{};
    v.forEach((k, x) {
      if (routes.contains('$k') && x is Map) {
        final s = SectionStyle.fromJson(Map<String, dynamic>.from(x));
        if (!s.isEmpty) out['$k'] = s;
      }
    });
    return out;
  }

  factory Customization.fromJson(Map<String, dynamic> m) {
    final routes = kNavDefs.map((d) => d.route).toSet();
    return Customization(
      accent: m['accent'] is num ? (m['accent'] as num).toInt() | 0xFF000000 : kDefaultAccent,
      darkStyle: _pick(m['darkStyle'], kDarkStyles.map((e) => e.id), 'midnight'),
      lightStyle: _pick(m['lightStyle'], kLightStyles.map((e) => e.id), 'paper'),
      darkColors: _colors(m['darkColors']),
      lightColors: _colors(m['lightColors']),
      sections: _sections(m['sections']),
      dim: _dbl(m['dim'], kMinDim, 1.0, 1.0),
      warmth: _dbl(m['warmth'], 0, 1, 0),
      density: _pick(m['density'], const ['compact', 'comfortable', 'spacious'], 'comfortable'),
      motion: _pick(m['motion'], const ['full', 'reduced', 'off'], 'full'),
      uiFont: _pick(m['uiFont'], kUiFonts.map((e) => e.id), 'inter'),
      corners: _pick(m['corners'], kCornerStyles.map((e) => e.id), 'rounded'),
      highContrast: m['highContrast'] == true,
      loader: _pick(m['loader'], kLoaders.map((e) => e.id), 'orbit'),
      loaderColor: m['loaderColor'] is num && m['loaderColor'] != 0 ? ((m['loaderColor'] as num).toInt() | 0xFF000000) : 0,
      splashMs: m['splashMs'] is num ? (m['splashMs'] as num).toInt().clamp(0, 8000).toInt() : 2600,
      tagline: _text(m['tagline'], kDefaultTagline, 60),
      startRoute: _pick(m['startRoute'], routes, '/dashboard'),
      navOrder: m['navOrder'] is List ? [for (final e in m['navOrder'] as List) if (routes.contains('$e')) '$e'] : const [],
      navHidden: _set(m['navHidden']).where(routes.contains).toSet(),
      navLabels: m['navLabels'] is Map
          ? {
              for (final e in (m['navLabels'] as Map).entries)
                if (kStyleableScreens.any((d) => d.route == '${e.key}') && '${e.value}'.trim().isNotEmpty) '${e.key}': _text(e.value, '', 24),
            }
          : const {},
      drawerTitle: _text(m['drawerTitle'], kDefaultDrawerTitle, 28),
      dashHidden: _set(m['dashHidden']),
      dashRecent: m['dashRecent'] is num ? (m['dashRecent'] as num).toInt().clamp(2, 20).toInt() : 5,
      dashTitle: _text(m['dashTitle'], kDefaultDashTitle, 40),
      editorHidden: _set(m['editorHidden']),
      toolsHidden: _set(m['toolsHidden']),
      chips: m['chips'] is List ? [for (final e in (m['chips'] as List).whereType<Map>()) QuickChip.fromJson(Map<String, dynamic>.from(e))] : const [],
      chipStyle: _pick(m['chipStyle'], kChipStyles.map((e) => e.id), 'soft'),
      libSort: _pick(m['libSort'], const ['updated', 'created', 'title', 'used'], 'updated'),
      libPerPage: _pick('${m['libPerPage']}', const ['0', '25', '50', '100'], '0') == '0' ? 0 : int.parse('${m['libPerPage']}'),
      savedLooks: m['savedLooks'] is List ? [for (final e in (m['savedLooks'] as List).whereType<Map>()) SavedLook.fromJson(Map<String, dynamic>.from(e))] : const [],
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Provider
// ---------------------------------------------------------------------------------------------------------------------

const String _kPrefKey = 'customize_v1';

class CustomizeNotifier extends Notifier<Customization> {
  SharedPreferences? _prefs;

  // Undo / redo for the Customize screen. Quick successive changes (a slider being dragged) count as one step.
  final List<Customization> _past = [];
  final List<Customization> _future = [];
  int _lastPush = 0;
  static const int _maxHistory = 40;

  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;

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

  void _commit(Customization c) {
    state = c;
    try {
      _prefs?.setString(_kPrefKey, jsonEncode(c.toJson()));
    } catch (_) {
      // best effort
    }
  }

  void set(Customization c) {
    if (identical(c, state)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_past.isEmpty || now - _lastPush > 900) {
      _past.add(state);
      if (_past.length > _maxHistory) _past.removeAt(0);
    }
    _lastPush = now;
    _future.clear();
    _commit(c);
  }

  /// Takes back the last change (or the last burst of changes).
  void undo() {
    if (_past.isEmpty) return;
    _future.add(state);
    _lastPush = 0;
    _commit(_past.removeLast());
  }

  void redo() {
    if (_future.isEmpty) return;
    _past.add(state);
    _lastPush = 0;
    _commit(_future.removeLast());
  }

  /// Everything back to the defaults (the saved looks are kept).
  void reset() => set(Customization(savedLooks: state.savedLooks));

  /// Only the look back to the defaults; menu, dashboard and editor choices stay.
  void resetLook() => set(state.withLook(const Customization()));

  /// Applies a look shared as JSON (see [Customization.lookJson]). Throws a [FormatException] for anything else.
  void applyLook(String json) {
    final m = jsonDecode(json);
    if (m is! Map) throw const FormatException('That is not a Prompt Forge look.');
    set(state.withLook(Customization.fromJson(Map<String, dynamic>.from(m))));
  }

  /// Applies a complete setup shared as JSON (see [Customization.toJson]): look, menu, dashboard, editor chips and
  /// library choices. The looks already saved on this device stay. Throws a [FormatException] for anything else.
  void applyEverything(String json) {
    final m = jsonDecode(json);
    if (m is! Map) throw const FormatException('That is not a Prompt Forge setup.');
    final c = Customization.fromJson(Map<String, dynamic>.from(m));
    set(c.copyWith(savedLooks: state.savedLooks));
  }

  /// Saves the current look under [name].
  void saveLook(String name) {
    final n = name.trim().isEmpty ? 'My look' : name.trim();
    final look = SavedLook(id: DateTime.now().microsecondsSinceEpoch.toString(), name: n.length > 24 ? n.substring(0, 24) : n, look: state.lookJson());
    set(state.copyWith(savedLooks: [...state.savedLooks, look]));
  }

  void renameLook(String id, String name) {
    final n = name.trim();
    if (n.isEmpty) return;
    set(state.copyWith(savedLooks: [for (final l in state.savedLooks) l.id == id ? SavedLook(id: l.id, name: n.length > 24 ? n.substring(0, 24) : n, look: l.look) : l]));
  }

  void deleteLook(String id) => set(state.copyWith(savedLooks: [for (final l in state.savedLooks) if (l.id != id) l]));

  void applySavedLook(String id) {
    final hit = state.savedLooks.where((l) => l.id == id);
    if (hit.isEmpty) return;
    set(state.withLook(Customization.fromJson(hit.first.look)));
  }
}

final customizeProvider = NotifierProvider<CustomizeNotifier, Customization>(CustomizeNotifier.new);
