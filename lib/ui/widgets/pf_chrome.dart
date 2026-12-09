import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_drawer.dart';
import '../../app/nav_history.dart';
import '../../state/brain_provider.dart';
import '../../state/customize.dart';
import '../../state/storage_policy.dart';
import '../../domain/engines/storage.dart';
import '../../state/device_settings.dart';
import '../../state/vault_notifier.dart';
import '../search_sheet.dart';
import '../theme/app_theme.dart';
import '../theme/section_theme.dart';
import 'brain_sheet.dart';
import 'brand_logo.dart';
import 'common.dart';

export 'pf_menu.dart' show PfSelect, PfField, PfMenuItem, showPfMenu;

/// Word count of the document open in the editor (shown in the status bar like the web app).
final editorWordsProvider = StateProvider<int>((ref) => 0);

/// True while the editor is in Zen mode (hides the app chrome).
final zenModeProvider = StateProvider<bool>((ref) => false);

/// Lets any screen open the navigation drawer of the surrounding [PfChrome].
class PfChromeScope extends InheritedWidget {
  final VoidCallback openDrawer;
  const PfChromeScope({super.key, required this.openDrawer, required super.child});

  static PfChromeScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PfChromeScope>();

  @override
  bool updateShouldNotify(PfChromeScope oldWidget) => false;
}

const Map<String, String> kViewLabels = {
  '/dashboard': 'Dashboard',
  '/editor': 'Editor',
  '/builder': 'Builder',
  '/library': 'Library',
  '/compare': 'Compare',
  '/templates': 'Templates',
  '/shortcuts': 'Shortcuts',
  '/patterns': 'Patterns',
  '/chains': 'Chains',
  '/history': 'History',
  '/analytics': 'Analytics',
  '/learn': 'Learn',
  '/settings': 'Settings',
  '/graph': 'Graph',
  '/data': 'Import / Export',
  '/storage': 'Storage',
  '/date-search': 'Search by date',
  '/trash': 'Trash',
  '/customize': 'Customize',
};

/// The app frame of the original web app: a 52px top bar (menu, logo, search, theme, export),
/// the page, and a 26px status bar. The navigation drawer lives here too.
class PfChrome extends ConsumerStatefulWidget {
  final String currentPath;
  final Widget child;
  const PfChrome({super.key, required this.currentPath, required this.child});

  @override
  ConsumerState<PfChrome> createState() => _PfChromeState();
}

class _PfChromeState extends ConsumerState<PfChrome> {
  final GlobalKey<ScaffoldState> _key = GlobalKey<ScaffoldState>();
  final BackCoordinator _back = BackCoordinator();

  void _openDrawer() => _key.currentState?.openDrawer();

  /// Android back / swipe-back: walks back through visited screens instead of closing the app.
  void _onBack(bool didPop, Object? _) {
    if (didPop) return;
    _back.onBack(
      context,
      currentPath: widget.currentPath,
      scaffold: _key.currentState,
      exitZen: () {
        if (!ref.read(zenModeProvider)) return false;
        ref.read(zenModeProvider.notifier).state = false;
        return true;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // The colours the user picked for this screen (Customize > Sections & colours). Without any, the app theme is used
    // untouched, and the Theme widget below stays in the same place in the tree either way, so no screen loses its state.
    final cz = ref.watch(customizeProvider);
    final baseTheme = Theme.of(context);
    final sec = cz.sections[widget.currentPath];
    final themed = (sec == null || sec.isEmpty) ? baseTheme : appThemeFor(cz, baseTheme.brightness, path: widget.currentPath);
    final p = themed.extension<PfThemeExt>()?.palette ?? context.pf;
    // A storage limit was reached or space was freed automatically: say so wherever the user is.
    ref.listen<StorageNotice?>(storageNoticeProvider, (prev, next) {
      if (next == null || next.stamp == prev?.stamp) return;
      final m = ScaffoldMessenger.of(context);
      m.hideCurrentSnackBar();
      m.showSnackBar(SnackBar(
        content: Text(next.message),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: 'Storage', onPressed: () => context.go('/storage')),
      ));
    });
    final zen = ref.watch(zenModeProvider);
    final kb = MediaQuery.of(context).viewInsets.bottom > 0;
    final page = PfChromeScope(openDrawer: _openDrawer, child: widget.child);
    final Widget scaffold;
    if (zen) {
      scaffold = Scaffold(key: _key, resizeToAvoidBottomInset: false, backgroundColor: p.bg, body: page);
    } else {
      scaffold = Scaffold(
        key: _key,
        backgroundColor: p.bg,
        resizeToAvoidBottomInset: false,
        drawer: AppDrawer(currentPath: widget.currentPath),
        body: Column(children: [
          PfTopBar(onMenu: _openDrawer),
          Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, removeBottom: !kb, child: page)),
          if (!kb) PfStatusBar(path: widget.currentPath),
        ]),
      );
    }
    return Theme(data: themed, child: PopScope(canPop: false, onPopInvokedWithResult: _onBack, child: scaffold));
  }
}

class PfTopBar extends ConsumerWidget {
  final VoidCallback onMenu;
  const PfTopBar({super.key, required this.onMenu});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final top = MediaQuery.of(context).padding.top;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ds = ref.watch(deviceSettingsProvider);
    return Container(
      height: 52 + top,
      padding: EdgeInsets.only(top: top, left: 4, right: 4),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.borderSubtle)),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.surface2, p.surface]),
      ),
      child: Row(children: [
        IconButton(tooltip: 'Toggle navigation', icon: const Icon(Icons.menu_rounded), onPressed: onMenu),
        const BrandMarkTile(size: 30, glow: false),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showSearchSheet(context, ref),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.border)),
              child: Row(children: [
                Icon(Icons.search, size: 17, color: p.textTertiary),
                const SizedBox(width: 8),
                Expanded(child: Text('Search…', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.textTertiary))),
              ]),
            ),
          ),
        ),
        IconButton(
          tooltip: dark ? 'Switch to light theme' : 'Switch to dark theme',
          icon: Icon(dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined, size: 21),
          onPressed: () => ref.read(deviceSettingsProvider.notifier).update(ds.copyWith(themeMode: dark ? ThemeMode.light : ThemeMode.dark)),
        ),
        IconButton(tooltip: 'Export data', icon: const Icon(Icons.file_download_outlined, size: 22), onPressed: () => context.go('/data')),
      ]),
    );
  }
}

