import 'package:flutter/material.dart';

import '../../state/customize.dart';
import 'app_theme.dart';

/// Builds the app palette from the user's choices: surface style, accent, any colours they replaced, and (when [path]
/// is given) the colours they picked for that one screen.
PfPalette paletteFor(Customization c, Brightness b, {String? path}) {
  final dark = b == Brightness.dark;
  final overrides = Map<String, int>.from(dark ? c.darkColors : c.lightColors);
  var accent = c.accent;
  final s = path == null ? null : c.sections[path];
  if (s != null) {
    if (s.accent != 0) accent = s.accent;
    if (s.bg != 0) overrides['bg'] = s.bg;
    if (s.card != 0) overrides['surface'] = s.card;
  }
  return PfPalette.make(b, dark ? c.darkStyle : c.lightStyle, Color(accent), overrides: overrides, highContrast: c.highContrast);
}

final Map<String, ThemeData> _themeCache = {};

String _signature(Customization c, Brightness b, SectionStyle? s) {
  final dark = b == Brightness.dark;
  final ov = dark ? c.darkColors : c.lightColors;
  final keys = ov.keys.toList()..sort();
  final parts = <String>[
    '${c.accent}',
    dark ? c.darkStyle : c.lightStyle,
    c.density,
    c.motion,
    c.uiFont,
    c.corners,
    '${c.highContrast}',
    '$dark',
    for (final k in keys) '$k=${ov[k]}',
    if (s != null) 's${s.accent}/${s.bg}/${s.card}',
  ];
  return parts.join('|');
}

/// The complete [ThemeData] for a brightness. With [path], the colours picked for that screen are applied on top.
/// Themes are cached, so asking again for the same look costs nothing.
ThemeData appThemeFor(Customization c, Brightness b, {String? path}) {
  final style = path == null ? null : c.sections[path];
  final used = style == null || style.isEmpty ? null : style;
  final key = _signature(c, b, used);
  final hit = _themeCache[key];
  if (hit != null) return hit;
  if (_themeCache.length > 48) _themeCache.clear();
  final theme = AppTheme.build(
    paletteFor(c, b, path: used == null ? null : path),
    density: c.density,
    motion: c.motion,
    uiFont: c.uiFont,
    corners: c.corners,
  );
  _themeCache[key] = theme;
  return theme;
}
