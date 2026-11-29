import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart' show ModelSpec;
import '../../domain/engines/token_estimator.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'model_manager.dart' show showAddModelDialog;

String _ctxLabel(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(n % 1000000 == 0 ? 0 : 1)}M';
  if (n >= 1000) return '${(n / 1000).round()}K';
  return '$n';
}

String _priceLabel(ModelSpec m) {
  String f(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  if (m.priceIn == 0 && m.priceOut == 0) return 'no price set';
  return '\$${f(m.priceIn)} / \$${f(m.priceOut)} per 1M';
}

/// Opens the model picker as a bottom sheet: models grouped by vendor (Claude, GPT, Gemini, Llama …) with
/// counts, search, context window and price, so the model can be changed right from the editor.
Future<void> showModelPicker(BuildContext context) {
  return showPfSheet<void>(context, title: 'Choose a model', full: true, builder: (ctx) => const _ModelPickerSheet());
}

/// The small "Claude Sonnet 5 ⌄" button that opens [showModelPicker].
class ModelChipButton extends ConsumerWidget {
  final bool expandLabel;
  const ModelChipButton({super.key, this.expandLabel = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final s = ref.watch(vaultProvider.select((v) => v.data.settings));
    final label = TokenEstimator.getModel(s.selectedModel, s.customModels).label;
    return Material(
      color: p.surface2,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => showModelPicker(context),
        child: Container(
          height: 40,
          padding: const EdgeInsets.only(left: 14, right: 8),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: p.border)),
          child: Row(mainAxisSize: expandLabel ? MainAxisSize.max : MainAxisSize.min, children: [
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text))),
            const SizedBox(width: 6),
            Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: p.textTertiary),
          ]),
        ),
      ),
    );
  }
}

class _ModelPickerSheet extends ConsumerStatefulWidget {
  const _ModelPickerSheet();

  @override
  ConsumerState<_ModelPickerSheet> createState() => _ModelPickerSheetState();
}

class _ModelPickerSheetState extends ConsumerState<_ModelPickerSheet> {
  final _q = TextEditingController();
  final Set<String> _open = {};
  bool _seeded = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Color _groupColor(PfPalette p, String group) {
    final colors = [p.amber, p.blue, p.green, p.violet, p.red, const Color(0xFF4FC3D9)];
    var h = 0;
    for (final c in group.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return colors[h % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final vn = ref.read(vaultProvider.notifier);
    final s = ref.watch(vaultProvider.select((v) => v.data.settings));
    final customIds = {for (final m in s.customModels) m.id};
    final models = [
      for (final m in TokenEstimator.allModels(s.customModels))
        if (!s.hideBuiltinModels || customIds.contains(m.id) || m.id == s.selectedModel) m,
    ];
    final q = _q.text.trim().toLowerCase();
    final map = <String, List<ModelSpec>>{};
    for (final m in models) {
      if (q.isNotEmpty && !('${m.label} ${m.vendor} ${m.group} ${m.id}'.toLowerCase().contains(q))) continue;
      map.putIfAbsent(m.group, () => []).add(m);
    }
    final groupNames = map.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (!_seeded) {
      _seeded = true;
      for (final e in map.entries) {
        if (e.value.any((m) => m.id == s.selectedModel)) _open.add(e.key);
      }
    }
    final searching = q.isNotEmpty;

    Future<void> choose(ModelSpec m) async {
      await vn.updateSettings(s.clone()..selectedModel = m.id);
      if (context.mounted) Navigator.pop(context);
    }

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: SearchField(controller: _q, hint: 'Search ${models.length} models…', onChanged: (_) => setState(() {})),
      ),
      Flexible(
        child: groupNames.isEmpty
            ? const Padding(padding: EdgeInsets.all(28), child: Text('No model matches that search.'))
            : ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), children: [
                for (final g in groupNames)
                  Builder(builder: (context) {
                    final list = map[g]!;
                    final expanded = searching || _open.contains(g);
                    final color = _groupColor(p, g);
                    final hasSelected = list.any((m) => m.id == s.selectedModel);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: hasSelected ? color.withValues(alpha: 0.7) : p.border)),
                        clipBehavior: Clip.antiAlias,
                        child: Column(children: [
                          InkWell(
                            onTap: searching ? null : () => setState(() => expanded ? _open.remove(g) : _open.add(g)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                              child: Row(children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(9)),
                                  child: Text(g.isEmpty ? '?' : g[0].toUpperCase(), style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 14)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: Text(g, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                                Text('${list.length}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textTertiary)),
                                const SizedBox(width: 6),
                                AnimatedRotation(turns: expanded ? 0.25 : 0, duration: const Duration(milliseconds: 160), child: Icon(Icons.chevron_right, color: p.textTertiary)),
                              ]),
                            ),
                          ),
                          if (expanded)
                            Container(
                              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
                              child: Column(children: [
                                for (final m in list)
                                  InkWell(
                                    onTap: () => choose(m),
                                    child: Container(
                                      color: m.id == s.selectedModel ? color.withValues(alpha: 0.10) : null,
                                      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                                      child: Row(children: [
                                        Expanded(
                                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                            Text(m.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: m.id == s.selectedModel ? FontWeight.w700 : FontWeight.w500)),
                                            const SizedBox(height: 2),
                                            Text('${_ctxLabel(m.contextWindow)} context · ${_priceLabel(m)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                                          ]),
                                        ),
                                        if (customIds.contains(m.id)) Padding(padding: const EdgeInsets.only(right: 8), child: Text('custom', style: TextStyle(fontSize: 10.5, color: p.textTertiary, fontWeight: FontWeight.w700))),
                                        if (m.id == s.selectedModel) Icon(Icons.check_circle, size: 20, color: color),
                                      ]),
                                    ),
                                  ),
                              ]),
                            ),
                        ]),
                      ),
                    );
                  }),
              ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: Row(children: [
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.add, size: 18), label: const Text('Add model'), onPressed: () => showAddModelDialog(context, ref))),
        ]),
      ),
    ]);
  }
}
