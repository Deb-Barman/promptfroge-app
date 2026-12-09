import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/engines/storage.dart';
import '../state/customize.dart';
import '../state/device_settings.dart';
import '../state/storage_policy.dart';
import '../state/trash_provider.dart';
import '../ui/onboarding.dart';
import '../ui/quick_capture.dart';
import '../ui/search_sheet.dart';
import '../ui/theme/app_theme.dart';
import '../ui/widgets/brand_logo.dart';

class _Item {
  final IconData icon;
  final String label;

  final String route;
  const _Item(this.icon, this.label, this.route);
}

// Same order as the original PromptForge.html side rail.
const List<_Item> _main = [
  _Item(Icons.space_dashboard_outlined, 'Dashboard', '/dashboard'),
  _Item(Icons.edit_outlined, 'Editor', '/editor'),
  _Item(Icons.view_agenda_outlined, 'Builder', '/builder'),
  _Item(Icons.menu_book_outlined, 'Library', '/library'),
  _Item(Icons.vertical_split_outlined, 'Compare', '/compare'),
  _Item(Icons.dashboard_customize_outlined, 'Templates', '/templates'),
  _Item(Icons.bolt_outlined, 'Shortcuts', '/shortcuts'),
  _Item(Icons.bubble_chart_outlined, 'Patterns', '/patterns'),
  _Item(Icons.account_tree_outlined, 'Chains', '/chains'),
  _Item(Icons.history, 'History', '/history'),
  _Item(Icons.bar_chart_rounded, 'Analytics', '/analytics'),
  _Item(Icons.school_outlined, 'Learn', '/learn'),
];

const List<_Item> _extra = [
  _Item(Icons.hub_outlined, 'Links graph', '/graph'),
  _Item(Icons.event_note_outlined, 'Search by date', '/date-search'),
  _Item(Icons.import_export, 'Import / Export', '/data'),
  _Item(Icons.storage_outlined, 'Storage', '/storage'),
  _Item(Icons.delete_outline, 'Trash', '/trash'),
];

const _Item _settings = _Item(Icons.settings_outlined, 'Settings', '/settings');
const _Item _customize = _Item(Icons.palette_outlined, 'Customize', '/customize');

/// Slide-in navigation drawer that mirrors the side rail of the original web app.
class AppDrawer extends ConsumerWidget {
  final String currentPath;
  const AppDrawer({super.key, required this.currentPath});

  void _open(BuildContext context, _Item it) {
    Navigator.of(context).pop(); // close the drawer
    if (it.route != currentPath) context.go(it.route);
  }

  Widget _tile(BuildContext context, PfPalette p, _Item it, {int badge = 0, String? label, Color? tint}) {
    final selected = it.route == currentPath;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Material(
        color: selected ? p.amber.withOpacity(0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _open(context, it),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Icon(it.icon, size: 20, color: selected ? p.amber : (tint ?? p.textSecondary)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(label ?? it.label, style: TextStyle(fontSize: 15, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? p.amber : p.text)),
              ),
              if (badge > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: p.red.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                  child: Text(badge > 99 ? '99+' : '$badge', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: p.red)),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final ds = ref.watch(deviceSettingsProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final trashCount = ref.watch(trashListProvider).valueOrNull?.length ?? 0;
    final cz = ref.watch(customizeProvider);
    final byRoute = {for (final i in [..._main, ..._extra]) i.route: i};
    // The name and icon colour the user gave an entry in Customize.
    // How many stores (or the whole-app cap) are close to or over a limit the user set.
    final storagePolicy = ref.watch(storagePolicyProvider);
    final storageReport = ref.watch(storageReportProvider);
    var storageAlerts = 0;
    if (storageReport != null && storagePolicy.hasLimits) {
      for (final d in kStores) {
        final st = limitStatus(storageReport.bytesOf(d.id), storagePolicy.limitOf(d.id), storagePolicy.warnAt);
        if (st == 'warn' || st == 'full') storageAlerts++;
      }
      final t = limitStatus(storageReport.total, storagePolicy.totalLimit, storagePolicy.warnAt);
      if (t == 'warn' || t == 'full') storageAlerts++;
    }
    Widget tile(_Item it, {int badge = 0}) {
      final sec = cz.sections[it.route];
      return _tile(context, p, it, badge: badge, label: cz.navLabel(it.route, it.label), tint: sec != null && sec.accent != 0 ? Color(sec.accent) : null);
    }

    // The menu as the user arranged it: their order, without the entries they hid.
    final mainItems = [for (final d in cz.orderedNav(extra: false)) if (cz.navVisible(d.route) && byRoute[d.route] != null) byRoute[d.route]!];
    final extraItems = [for (final d in cz.orderedNav(extra: true)) if (cz.navVisible(d.route) && byRoute[d.route] != null) byRoute[d.route]!];
    return Drawer(
      backgroundColor: p.surface,
      width: 292,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
            child: Row(children: [
              const BrandMarkTile(size: 42, glow: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(cz.drawerTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  Text('Local-first · works offline', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                ]),
              ),
              IconButton(
                tooltip: dark ? 'Switch to light theme' : 'Switch to dark theme',
                icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                onPressed: () => ref.read(deviceSettingsProvider.notifier).update(ds.copyWith(themeMode: dark ? ThemeMode.light : ThemeMode.dark)),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Material(
              color: p.surface2,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Navigator.of(context).pop();
                  showSearchSheet(context, ref);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: p.border)),
                  child: Row(children: [
                    Icon(Icons.search, size: 18, color: p.textTertiary),
                    const SizedBox(width: 10),
                    Text('Search everything…', style: TextStyle(fontSize: 14, color: p.textTertiary)),
                  ]),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 8), children: [
              for (final it in mainItems) tile(it),
              if (mainItems.isNotEmpty && extraItems.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8), child: Divider(height: 1, color: p.border)),
              for (final it in extraItems) tile(it, badge: it.route == '/trash' ? trashCount : (it.route == '/storage' ? storageAlerts : 0)),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  ActionChip(
                    avatar: const Icon(Icons.bolt, size: 16),
                    label: const Text('Quick capture'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      showQuickCapture(context, ref);
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.waving_hand_outlined, size: 16),
                    label: const Text('Welcome tour'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      showWelcome(context, ref);
                    },
                  ),
                ]),
              ),
            ]),
          ),
          Divider(height: 1, color: p.border),
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(mainAxisSize: MainAxisSize.min, children: [tile(_customize), tile(_settings)])),
        ]),
      ),
    );
  }
}
