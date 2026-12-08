import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Prompt Forge design tokens — taken 1:1 from the CSS variables of the original PromptForge.html.
class PfPalette {
  final Brightness brightness;
  final Color bg; // --bg-0
  final Color surface; // --bg-1 (cards, bars)
  final Color surface2; // --bg-2
  final Color surface3; // --bg-3 (secondary buttons, tags)
  final Color raised; // --bg-raised
  final Color borderSubtle; // --border-subtle (cards, bars)
  final Color border; // --border (controls)
  final Color borderStrong; // --border-strong
  final Color text;
  final Color textSecondary;
  final Color textTertiary;
  final Color amber;
  final Color blue;
  final Color green;
  final Color red;
  final Color violet;
  final Color editorBg;

  const PfPalette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.raised,
    required this.borderSubtle,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.amber,
    required this.blue,
    required this.green,
    required this.red,
    required this.violet,
    required this.editorBg,
  });

  static const dark = PfPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF0B0D10),
    surface: Color(0xFF12151A),
    surface2: Color(0xFF171B22),
    surface3: Color(0xFF1E232B),
    raised: Color(0xFF21262F),
    borderSubtle: Color(0xFF232830),
    border: Color(0xFF2C323C),
    borderStrong: Color(0xFF3A4150),
    text: Color(0xFFE7EAEE),
    textSecondary: Color(0xFFA8B0BC),
    textTertiary: Color(0xFF6B7280),
    amber: Color(0xFFE8A33D),
    blue: Color(0xFF5B8DEF),
    green: Color(0xFF4FAE7A),
    red: Color(0xFFE55A5A),
    violet: Color(0xFF9B7FE0),
    editorBg: Color(0xFF0D1013),
  );

  /// Foreground for text and icons that sit on the accent colour (dark on light accents, white on dark ones).
  Color get onAccent => ThemeData.estimateBrightnessForColor(amber) == Brightness.dark ? const Color(0xFFFFFFFF) : const Color(0xFF1A1206);

  PfPalette copyWith({Color? amber, Color? blue, Color? green, Color? red, Color? violet, Color? bg, Color? surface, Color? surface2, Color? surface3, Color? raised, Color? borderSubtle, Color? border, Color? borderStrong, Color? text, Color? textSecondary, Color? textTertiary, Color? editorBg}) => PfPalette(
        brightness: brightness,
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surface2: surface2 ?? this.surface2,
        surface3: surface3 ?? this.surface3,
        raised: raised ?? this.raised,
        borderSubtle: borderSubtle ?? this.borderSubtle,
        border: border ?? this.border,
        borderStrong: borderStrong ?? this.borderStrong,
        text: text ?? this.text,
        textSecondary: textSecondary ?? this.textSecondary,
        textTertiary: textTertiary ?? this.textTertiary,
        amber: amber ?? this.amber,
        blue: blue ?? this.blue,
        green: green ?? this.green,
        red: red ?? this.red,
        violet: violet ?? this.violet,
        editorBg: editorBg ?? this.editorBg,
      );

  // surface colours per style: bg, surface, surface2, surface3, raised, borderSubtle, border, borderStrong, editorBg
  // (light styles add: text, textSecondary, textTertiary)
  static const Map<String, List<int>> darkStyles = {
    'midnight': [0xFF0B0D10, 0xFF12151A, 0xFF171B22, 0xFF1E232B, 0xFF21262F, 0xFF232830, 0xFF2C323C, 0xFF3A4150, 0xFF0D1013],
    'amoled': [0xFF000000, 0xFF0A0A0B, 0xFF101012, 0xFF17181B, 0xFF1B1C20, 0xFF1A1B1F, 0xFF25272C, 0xFF33363D, 0xFF000000],
    'graphite': [0xFF16181B, 0xFF1D2024, 0xFF23272C, 0xFF2A2F35, 0xFF30363D, 0xFF2B3036, 0xFF353B43, 0xFF444C56, 0xFF181A1E],
    'navy': [0xFF0A0F1C, 0xFF0F1626, 0xFF141D31, 0xFF1B263E, 0xFF202C47, 0xFF1C2740, 0xFF263352, 0xFF34456B, 0xFF0B1120],
    'forest': [0xFF0A100D, 0xFF0F1713, 0xFF141E19, 0xFF1B2721, 0xFF203029, 0xFF1D2A23, 0xFF263830, 0xFF35493F, 0xFF0B110E],
    'plum': [0xFF0F0B12, 0xFF16111A, 0xFF1C1621, 0xFF251D2B, 0xFF2B2232, 0xFF271E2E, 0xFF31263A, 0xFF453754, 0xFF110C14],
  };

  static const Map<String, List<int>> lightStyles = {
    'paper': [0xFFF5F6F8, 0xFFFFFFFF, 0xFFFBFBFC, 0xFFF0F1F4, 0xFFFFFFFF, 0xFFE7E9ED, 0xFFDBDEE4, 0xFFC3C7D0, 0xFFFFFFFF, 0xFF1A1D23, 0xFF545B68, 0xFF868D99],
    'warm': [0xFFFAF6EF, 0xFFFFFDF8, 0xFFFBF8F1, 0xFFF2ECDF, 0xFFFFFFFF, 0xFFEBE4D6, 0xFFDFD6C3, 0xFFC9BEA6, 0xFFFFFDF8, 0xFF221E17, 0xFF5F574A, 0xFF938A79],
    'cool': [0xFFF1F5FA, 0xFFFFFFFF, 0xFFF8FAFD, 0xFFE9EFF7, 0xFFFFFFFF, 0xFFE0E7F1, 0xFFD2DBE8, 0xFFB7C3D6, 0xFFFFFFFF, 0xFF16202E, 0xFF4F5C70, 0xFF8190A5],
    'mint': [0xFFF0F7F3, 0xFFFFFFFF, 0xFFF7FBF9, 0xFFE6F1EB, 0xFFFFFFFF, 0xFFDCEBE2, 0xFFCEE0D5, 0xFFB1CBBB, 0xFFFFFFFF, 0xFF15241C, 0xFF4B6256, 0xFF7E9488],
  };

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

  /// [c] made lighter (positive) or darker (negative) by [dl] of its lightness.
  static Color _shift(Color c, double dl) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness + dl).clamp(0.0, 1.0).toDouble()).toColor();
  }

  /// The app palette for a brightness, a surface style and an accent colour.
  ///
  /// [overrides] holds colours the user replaced (keys: bg, surface, surface3, border, text, textSecondary, editorBg,
  /// green, red, blue, violet; ARGB ints). Choosing only a background is enough: cards, borders and text are derived
  /// from it so the screen stays readable. Anything the user sets by hand wins over the derived colour.
  static PfPalette make(Brightness brightness, String style, Color accent, {Map<String, int> overrides = const {}, bool highContrast = false}) {
    final dark = brightness == Brightness.dark;
    final base = dark ? PfPalette.dark : PfPalette.light;
    final c = (dark ? darkStyles : lightStyles)[style] ?? (dark ? darkStyles['midnight']! : lightStyles['paper']!);
    Color? ov(String k) {
      final v = overrides[k];
      return v == null ? null : Color(v);
    }

    var bg = Color(c[0]);
    var surface = Color(c[1]);
    var surface2 = Color(c[2]);
    var surface3 = Color(c[3]);
    var raised = Color(c[4]);
    var borderSubtle = Color(c[5]);
    var border = Color(c[6]);
    var borderStrong = Color(c[7]);
    var editorBg = Color(c[8]);
    var text = c.length > 9 ? Color(c[9]) : base.text;
    var textSecondary = c.length > 9 ? Color(c[10]) : base.textSecondary;
    var textTertiary = c.length > 9 ? Color(c[11]) : base.textTertiary;

    final obg = ov('bg');
    if (obg != null) {
      bg = obg;
      if (obg.computeLuminance() > 0.45) {
        // a bright page: white-ish cards, darker lines, dark text
        surface = _mix(obg, const Color(0xFFFFFFFF), 0.65);
        surface2 = _mix(obg, const Color(0xFFFFFFFF), 0.35);
        surface3 = _shift(obg, -0.05);
        raised = const Color(0xFFFFFFFF);
        borderSubtle = _shift(obg, -0.07);
        border = _shift(obg, -0.11);
        borderStrong = _shift(obg, -0.2);
        editorBg = surface;
        text = const Color(0xFF1A1D23);
        textSecondary = const Color(0xFF545B68);
        textTertiary = const Color(0xFF868D99);
      } else {
        // a dark page: slightly lighter cards and lines, light text
        surface = _shift(obg, 0.035);
        surface2 = _shift(obg, 0.065);
        surface3 = _shift(obg, 0.10);
        raised = _shift(obg, 0.125);
        borderSubtle = _shift(obg, 0.105);
        border = _shift(obg, 0.15);
        borderStrong = _shift(obg, 0.24);
        editorBg = _shift(obg, 0.012);
        text = const Color(0xFFE7EAEE);
        textSecondary = const Color(0xFFA8B0BC);
        textTertiary = const Color(0xFF6B7280);
      }
    }
    final osurface = ov('surface');
    if (osurface != null) {
      surface = osurface;
      surface2 = _mix(osurface, bg, 0.5);
      raised = osurface;
    }
    surface3 = ov('surface3') ?? surface3;
    final oborder = ov('border');
    if (oborder != null) {
      border = oborder;
      borderSubtle = _mix(oborder, surface, 0.5);
      borderStrong = _shift(oborder, dark ? 0.1 : -0.1);
    }
    final otext = ov('text');
    if (otext != null) {
      text = otext;
      textSecondary = _mix(otext, bg, 0.3);
      textTertiary = _mix(otext, bg, 0.55);
    }
    textSecondary = ov('textSecondary') ?? textSecondary;
    editorBg = ov('editorBg') ?? editorBg;
    if (highContrast) {
      border = borderStrong;
      borderSubtle = borderStrong;
      textSecondary = _mix(textSecondary, text, 0.55);
      textTertiary = _mix(textTertiary, text, 0.5);
    }
    return base.copyWith(
      amber: accent,
      blue: ov('blue'),
      green: ov('green'),
      red: ov('red'),
      violet: ov('violet'),
      bg: bg,
      surface: surface,
      surface2: surface2,
      surface3: surface3,
      raised: raised,
      borderSubtle: borderSubtle,
      border: border,
      borderStrong: borderStrong,
      editorBg: editorBg,
      text: text,
      textSecondary: textSecondary,
      textTertiary: textTertiary,
    );
  }

  static const light = PfPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF5F6F8),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFFBFBFC),
    surface3: Color(0xFFF0F1F4),
    raised: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFFE7E9ED),
    border: Color(0xFFDBDEE4),
    borderStrong: Color(0xFFC3C7D0),
    text: Color(0xFF1A1D23),
    textSecondary: Color(0xFF545B68),
    textTertiary: Color(0xFF868D99),
    amber: Color(0xFFE8A33D),
    blue: Color(0xFF5B8DEF),
    green: Color(0xFF4FAE7A),
    red: Color(0xFFE55A5A),
    violet: Color(0xFF9B7FE0),
    editorBg: Color(0xFFFFFFFF),
  );
}

