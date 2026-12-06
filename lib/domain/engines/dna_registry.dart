import '../../core/constants.dart';
import '../models.dart';

/// The Prompt DNA elements currently in use: the built-in eleven, as the user has renamed, recoloured, reordered,
/// hidden or extended them in Settings. It is a plain static holder, refreshed by the vault whenever its settings
/// change, so engines and widgets can read it without being handed the settings.
class DnaRegistry {
  DnaRegistry._();

  static List<DnaElement> _all = defaults();
  static List<DnaElement>? _source;

  /// Counts every real change, so caches built from the elements know when to rebuild.
  static int version = 0;

  /// The built-in elements, in their original order.
  static List<DnaElement> defaults() => [for (final b in kBlockTypes) DnaElement(id: b.id, label: b.label, color: b.color, builtin: true)];

  /// Every element, including hidden ones (what the Settings editor lists).
  static List<DnaElement> get all => _all;

  /// Elements that are switched on (what the editor chips and the DNA strip use).
  static List<DnaElement> get active => [for (final e in _all) if (e.enabled) e];

  /// [active] as [BlockType]s, for the widgets that still speak in block types.
  static List<BlockType> get activeBlockTypes => [for (final e in active) BlockType(e.id, e.label, e.color, _hint(e))];

  static String _hint(DnaElement e) {
    for (final b in kBlockTypes) {
      if (b.id == e.id) return b.placeholder;
    }
    return e.seed.isNotEmpty ? e.seed.replaceAll('\n', ' ') : 'Your own element';
  }

  /// Points the registry at the user's list (null or empty = the built-in eleven). Does nothing when it is the very
  /// same list as last time, so it is cheap to call on every state change.
  static void apply(List<DnaElement>? custom) {
    if (identical(custom, _source)) return;
    _source = custom;
    if (custom == null || custom.isEmpty) {
      _all = defaults();
    } else {
      // Built-in elements that are missing (older vaults, or removed by hand) come back at the end, switched on.
      final list = [for (final e in custom) e.clone()];
      final ids = {for (final e in list) e.id};
      for (final d in defaults()) {
        if (!ids.contains(d.id)) list.add(d);
      }
      _all = list;
    }
    version++;
  }

  /// The text the "+ Label" chip inserts.
  static String seedFor(DnaElement e) {
    if (e.seed.trim().isNotEmpty) return e.seed;
    switch (e.id) {
      case 'constraints':
        return '${e.label}:\n- ';
      case 'examples':
        return '${e.label}:\nInput: \nOutput: ';
      case 'edgecases':
        return '${e.label}:\n- ';
      case 'instructions':
        return '${e.label}:\n1. ';
      default:
        return '${e.label}:\n';
    }
  }

  /// A fresh id for a user-made element.
  static String newId() => 'custom_dna_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
}
