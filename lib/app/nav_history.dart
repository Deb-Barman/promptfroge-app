import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../ui/widgets/common.dart' show toast;

/// Remembers where the user has been so the Android back button behaves like a normal app:
/// back goes to the previous screen instead of closing everything.
///
/// The app navigates with `context.go(...)` (drawer, tabs, "open in editor"), which replaces the route stack,
/// so the system has nothing to pop and used to quit the app. This keeps a small history of visited locations
/// and [PfChrome] uses it to answer the back gesture.
class NavHistory {
  NavHistory._();

  static final List<String> _stack = <String>[];
  static const int _max = 40;

  /// Records a visited location (called by the router listener).
  static void record(String location) {
    if (location.isEmpty || location == '/vault') return;
    if (_stack.isNotEmpty && _stack.last == location) return;
    _stack.remove(location); // a revisit moves to the top instead of growing the list
    _stack.add(location);
    if (_stack.length > _max) _stack.removeAt(0);
  }

  /// Drops the current location and returns the one before it (null when there is nothing to go back to).
  static String? popPrevious() {
    if (_stack.length < 2) return null;
    _stack.removeLast();
    return _stack.last;
  }

  static void clear() => _stack.clear();

  @visibleForTesting
  static List<String> get debugStack => List<String>.unmodifiable(_stack);
}

/// Lets a screen swallow the back gesture for its own transient UI (find bar, open panel, suggestion list …)
/// before the app navigates away. Return true when the press was handled.
typedef BackInterceptor = bool Function(String currentPath);

class BackInterceptors {
  BackInterceptors._();

  static final List<BackInterceptor> _list = <BackInterceptor>[];

  static void add(BackInterceptor f) {
    if (!_list.contains(f)) _list.add(f);
  }

  static void remove(BackInterceptor f) => _list.remove(f);

  static bool handle(String currentPath) {
    for (final f in _list.reversed.toList()) {
      if (f(currentPath)) return true;
    }
    return false;
  }
}

/// Decides what the back gesture does, in this order:
/// 1. close the open drawer, 2. leave Zen mode, 3. let the screen close its own panels,
/// 4. pop a pushed page, 5. go to the previously visited screen, 6. go Home,
/// 7. on Home, ask for a second press within two seconds before closing the app.
class BackCoordinator {
  DateTime? _lastExitTap;

  /// [exitZen] returns true when Zen mode was on and has been switched off.
  void onBack(
    BuildContext context, {
    required String currentPath,
    required ScaffoldState? scaffold,
    required bool Function() exitZen,
  }) {
    if (scaffold != null && scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
      return;
    }
    if (exitZen()) return;
    if (BackInterceptors.handle(currentPath)) return;
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    final prev = NavHistory.popPrevious();
    if (prev != null && prev != currentPath) {
      router.go(prev);
      return;
    }
    if (currentPath != '/dashboard') {
      router.go('/dashboard');
      return;
    }
    final now = DateTime.now();
    final last = _lastExitTap;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastExitTap = now;
    toast(context, 'Press back again to exit');
  }
}