/// Carries the palette the user chose (accent colour, surface style) inside the [ThemeData], so every `context.pf`
/// in the app picks it up without any screen having to know about customisation.
class PfThemeExt extends ThemeExtension<PfThemeExt> {
  final PfPalette palette;
  const PfThemeExt(this.palette);

  @override
  PfThemeExt copyWith({PfPalette? palette}) => PfThemeExt(palette ?? this.palette);

  @override
  PfThemeExt lerp(ThemeExtension<PfThemeExt>? other, double t) => other is PfThemeExt ? (t < 0.5 ? this : other) : this;
}

extension PfContext on BuildContext {
  PfPalette get pf {
    final t = Theme.of(this);
    return t.extension<PfThemeExt>()?.palette ?? (t.brightness == Brightness.dark ? PfPalette.dark : PfPalette.light);
  }
}

/// Page transitions switched off ("Animations: Off" in Customize).
class _NoTransitionsBuilder extends PageTransitionsBuilder {
  const _NoTransitionsBuilder();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => child;
}

/// Animation level chosen in Customize (full | reduced | off), readable from places that have no BuildContext.
class PfMotion {
  PfMotion._();
  static String level = 'full';

  static Duration scale(Duration d) => level == 'off' ? Duration.zero : (level == 'reduced' ? Duration(milliseconds: (d.inMilliseconds * 0.55).round()) : d);
}

