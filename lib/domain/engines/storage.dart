/// Storage: what the app keeps on the device, split into stores, and the limits the user may set on them.
///
/// Everything in this file is pure (no files, no UI), so it can be tested on its own. Measuring the folder lives in
/// `data/vault/storage_scanner.dart`, saving the user's limits in `state/storage_policy.dart`.
library;

const int kKB = 1024;
const int kMB = 1048576;
const int kGB = 1073741824;

/// What a store does when it reaches its limit.
const String kModeWarn = 'warn';
const String kModeClean = 'clean';
const String kModeBlock = 'block';

const Map<String, String> kModeLabels = {
  kModeWarn: 'Warn me',
  kModeClean: 'Auto-clean',
  kModeBlock: 'Stop new items',
};

const Map<String, String> kModeHints = {
  kModeWarn: 'Nothing is ever deleted or blocked. You only see a warning when the store gets close to its limit.',
  kModeClean: 'The oldest leftovers (old versions, deleted items, old backups) are removed by themselves to stay under the limit. Your prompts are never touched.',
  kModeBlock: 'Once the limit is reached you cannot create new items in this store until you free space. Editing and reading keep working.',
};

/// One store: a part of the app's data with its own size.
class StoreDef {
  final String id;
  final String label;
  final String blurb;

  /// Real content the user made (never deleted automatically).
  final bool content;

  /// Leftovers that can be cleaned up safely (old versions, deleted items, old backups).
  final bool reclaimable;

  /// Counts towards the total cap. Safety backups live outside the app's own folder, so they do not.
  final bool counted;
  final String? route;

  /// The modes this store supports ("warn" always works).
  final List<String> modes;
  const StoreDef(this.id, this.label, this.blurb, {this.content = false, this.reclaimable = false, this.counted = true, this.route, this.modes = const [kModeWarn]});
}

const List<StoreDef> kStores = [
  StoreDef('prompts', 'Prompts', 'Every prompt you wrote, one note file each.', content: true, route: '/library', modes: [kModeWarn, kModeBlock]),
  StoreDef('templates', 'Templates', 'Reusable prompts with variables.', content: true, route: '/templates', modes: [kModeWarn, kModeBlock]),
  StoreDef('patterns', 'Patterns', 'Patterns you made yourself. The built-in ones take no space.', content: true, route: '/patterns', modes: [kModeWarn, kModeBlock]),
  StoreDef('shortcuts', 'Shortcuts', 'Your / snippets for the editor.', content: true, route: '/shortcuts', modes: [kModeWarn, kModeBlock]),
  StoreDef('chains', 'Chains', 'Multi-step prompt workflows.', content: true, route: '/chains', modes: [kModeWarn, kModeBlock]),
  StoreDef('history', 'Version history', 'Saved versions of your prompts, so you can go back.', reclaimable: true, route: '/history', modes: [kModeWarn, kModeClean, kModeBlock]),
  StoreDef('trash', 'Trash', 'Deleted items waiting to be restored or removed for good.', reclaimable: true, route: '/trash', modes: [kModeWarn, kModeClean]),
  StoreDef('meta', 'Groups & settings', 'Groups, saved searches, builder layouts and vault settings.'),
  StoreDef('prefs', 'App settings & learning', 'Your Customize choices and what the app learned from how you write.'),
  StoreDef('backups', 'Safety backups', 'Rolling backups kept outside the app, so they survive an uninstall. Not counted in the total cap.', reclaimable: true, counted: false, modes: [kModeWarn, kModeClean]),
];

StoreDef storeDef(String id) => kStores.firstWhere((s) => s.id == id, orElse: () => kStores.first);

bool isStoreId(String id) => kStores.any((s) => s.id == id);

/// Size of one store.
class StoreUsage {
  final String id;
  final int bytes;

  /// Files (items for the trash).
  final int files;
  const StoreUsage(this.id, this.bytes, this.files);
}

