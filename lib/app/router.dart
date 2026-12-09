import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../state/customize.dart';
import '../state/vault_notifier.dart';
import '../ui/screens/analytics_screen.dart';
import '../ui/screens/builder_screen.dart';
import '../ui/screens/chains_screen.dart';
import '../ui/screens/compare_screen.dart';
import '../ui/screens/customize_screen.dart';
import '../ui/screens/dashboard_screen.dart';
import '../ui/screens/data_screen.dart';
import '../ui/screens/date_search_screen.dart';
import '../ui/screens/editor/editor_screen.dart';
import '../ui/screens/graph_screen.dart';
import '../ui/screens/history_screen.dart';
import '../ui/screens/learn_screen.dart';
import '../ui/screens/library_screen.dart';
import '../ui/screens/patterns_screen.dart';
import '../ui/screens/settings_screen.dart';
import '../ui/screens/shortcuts_screen.dart';
import '../ui/screens/storage_screen.dart';
import '../ui/screens/templates_screen.dart';
import '../ui/screens/trash_screen.dart';
import '../ui/screens/vault_setup_screen.dart';
import '../ui/theme/app_theme.dart';
import '../ui/widgets/brand_logo.dart';
import '../ui/widgets/pf_chrome.dart';
import 'nav_history.dart';
import 'shell.dart';

/// Soft fade + tiny lift for pages opened from the drawer (about 220 ms, no jank on mid-range phones).
CustomTransitionPage<void> _page(GoRouterState state, Widget child) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: PfMotion.scale(const Duration(milliseconds: 220)),
      reverseTransitionDuration: PfMotion.scale(const Duration(milliseconds: 160)),
      transitionsBuilder: (context, animation, secondary, child) {
        if (PfMotion.level == 'off') return child;
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.015), end: Offset.zero).animate(curved), child: child),
        );
      },
    );

GoRoute _chromePage(String path, Widget Function(GoRouterState) build) =>
    GoRoute(path: path, pageBuilder: (c, s) => _page(s, PfChrome(currentPath: path, child: build(s))));

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen<VaultState>(vaultProvider, (prev, next) {
    if (prev?.status != next.status) refresh.value++;
  });
  ref.onDispose(refresh.dispose);

  // Keep the branded loading screen up for a few seconds on every launch so it can actually be seen.
  if (ref.read(splashHoldProvider)) {
    final splashMs = ref.read(customizeProvider).splashMs;
    final splashTimer = Timer(Duration(milliseconds: splashMs), () {
      ref.read(splashHoldProvider.notifier).state = false;
      refresh.value++;
    });
    ref.onDispose(splashTimer.cancel);
  }

  final router = GoRouter(
    initialLocation: ref.read(customizeProvider).startRoute,
    refreshListenable: refresh,
    redirect: (context, state) {
      final ready = ref.read(vaultProvider).isReady;
      final atSetup = state.matchedLocation == '/vault';
      if (ref.read(splashHoldProvider)) return atSetup ? null : '/vault';
      if (!ready && !atSetup) return '/vault';
      if (ready && atSetup) return ref.read(customizeProvider).startRoute;
      return null;
    },
    routes: [
      GoRoute(path: '/vault', builder: (c, s) => const VaultSetupScreen()),
      StatefulShellRoute(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        // Tabs cross-fade and the hidden ones stop ticking (no wasted animation work while off-screen).
        navigatorContainerBuilder: (context, shell, children) => _FadeBranches(currentIndex: shell.currentIndex, children: children),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/dashboard', builder: (c, s) => const DashboardScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/editor', builder: (c, s) => const EditorScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/library', builder: (c, s) => const LibraryScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/builder', builder: (c, s) => const BuilderScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/settings', builder: (c, s) => const SettingsScreen())]),
        ],
      ),
      _chromePage('/templates', (s) => const TemplatesScreen()),
      _chromePage('/shortcuts', (s) => const ShortcutsScreen()),
      _chromePage('/patterns', (s) => const PatternsScreen()),
      _chromePage('/chains', (s) => const ChainsScreen()),
      GoRoute(path: '/history', pageBuilder: (c, s) => _page(s, PfChrome(currentPath: '/history', child: HistoryScreen(initialPromptId: s.uri.queryParameters['id'])))),
      _chromePage('/analytics', (s) => const AnalyticsScreen()),
      _chromePage('/compare', (s) => const CompareScreen()),
      _chromePage('/learn', (s) => const LearnScreen()),
      _chromePage('/graph', (s) => const GraphScreen()),
      _chromePage('/data', (s) => const DataScreen()),
      _chromePage('/storage', (s) => const StorageScreen()),
      _chromePage('/date-search', (s) => const DateSearchScreen()),
      _chromePage('/trash', (s) => const TrashScreen()),
      _chromePage('/customize', (s) => const CustomizeScreen()),
    ],
  );

  // Remember visited screens so the back button can walk back through them.
  void track() {
    final cfg = router.routerDelegate.currentConfiguration;
    if (cfg.isEmpty) return;
    NavHistory.record(cfg.uri.toString());
  }

  router.routerDelegate.addListener(track);
  ref.onDispose(() {
    router.routerDelegate.removeListener(track);
    NavHistory.clear();
  });
  return router;
});

/// Keeps every tab alive (so the editor, library scroll position etc. survive) but only paints and ticks the
/// current one, with a short fade when switching.
class _FadeBranches extends StatelessWidget {
  final int currentIndex;
  final List<Widget> children;
  const _FadeBranches({required this.currentIndex, required this.children});

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      for (var i = 0; i < children.length; i++)
        Offstage(
          offstage: i != currentIndex,
          child: TickerMode(
            enabled: i == currentIndex,
            child: _FadeIn(active: i == currentIndex, child: RepaintBoundary(child: children[i])),
          ),
        ),
    ]);
  }
}

class _FadeIn extends StatefulWidget {
  final bool active;
  final Widget child;
  const _FadeIn({required this.active, required this.child});

  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 180), value: 1);
  late final Animation<double> _opacity = CurvedAnimation(parent: _c, curve: Curves.easeOut);

  @override
  void didUpdateWidget(_FadeIn old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _opacity, child: widget.child);
}