class PfStatusBar extends ConsumerWidget {
  final String path;
  const PfStatusBar({super.key, required this.path});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    ref.watch(vaultProvider.select((v) => v.revision));
    final data = ref.read(vaultProvider).data;
    var chars = 0;
    for (final x in data.prompts.values) {
      chars += x.body.length + x.title.length;
    }
    for (final t in data.templates.values) {
      chars += t.body.length + t.name.length;
    }
    final mb = chars / 1048576;
    final measured = ref.watch(storageReportProvider);
    final brainLevel = ref.watch(brainProvider.select((b) => b.model?.level.level));
    final words = path == '/editor' ? ref.watch(editorWordsProvider) : 0;
    final mono = TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 11, color: p.textTertiary);
    return Container(
      height: 26 + MediaQuery.of(context).padding.bottom,
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.borderSubtle))),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
          child: Text(kViewLabels[path] ?? '', style: mono.copyWith(color: p.amber, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 8),
        Text('$words words', style: mono),
        const SizedBox(width: 8),
        Text('·', style: mono),
        const Spacer(),
        if (brainLevel != null) ...[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showBrainSheet(context),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.psychology, size: 13, color: p.violet),
              const SizedBox(width: 3),
              Text('Lv $brainLevel', style: mono.copyWith(color: p.violet, fontWeight: FontWeight.w700)),
            ]),
          ),
          const SizedBox(width: 10),
        ],
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.go('/storage'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('${measured != null ? formatBytes(measured.total) : '${mb < 0.1 ? mb.toStringAsFixed(2) : mb.toStringAsFixed(1)} MB'} used locally', style: mono),
          ),
        ),
      ]),
    );
  }
}

/// Drop-in replacement for [AppBar]: the web app's big page title (+ optional subtitle) with the actions on the right.
class PfAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final String? subtitle;
  final List<Widget>? actions;
  final Widget? leading;
  final PreferredSizeWidget? bottom;
  const PfAppBar({super.key, this.title, this.subtitle, this.actions, this.leading, this.bottom});

  @override
  Size get preferredSize => Size.fromHeight((subtitle == null ? 60 : 82) + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Material(
      color: p.bg,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: subtitle == null ? 60 : 82,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 6, 0),
            child: Row(children: [
              if (leading != null) leading!,
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  DefaultTextStyle(
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: p.text, fontFamilyFallback: AppTheme.uiFontFallback),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: title ?? const SizedBox.shrink(),
                  ),
                  if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.textTertiary))),
                ]),
              ),
              if (actions != null) ...actions!,
            ]),
          ),
        ),
        if (bottom != null) bottom!,
      ]),
    );
  }
}

/// In-body page header (title, subtitle and a wrapping row of action buttons), like `.view-header` in the web app.
class PfPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  const PfPageHeader({super.key, required this.title, this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: p.text)),
        if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle!, style: TextStyle(fontSize: 13, color: p.textTertiary, height: 1.4))),
        if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions)),
      ]),
    );
  }
}

/// `.btn` / `.btn-primary` / `.btn-secondary` of the web app.
class PfBtn extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  const PfBtn({super.key, required this.label, this.icon, this.onPressed, this.primary = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final fg = primary ? p.onAccent : p.text;
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: Material(
        color: primary ? p.amber : p.surface3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PfShape.r(8)), side: BorderSide(color: primary ? p.amber : p.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(PfShape.r(8)),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 7)],
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Square icon button used next to [PfBtn]s in page headers.
class PfIconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  const PfIconBtn({super.key, required this.icon, required this.tooltip, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.surface3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PfShape.r(8)), side: BorderSide(color: p.border)),
        child: InkWell(borderRadius: BorderRadius.circular(PfShape.r(8)), onTap: onPressed, child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 19, color: p.textSecondary))),
      ),
    );
  }
}

/// Big-number stat card (`.stat-card`): icon, monospace number, small label.
class PfStatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const PfStatCard({super.key, required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderSubtle)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 22, color: p.textTertiary.withValues(alpha: 0.7)),
        const SizedBox(height: 10),
        Text(value, style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 36, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: p.text)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
      ]),
    );
  }
}

/// Small uppercase label used inside cards ("RECENTLY EDITED", "ACTIVITY — LAST 14 DAYS" …).
class PfCardLabel extends StatelessWidget {
  final String text;
  const PfCardLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: context.pf.textTertiary)),
      );
}


/// Underline tabs like the web app's `.tabs` (used instead of Material's SegmentedButton).
class PfTabs<T> extends StatelessWidget {
  final T value;
  final List<MapEntry<T, String>> options;
  final ValueChanged<T> onChanged;
  const PfTabs({super.key, required this.value, required this.options, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Row(children: [
      for (final o in options)
        Expanded(
          child: InkWell(
            onTap: () => onChanged(o.key),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: o.key == value ? p.amber : p.borderSubtle, width: o.key == value ? 2 : 1))),
              child: Text(o.value, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: o.key == value ? p.amber : p.textTertiary)),
            ),
          ),
        ),
    ]);
  }
}