/// Corner style chosen in Customize (sharp | rounded | soft), readable from places that have no BuildContext.
class PfShape {
  PfShape._();
  static double scale = 1.0;

  static void set(String corners) => scale = corners == 'sharp' ? 0.35 : (corners == 'soft' ? 1.5 : 1.0);

  /// A corner radius of [base] (the design value) scaled to the user's choice.
  static double r(double base) => base * scale;
}

class AppTheme {
  AppTheme._();

  static const List<String> uiFontFallback = ['Inter', 'SF Pro Text', 'Roboto', 'Segoe UI', 'sans-serif'];

  /// The font stack for a UI font id from Customize (inter | system | jetbrains | plex | fira).
  static List<String> fontStack(String id) {
    switch (id) {
      case 'system':
        return const ['Roboto', 'SF Pro Text', 'Segoe UI', 'sans-serif'];
      case 'jetbrains':
        return const ['JetBrains Mono', 'Menlo', 'Roboto Mono', 'monospace'];
      case 'plex':
        return const ['IBM Plex Mono', 'Menlo', 'Roboto Mono', 'monospace'];
      case 'fira':
        return const ['Fira Code', 'Menlo', 'Roboto Mono', 'monospace'];
      default:
        return uiFontFallback;
    }
  }

  /// [density]: compact | comfortable | spacious. [motion]: full | reduced | off.
  static ThemeData build(PfPalette p, {String density = 'comfortable', String motion = 'full', String uiFont = 'inter', String corners = 'rounded'}) {
    final shape = corners == 'sharp' ? 0.35 : (corners == 'soft' ? 1.5 : 1.0);
    double r(double v) => v * shape;
    final stack = fontStack(uiFont);
    final vd = density == 'compact' ? const VisualDensity(horizontal: -2, vertical: -2) : (density == 'spacious' ? VisualDensity.standard : const VisualDensity(horizontal: -1, vertical: -1));
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: p.amber,
      onPrimary: p.onAccent,
      secondary: p.blue,
      onSecondary: Colors.white,
      error: p.red,
      onError: Colors.white,
      surface: p.surface,
      onSurface: p.text,
    );
    final base = ThemeData(brightness: p.brightness, useMaterial3: true,
      visualDensity: vd, colorScheme: scheme);
    final text = base.textTheme.apply(bodyColor: p.text, displayColor: p.text, fontFamily: stack.first, fontFamilyFallback: stack);
    return base.copyWith(
      extensions: [PfThemeExt(p)],
      scaffoldBackgroundColor: p.bg,
      textTheme: text,
      dividerColor: p.border,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 20),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.amber.withValues(alpha: 0.16),
        labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.textSecondary)),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.amber : p.textTertiary)),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.amber.withValues(alpha: 0.16),
        selectedIconTheme: IconThemeData(color: p.amber),
        unselectedIconTheme: IconThemeData(color: p.textTertiary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(r(12)), borderSide: BorderSide(color: p.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(r(12)), borderSide: BorderSide(color: p.border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(r(12)), borderSide: BorderSide(color: p.blue, width: 1.3)),
        hintStyle: TextStyle(color: p.textTertiary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.amber,
          foregroundColor: p.onAccent,
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(12))),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, letterSpacing: 0.1),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          backgroundColor: p.surface3,
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
          side: BorderSide(color: p.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(12))),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.amber)),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: p.surface3,
        side: BorderSide(color: p.border),
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(10))),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: p.borderStrong,
        dragHandleSize: const Size(38, 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(r(24))), side: BorderSide(color: p.border)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(20)), side: BorderSide(color: p.border)),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.amber,
        unselectedLabelColor: p.textTertiary,
        indicatorColor: p.amber,
        dividerColor: p.borderSubtle,
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.surface2,
        contentTextStyle: TextStyle(color: p.text),
        behavior: SnackBarBehavior.floating,
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(14)), side: BorderSide(color: p.borderStrong)),
      ),
      pageTransitionsTheme: motion == 'off'
          ? const PageTransitionsTheme(builders: {
              TargetPlatform.android: _NoTransitionsBuilder(),
              TargetPlatform.iOS: _NoTransitionsBuilder(),
            })
          : const PageTransitionsTheme(builders: {
              TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
              TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
            }),
      popupMenuTheme: PopupMenuThemeData(
        position: PopupMenuPosition.under,
        color: p.raised,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x99000000),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r(14)), side: BorderSide(color: p.borderStrong)),
        textStyle: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w500),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: p.raised, borderRadius: BorderRadius.circular(r(8)), border: Border.all(color: p.borderStrong)),
        textStyle: TextStyle(color: p.text, fontSize: 12),
        waitDuration: const Duration(milliseconds: 500),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.amber,
        inactiveTrackColor: p.surface3,
        thumbColor: p.amber,
        overlayColor: p.amber.withValues(alpha: 0.16),
        trackHeight: 3.5,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.amber, linearTrackColor: p.surface2, circularTrackColor: p.surface2),
      scrollbarTheme: ScrollbarThemeData(thickness: const WidgetStatePropertyAll(3.5), radius: const Radius.circular(3), thumbColor: WidgetStatePropertyAll(p.borderStrong)),
      textSelectionTheme: TextSelectionThemeData(cursorColor: p.amber, selectionColor: p.amber.withValues(alpha: 0.3), selectionHandleColor: p.amber),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.amber : p.textTertiary),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.amber.withValues(alpha: 0.35) : p.surface2),
      ),
      dividerTheme: DividerThemeData(color: p.border, space: 1, thickness: 1),
    );
  }

  static ThemeData get dark => build(PfPalette.dark);
  static ThemeData get light => build(PfPalette.light);
}
