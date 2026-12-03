import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/util.dart';
import '../../data/vault/vault_location.dart';
import '../../data/vault/vault_repository.dart' show TrashItem;
import '../../state/device_settings.dart';
import '../../state/vault_notifier.dart';
import '../export_helpers.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'pf_charts.dart';

/// Everything that was deleted in the last 30 days, with Restore and Delete forever.
Future<void> showTrashSheet(BuildContext context) => showPfSheet<void>(context, title: 'Trash', full: true, builder: (_) => const _TrashSheet());

/// Where the vault lives, how safe it is, and the tools that keep it safe (backup, move, auto-backup, Trash).
Future<void> showVaultSafetySheet(BuildContext context) => showPfSheet<void>(context, title: 'Vault safety', full: true, builder: (_) => const _SafetySheet());

const Map<String, String> _kindLabel = {'prompt': 'Prompt', 'template': 'Template', 'pattern': 'Pattern', 'snippet': 'Shortcut', 'chain': 'Chain'};
const Map<String, IconData> _kindIcon = {
  'prompt': Icons.description_outlined,
  'template': Icons.web_asset_outlined,
  'pattern': Icons.bubble_chart_outlined,
  'snippet': Icons.bolt_outlined,
  'chain': Icons.account_tree_outlined,
};

class _TrashSheet extends ConsumerStatefulWidget {
  const _TrashSheet();

  @override
  ConsumerState<_TrashSheet> createState() => _TrashSheetState();
}

class _TrashSheetState extends ConsumerState<_TrashSheet> {
  List<TrashItem>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await ref.read(vaultProvider.notifier).trashItems();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _restore(TrashItem t) async {
    final title = await ref.read(vaultProvider.notifier).restoreFromTrash(t.entryId);
    if (!mounted) return;
    toast(context, title == null ? 'That item could not be restored.' : 'Restored “$title”');
    _load();
  }

  Future<void> _forever(TrashItem t) async {
    final ok = await confirmDialog(context, title: 'Delete forever?', message: '“${t.title}” will be removed for good. This cannot be undone.', confirmLabel: 'Delete forever', destructive: true);
    if (!ok) return;
    await ref.read(vaultProvider.notifier).deleteFromTrash(t.entryId);
    _load();
  }

  Future<void> _empty() async {
    final n = _items?.length ?? 0;
    final ok = await confirmDialog(context, title: 'Empty the Trash?', message: '$n item${n == 1 ? '' : 's'} will be removed for good. This cannot be undone.', confirmLabel: 'Empty Trash', destructive: true);
    if (!ok) return;
    await ref.read(vaultProvider.notifier).emptyTrash();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final items = _items;
    if (items == null) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
    if (items.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(icon: Icons.delete_outline, title: 'Trash is empty', body: 'Deleted prompts, templates, patterns, shortcuts and chains wait here for 30 days, so a slip never costs you your work.'),
      );
    }
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      Row(children: [
        Expanded(child: Text('${items.length} item${items.length == 1 ? '' : 's'} · removed automatically after 30 days', style: TextStyle(fontSize: 12.5, color: p.textTertiary))),
        TextButton(onPressed: _empty, child: Text('Empty Trash', style: TextStyle(color: p.red, fontWeight: FontWeight.w700))),
      ]),
      const SizedBox(height: 4),
      for (final t in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PfCard(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
                child: Icon(_kindIcon[t.kind] ?? Icons.description_outlined, size: 19, color: p.amber),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.title.isEmpty ? 'Untitled' : t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  const SizedBox(height: 2),
                  Text(
                    '${_kindLabel[t.kind] ?? t.kind} · deleted ${Utils.timeAgo(t.deletedAt)}${t.versionCount > 0 ? ' · ${t.versionCount} version${t.versionCount == 1 ? '' : 's'}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: p.textTertiary),
                  ),
                ]),
              ),
              IconButton(tooltip: 'Restore', icon: Icon(Icons.restore, color: p.green), onPressed: () => _restore(t)),
              IconButton(tooltip: 'Delete forever', icon: Icon(Icons.delete_forever_outlined, color: p.red), onPressed: () => _forever(t)),
            ]),
          ),
        ),
    ]);
  }
}

class _SafetySheet extends ConsumerStatefulWidget {
  const _SafetySheet();

  @override
  ConsumerState<_SafetySheet> createState() => _SafetySheetState();
}

