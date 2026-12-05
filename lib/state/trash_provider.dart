import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/vault/vault_repository.dart' show TrashItem;
import 'vault_notifier.dart';

/// Everything currently in the Trash, newest first.
///
/// It reloads by itself whenever the vault changes (something was deleted or restored), and it only lives while a
/// screen watches it (the Trash page, or the drawer while it is open). Actions that change the Trash without
/// touching the vault (delete forever, empty, auto-clean) call `ref.invalidate(trashListProvider)`.
final trashListProvider = FutureProvider.autoDispose<List<TrashItem>>((ref) async {
  ref.watch(vaultProvider.select((v) => v.revision));
  if (!ref.read(vaultProvider).isReady) return const <TrashItem>[];
  return ref.read(vaultProvider.notifier).trashItems();
});