/// One measurement of every store.
class StorageReport {
  final Map<String, StoreUsage> stores;

  /// When it was measured (ms since epoch).
  final int at;
  const StorageReport(this.stores, this.at);

  int bytesOf(String id) => stores[id]?.bytes ?? 0;
  int filesOf(String id) => stores[id]?.files ?? 0;

  /// Everything that counts towards the total cap.
  int get total {
    var t = 0;
    for (final d in kStores) {
      if (d.counted) t += bytesOf(d.id);
    }
    return t;
  }

  /// Total including the safety backups outside the app.
  int get everything => total + bytesOf('backups');

  /// How much of the counted total is leftovers that can be cleaned up.
  int get reclaimable {
    var t = 0;
    for (final d in kStores) {
      if (d.counted && d.reclaimable) t += bytesOf(d.id);
    }
    return t;
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Limits
// ---------------------------------------------------------------------------------------------------------------------

/// The limits the user set: one for the whole app, and one per store, each with what to do when it is reached.
class StoragePolicy {
  /// Bytes the app may use in total (0 = no cap).
  final int totalLimit;
  final String totalMode;
  final Map<String, int> limits;
  final Map<String, String> modes;

  /// Percent of a limit at which the warning starts.
  final int warnAt;
  const StoragePolicy({this.totalLimit = 0, this.totalMode = kModeWarn, this.limits = const {}, this.modes = const {}, this.warnAt = 80});

  bool get hasLimits => totalLimit > 0 || limits.isNotEmpty;

  int limitOf(String id) => limits[id] ?? 0;

  /// The mode of a store, always one the store supports.
  String modeOf(String id) {
    final m = modes[id];
    if (m != null && isStoreId(id) && storeDef(id).modes.contains(m)) return m;
    return kModeWarn;
  }

  StoragePolicy copyWith({int? totalLimit, String? totalMode, Map<String, int>? limits, Map<String, String>? modes, int? warnAt}) => StoragePolicy(
        totalLimit: totalLimit ?? this.totalLimit,
        totalMode: totalMode ?? this.totalMode,
        limits: limits ?? this.limits,
        modes: modes ?? this.modes,
        warnAt: warnAt ?? this.warnAt,
      );

  /// Sets (or, with 0 bytes, removes) the limit of a store.
  StoragePolicy withLimit(String id, int bytes, {String? mode}) {
    final l = Map<String, int>.from(limits);
    final m = Map<String, String>.from(modes);
    if (bytes <= 0) {
      l.remove(id);
      m.remove(id);
    } else {
      l[id] = bytes;
      if (mode != null) m[id] = mode;
    }
    return copyWith(limits: l, modes: m);
  }

  Map<String, dynamic> toJson() => {
        'totalLimit': totalLimit,
        'totalMode': totalMode,
        'limits': limits,
        'modes': modes,
        'warnAt': warnAt,
      };

  factory StoragePolicy.fromJson(Map<String, dynamic> m) {
    final limits = <String, int>{};
    final modes = <String, String>{};
    final rawLimits = m['limits'];
    if (rawLimits is Map) {
      rawLimits.forEach((k, v) {
        if (isStoreId('$k') && v is num && v > 0) limits['$k'] = v.toInt();
      });
    }
    final rawModes = m['modes'];
    if (rawModes is Map) {
      rawModes.forEach((k, v) {
        if (isStoreId('$k') && storeDef('$k').modes.contains('$v') && limits.containsKey('$k')) modes['$k'] = '$v';
      });
    }
    final total = m['totalLimit'];
    final tm = '${m['totalMode']}';
    final warn = m['warnAt'];
    return StoragePolicy(
      totalLimit: total is num && total > 0 ? total.toInt() : 0,
      totalMode: const [kModeWarn, kModeClean, kModeBlock].contains(tm) ? tm : kModeWarn,
      limits: limits,
      modes: modes,
      warnAt: warn is num ? warn.toInt().clamp(50, 95).toInt() : 80,
    );
  }
}

/// A ready-made set of limits.
class StoragePlan {
  final String id;
  final String label;
  final String blurb;
  final StoragePolicy policy;
  const StoragePlan(this.id, this.label, this.blurb, this.policy);
}

const List<StoragePlan> kStoragePlans = [
  StoragePlan(
    'light',
    'Light · 100 MB',
    'A small footprint. Old versions and deleted items clean themselves up.',
    StoragePolicy(
      totalLimit: 100 * kMB,
      limits: {'history': 20 * kMB, 'trash': 10 * kMB},
      modes: {'history': kModeClean, 'trash': kModeClean},
    ),
  ),
  StoragePlan(
    'balanced',
    'Balanced · 200 MB',
    'A 200 MB cap with warnings. Version history and trash tidy themselves.',
    StoragePolicy(
      totalLimit: 200 * kMB,
      limits: {'prompts': 100 * kMB, 'history': 50 * kMB, 'trash': 25 * kMB},
      modes: {'history': kModeClean, 'trash': kModeClean},
    ),
  ),
  StoragePlan(
    'strict',
    'Strict · 200 MB',
    'Hard stop at 200 MB in total and 100 MB for prompts. Nothing new can be created past that.',
    StoragePolicy(
      totalLimit: 200 * kMB,
      totalMode: kModeBlock,
      limits: {'prompts': 100 * kMB, 'history': 50 * kMB, 'trash': 25 * kMB},
      modes: {'prompts': kModeBlock, 'history': kModeClean, 'trash': kModeClean},
    ),
  ),
  StoragePlan(
    'roomy',
    'Roomy · 1 GB',
    'Plenty of space, just a warning when you pass 1 GB.',
    StoragePolicy(totalLimit: kGB),
  ),
];

/// none | ok | warn | full for [used] against [limit].
String limitStatus(int used, int limit, int warnAt) {
  if (limit <= 0) return 'none';
  if (used >= limit) return 'full';
  if (used * 100 >= limit * warnAt) return 'warn';
  return 'ok';
}

/// How far [used] is towards [limit], 0..1 (0 without a limit).
double usedFraction(int used, int limit) => limit <= 0 ? 0 : (used / limit).clamp(0.0, 1.0).toDouble();

/// Why a new item may not be created in [store] right now, or null when it may. Only the stores and the total that
/// were set to "Stop new items" can block, and only when a measurement exists.
String? blockReasonFor({required StoragePolicy policy, required StorageReport? report, required String store, int extraBytes = 0}) {
  if (report == null) return null;
  final limit = policy.limitOf(store);
  if (limit > 0 && policy.modeOf(store) == kModeBlock && report.bytesOf(store) + extraBytes > limit) {
    return '${storeDef(store).label} is full (${formatBytes(limit)} limit). Free some space or raise the limit in Storage.';
  }
  if (policy.totalLimit > 0 && policy.totalMode == kModeBlock && storeDef(store).counted && report.total + extraBytes > policy.totalLimit) {
    return 'The app reached its ${formatBytes(policy.totalLimit)} storage cap. Free some space or raise the cap in Storage.';
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------
// Sizes
// ---------------------------------------------------------------------------------------------------------------------

/// 1536 -> "1.5 KB", 5242880 -> "5.0 MB".
String formatBytes(int bytes) {
  if (bytes < kKB) return '$bytes B';
  if (bytes < kMB) {
    final v = bytes / kKB;
    return '${v.toStringAsFixed(v < 10 ? 1 : 0)} KB';
  }
  if (bytes < kGB) {
    final v = bytes / kMB;
    return '${v.toStringAsFixed(v < 100 ? 1 : 0)} MB';
  }
  return '${(bytes / kGB).toStringAsFixed(2)} GB';
}

/// "100", "100 mb", "1.5GB", "250 k" -> bytes. A bare number counts as [defaultUnit] (MB). Null when invalid or <= 0.
int? parseSize(String text, {String defaultUnit = 'mb'}) {
  final m = RegExp(r'^\s*([0-9]+(?:[.,][0-9]+)?)\s*([a-zA-Z]*)\s*$').firstMatch(text);
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!.replaceAll(',', '.'));
  if (n == null) return null;
  var unit = (m.group(2) ?? '').toLowerCase();
  if (unit.isEmpty) unit = defaultUnit.toLowerCase();
  final int mult;
  switch (unit) {
    case 'k':
    case 'kb':
      mult = kKB;
    case 'm':
    case 'mb':
      mult = kMB;
    case 'g':
    case 'gb':
      mult = kGB;
    default:
      return null;
  }
  final v = (n * mult).round();
  return v > 0 ? v : null;
}

// ---------------------------------------------------------------------------------------------------------------------
// Clean-up planning
// ---------------------------------------------------------------------------------------------------------------------

/// Something that can be removed: a path, how big it is and how old (ms since epoch; smaller = older).
class Reclaimable {
  final String path;
  final int bytes;
  final int at;
  const Reclaimable(this.path, this.bytes, this.at);
}

/// The oldest items first, taken until [bytesToFree] is reached (all of them when it is null).
List<Reclaimable> pickOldest(List<Reclaimable> items, int? bytesToFree) {
  final sorted = [...items]..sort((a, b) => a.at.compareTo(b.at));
  if (bytesToFree == null) return sorted;
  final out = <Reclaimable>[];
  var freed = 0;
  for (final r in sorted) {
    if (freed >= bytesToFree) break;
    out.add(r);
    freed += r.bytes;
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------
// Growth over time
// ---------------------------------------------------------------------------------------------------------------------

/// A few days of measurements, so the screen can draw a trend and say when the cap will be reached.
class StorageTrend {
  StorageTrend._();

  static String dayKey(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// [history] with today's value set, keeping the last [keep] days.
  static Map<String, int> record(Map<String, int> history, DateTime now, int bytes, {int keep = 60}) {
    final out = Map<String, int>.from(history)..[dayKey(now)] = bytes;
    final keys = out.keys.toList()..sort();
    for (final k in keys.take(math(keys.length - keep))) {
      out.remove(k);
    }
    return out;
  }

  static int math(int v) => v < 0 ? 0 : v;

  /// The last [days] days ending today; days without a measurement carry the previous value (0 before the first).
  static List<int> lastDays(Map<String, int> history, DateTime now, int days) {
    final out = <int>[];
    final keys = history.keys.toList()..sort();
    var carry = 0;
    for (final k in keys) {
      final d = DateTime.tryParse(k);
      if (d != null && d.isBefore(DateTime(now.year, now.month, now.day - days + 1))) carry = history[k] ?? carry;
    }
    for (var i = days - 1; i >= 0; i--) {
      final day = DateTime(now.year, now.month, now.day - i);
      final v = history[dayKey(day)];
      if (v != null) carry = v;
      out.add(carry);
    }
    return out;
  }

  /// Average growth in bytes per day over the recorded days, or null with fewer than two days.
  static double? bytesPerDay(Map<String, int> history) {
    final keys = history.keys.toList()..sort();
    if (keys.length < 2) return null;
    final first = DateTime.tryParse(keys.first);
    final last = DateTime.tryParse(keys.last);
    if (first == null || last == null) return null;
    final span = last.difference(first).inDays;
    if (span <= 0) return null;
    return ((history[keys.last] ?? 0) - (history[keys.first] ?? 0)) / span;
  }

  /// Days until [cap] is reached at [perDay] growth; 0 when already over; null when not growing or no cap.
  static int? daysUntil(int cap, int used, double? perDay) {
    if (cap <= 0 || perDay == null || perDay <= 0) return null;
    if (used >= cap) return 0;
    return ((cap - used) / perDay).ceil();
  }
}
