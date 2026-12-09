import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/engines/storage.dart';
import 'device_settings.dart';

const String _kPolicyKey = 'storage_policy_v1';
const String _kHistoryKey = 'storage_history_v1';

/// The limits the user set in Storage (kept on this device, next to the other device settings).
class StoragePolicyNotifier extends Notifier<StoragePolicy> {
  SharedPreferences? _prefs;

  @override
  StoragePolicy build() {
    try {
      _prefs = ref.read(sharedPrefsProvider);
      final raw = _prefs!.getString(_kPolicyKey);
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) return StoragePolicy.fromJson(Map<String, dynamic>.from(m));
      }
    } catch (_) {
      // no preferences available (tests) or a damaged save: no limits
    }
    return const StoragePolicy();
  }

  void set(StoragePolicy p) {
    state = p;
    try {
      _prefs?.setString(_kPolicyKey, jsonEncode(p.toJson()));
    } catch (_) {
      // best effort
    }
  }
}

final storagePolicyProvider = NotifierProvider<StoragePolicyNotifier, StoragePolicy>(StoragePolicyNotifier.new);

/// The latest measurement (null until the vault was measured once).
final storageReportProvider = StateProvider<StorageReport?>((ref) => null);

/// A message the app should show once, wherever the user is (a limit was reached, space was freed automatically).
class StorageNotice {
  final String message;
  final int stamp;
  const StorageNotice(this.message, this.stamp);
}

final storageNoticeProvider = StateProvider<StorageNotice?>((ref) => null);

/// Thrown when a new item cannot be created because its store (or the whole app) is set to stop at its limit.
class StorageFullException implements Exception {
  final String message;
  const StorageFullException(this.message);

  @override
  String toString() => message;
}

/// Days of total size, for the growth chart (day -> bytes).
Map<String, int> loadStorageHistory(SharedPreferences? prefs) {
  try {
    final raw = prefs?.getString(_kHistoryKey);
    if (raw == null || raw.isEmpty) return {};
    final m = jsonDecode(raw);
    if (m is! Map) return {};
    final out = <String, int>{};
    m.forEach((k, v) {
      if (v is num && DateTime.tryParse('$k') != null) out['$k'] = v.toInt();
    });
    return out;
  } catch (_) {
    return {};
  }
}

void saveStorageHistory(SharedPreferences? prefs, Map<String, int> history) {
  try {
    prefs?.setString(_kHistoryKey, jsonEncode(history));
  } catch (_) {
    // best effort
  }
}

/// How many bytes the app's own preferences take (every stored value, as text).
int preferencesBytes(SharedPreferences? prefs) {
  if (prefs == null) return 0;
  var n = 0;
  try {
    for (final k in prefs.getKeys()) {
      final v = prefs.get(k);
      if (v != null) n += k.length + '$v'.length;
    }
  } catch (_) {
    // unreadable: report what was counted
  }
  return n;
}