class _SafetySheetState extends ConsumerState<_SafetySheet> {
  late bool _auto = ref.read(vaultProvider.notifier).location.autoBackupEnabled;
  int? _trash;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ref.read(vaultProvider.notifier).trashItems().then((l) {
      if (mounted) setState(() => _trash = l.length);
    });
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } on VaultAccessException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backupAndShare() => _run(() async {
        final root = ref.read(vaultProvider).rootPath;
        if (root == null) return;
        final json = await ref.read(vaultProvider.notifier).exportFullBackup();
        final file = await saveExportFile(root, 'prompt-forge-backup-${exportStamp()}.json', json);
        ref.read(deviceSettingsProvider.notifier).update(ref.read(deviceSettingsProvider).copyWith(lastBackupAt: Utils.nowMs()));
        if (mounted) toast(context, 'Saved to Exports/${file.uri.pathSegments.last}');
        await shareFilePath(file.path);
      });

  Future<void> _backupOutside() => _run(() async {
        final path = await ref.read(vaultProvider.notifier).autoSafetyBackup(force: true);
        if (!mounted) return;
        toast(context, path == null ? 'Could not write outside the app. Android needs "All files access" for that.' : 'Copy saved to ${path.split('/').take(path.split('/').length - 1).join('/')}');
      });

  Future<void> _move() => _run(() async {
        final vn = ref.read(vaultProvider.notifier);
        final path = await vn.location.pickFolder();
        if (path == null || !mounted) return;
        final ok = await confirmDialog(
          context,
          title: 'Move your vault here?',
          message: 'Everything is copied to\n$path\n\nThe current folder is left as it is, as an extra copy. Nothing is overwritten.',
          confirmLabel: 'Copy and switch',
        );
        if (!ok || !mounted) return;
        final r = await vn.moveVaultTo(path);
        if (mounted) toast(context, 'Vault moved: ${r.copied} file${r.copied == 1 ? '' : 's'} copied${r.skipped > 0 ? ', ${r.skipped} already there' : ''}.');
      });

  Widget _action(PfPalette p, {required IconData icon, required String title, required String body, required VoidCallback? onTap, Widget? trailing}) {
    return PfCard(
      onTap: _busy ? null : onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(children: [
        Icon(icon, color: p.amber),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            const SizedBox(height: 2),
            Text(body, style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textTertiary)),
          ]),
        ),
        trailing ?? Icon(Icons.chevron_right, color: p.textTertiary),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final root = ref.watch(vaultProvider).rootPath;
    final risk = VaultLocationService.atRiskOnUninstall(root);
    final ds = ref.watch(deviceSettingsProvider);
    final last = ds.lastBackupAt;
    final canMove = Platform.isAndroid && !kPlayStoreBuild;
    final statusColor = risk ? p.amber : p.green;
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      PfCard(
        borderColor: statusColor.withValues(alpha: 0.5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(risk ? Icons.warning_amber_rounded : Icons.verified_user_outlined, color: statusColor),
            const SizedBox(width: 10),
            Expanded(child: Text(risk ? 'Stored inside the app' : 'Stored in a folder you control', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
          ]),
          const SizedBox(height: 8),
          Text(
            risk
                ? 'This folder belongs to the app. If you uninstall Prompt Forge or clear its data, Android deletes it with everything inside. Make a backup, or move the vault to a normal folder.'
                : 'Your prompts are plain Markdown files in this folder. Back them up now and then.',
            style: TextStyle(fontSize: 13, height: 1.45, color: p.textSecondary),
          ),
          const SizedBox(height: 10),
          SelectableText(root ?? '', style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 11.5, color: p.textTertiary)),
        ]),
      ),
      const SizedBox(height: 12),
      _action(
        p,
        icon: Icons.ios_share,
        title: 'Back up and share',
        body: last == 0 ? 'No backup yet. Saves one file you can keep in Drive, email or WhatsApp.' : 'Last backup ${Utils.timeAgo(last)}. Saves one file you can keep anywhere.',
        onTap: _backupAndShare,
      ),
      if (Platform.isAndroid && !kPlayStoreBuild) ...[
        const SizedBox(height: 10),
        _action(
          p,
          icon: Icons.save_alt,
          title: 'Auto-backup outside the app',
          body: 'Keeps the 5 newest copies in Documents/PromptForge Backups, so an uninstall cannot erase them. Needs "All files access".',
          onTap: () => _backupOutside(),
          trailing: Switch(
            value: _auto,
            onChanged: (v) {
              setState(() => _auto = v);
              ref.read(vaultProvider.notifier).location.setAutoBackupEnabled(v);
            },
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text('Tap the card to make a copy right now.', style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
        ),
      ],
      if (canMove) ...[
        const SizedBox(height: 10),
        _action(p, icon: Icons.drive_file_move_outlined, title: 'Move vault to another folder', body: 'Copies everything to a folder you pick (for example Documents) and switches to it. The old folder stays as a copy.', onTap: _move),
      ],
      const SizedBox(height: 10),
      _action(
        p,
        icon: Icons.delete_outline,
        title: 'Trash',
        body: 'Deleted items wait here for 30 days. Restore them with their history.',
        onTap: () => showTrashSheet(context),
        trailing: _trash == null ? null : PfPill('$_trash', _trash == 0 ? p.textTertiary : p.amber),
      ),
    ]);
  }
}

/// A warning card for the Dashboard when the vault would be deleted by an uninstall. Renders nothing otherwise.
class PfVaultRiskBanner extends ConsumerStatefulWidget {
  const PfVaultRiskBanner({super.key});

  @override
  ConsumerState<PfVaultRiskBanner> createState() => _PfVaultRiskBannerState();
}

class _PfVaultRiskBannerState extends ConsumerState<PfVaultRiskBanner> {
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    final root = ref.watch(vaultProvider).rootPath;
    if (_hidden || !VaultLocationService.atRiskOnUninstall(root)) return const SizedBox.shrink();
    final p = context.pf;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: p.amber.withValues(alpha: 0.45))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.shield_outlined, color: p.amber),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Protect your vault', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              const SizedBox(height: 3),
              Text('It lives inside the app, so uninstalling would erase it. Back it up or move it to a normal folder.', style: TextStyle(fontSize: 12.5, height: 1.4, color: p.textSecondary)),
              const SizedBox(height: 8),
              Row(children: [
                FilledButton(onPressed: () => showVaultSafetySheet(context), style: FilledButton.styleFrom(visualDensity: VisualDensity.compact), child: const Text('Protect now')),
                TextButton(onPressed: () => setState(() => _hidden = true), child: Text('Later', style: TextStyle(color: p.textSecondary))),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
