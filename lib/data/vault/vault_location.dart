import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// True for the Google Play edition (`--dart-define=PF_PLAY_STORE=true`). That edition does not ask for "All files access",
/// so it keeps the vault in the app's own storage and relies on backups. Other editions can use any folder.
const bool kPlayStoreBuild = bool.fromEnvironment('PF_PLAY_STORE');

/// Remembers which folder is the vault and helps the user pick or create one.
class VaultLocationService {
  static const _kPath = 'vault_path';
  static const _kAutoBackup = 'auto_backup';
  static const _kAutoBackupMs = 'auto_backup_ms';
  final SharedPreferences prefs;
  VaultLocationService(this.prefs);

  String? get savedPath => prefs.getString(_kPath);

  Future<void> savePath(String path) => prefs.setString(_kPath, path);

  Future<void> forget() => prefs.remove(_kPath);

  /// Rolling safety backups (see SafetyBackup) are on unless the user turned them off.
  bool get autoBackupEnabled => prefs.getBool(_kAutoBackup) ?? true;
  Future<void> setAutoBackupEnabled(bool v) => prefs.setBool(_kAutoBackup, v);
  int get lastAutoBackupMs => prefs.getInt(_kAutoBackupMs) ?? 0;
  Future<void> markAutoBackup(int ms) => prefs.setInt(_kAutoBackupMs, ms);

  /// True when [path] is inside the app's own Android storage. That folder is deleted when the app is uninstalled and is
  /// hard to reach from a file manager, so the vault there needs a backup or a move to a shared folder.
  static bool isAppPrivatePath(String path) => path.contains('/Android/data/') || path.contains('/app_flutter');

  /// Android only: the vault lives somewhere an uninstall would erase.
  static bool atRiskOnUninstall(String? path) => Platform.isAndroid && path != null && isAppPrivatePath(path);

  /// Folder created by "Create a new vault": app documents folder (visible in the iOS
  /// Files app when file sharing is enabled; app-specific external storage on Android).
  Future<String> defaultVaultPath() async {
    Directory? base;
    if (Platform.isAndroid) {
      base = await getExternalStorageDirectory();
    }
    base ??= await getApplicationDocumentsDirectory();
    return p.join(base.path, 'PromptForge Vault');
  }

  /// Lets the user choose any existing folder. Returns null if cancelled.
  /// On Android 11+ a folder outside the app's own storage needs "All files access".
  Future<String?> pickFolder() async {
    final path = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Choose your Prompt Forge folder');
    if (path == null) return null;
    if (Platform.isAndroid && !isAppPrivatePath(path)) {
      if (kPlayStoreBuild) {
        throw const VaultAccessException(
            'This edition keeps your vault inside the app. Use "Create a new vault", then use Back up / Restore to move your notes.');
      }
      var status = await Permission.manageExternalStorage.status;
      if (!status.isGranted) status = await Permission.manageExternalStorage.request();
      if (!status.isGranted) {
        throw const VaultAccessException(
            'Android needs "All files access" to use a folder outside the app. Grant it in system settings, or use "Create a new vault" instead.');
      }
    }
    return path;
  }

  /// True when we can create the folder (if needed) and write inside it.
  Future<bool> isUsable(String path) async {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) await dir.create(recursive: true);
      final probe = File(p.join(path, '.pf_write_test'));
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }
}

class VaultAccessException implements Exception {
  final String message;
  const VaultAccessException(this.message);
  @override
  String toString() => message;
}
