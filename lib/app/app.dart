import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/customize.dart';
import '../state/device_settings.dart';
import '../state/tokenizer_provider.dart';
import '../state/vault_notifier.dart';
import '../ui/theme/app_theme.dart';
import 'router.dart';

class PromptForgeApp extends ConsumerStatefulWidget {
  const PromptForgeApp({super.key});

  @override
  ConsumerState<PromptForgeApp> createState() => _PromptForgeAppState();
}

class _PromptForgeAppState extends ConsumerState<PromptForgeApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(vaultProvider.notifier).bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Like Obsidian: pick up files that were changed outside the app when we come back to the foreground.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && ref.read(vaultProvider).isReady) {
      ref.read(vaultProvider.notifier).rescan();
    }
    if (state == AppLifecycleState.paused && ref.read(vaultProvider).isReady) {
      // At most every few hours, and only where the device lets us write outside the app (see SafetyBackup).
      unawaited(ref.read(vaultProvider.notifier).autoSafetyBackup());
    }
  }

  // The two themes are rebuilt only when something about the look really changed.
  String _themeKey = '';
  ThemeData _light = AppTheme.light;
  ThemeData _dark = AppTheme.dark;

  void _themes(Customization c) {
    final key = '${c.accent}|${c.darkStyle}|${c.lightStyle}|${c.density}|${c.motion}';
    if (key == _themeKey) return;
    _themeKey = key;
    final accent = Color(c.accent);
    _light = AppTheme.build(PfPalette.make(Brightness.light, c.lightStyle, accent), density: c.density, motion: c.motion);
    _dark = AppTheme.build(PfPalette.make(Brightness.dark, c.darkStyle, accent), density: c.density, motion: c.motion);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(deviceSettingsProvider);
    final c = ref.watch(customizeProvider);
    final router = ref.watch(routerProvider);
    ref.watch(tokenizerProvider); // warm the exact tokenizer in the background
    PfMotion.level = c.motion;
    _themes(c);
    return MaterialApp.router(
      title: 'Prompt Forge',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: settings.themeMode,
      routerConfig: router,
      builder: (context, child) {
        final zoomed = _UiZoom(zoom: settings.uiZoom, textScale: settings.uiScale, child: child ?? const SizedBox.shrink());
        if (c.dim >= 0.999 && c.warmth <= 0.001) return zoomed;
        // Brightness and night light are soft overlays above everything (dialogs and sheets included).
        return Stack(textDirection: TextDirection.ltr, fit: StackFit.expand, children: [
          zoomed,
          if (c.dim < 0.999) IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: (1 - c.dim) * 0.9))),
          if (c.warmth > 0.001) IgnorePointer(child: ColoredBox(color: const Color(0xFFFF9A3C).withValues(alpha: c.warmth * 0.22))),
        ]);
      },
    );
  }
}

/// Scales the whole interface like browser zoom. The app is laid out in a virtual viewport of
/// `size / zoom` and then painted scaled by `zoom`, so text, icons, paddings and tap targets all shrink (or
/// grow) together. Insets (status bar, keyboard) are scaled to match, and overlays such as dialogs, sheets and
/// menus live inside the Navigator, so they follow along. Hit testing, scrolling and the keyboard's caret
/// tracking all use the transformed coordinates, so nothing else has to know.
class _UiZoom extends StatelessWidget {
  final double zoom;
  final double textScale;
  final Widget child;
  const _UiZoom({required this.zoom, required this.textScale, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final z = zoom.clamp(kMinUiZoom, kMaxUiZoom).toDouble();
    final data = mq.copyWith(textScaler: TextScaler.linear(textScale));
    if ((z - 1).abs() < 0.001) return MediaQuery(data: data, child: child);
    final vw = mq.size.width / z, vh = mq.size.height / z;
    return MediaQuery(
      data: data.copyWith(
        size: Size(vw, vh),
        padding: mq.padding / z,
        viewPadding: mq.viewPadding / z,
        viewInsets: mq.viewInsets / z,
        systemGestureInsets: mq.systemGestureInsets / z,
      ),
      child: SizedBox(
        width: mq.size.width,
        height: mq.size.height,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: vw,
            maxWidth: vw,
            minHeight: vh,
            maxHeight: vh,
            child: Transform.scale(scale: z, alignment: Alignment.topLeft, child: child),
          ),
        ),
      ),
    );
  }
}
