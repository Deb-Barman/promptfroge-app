import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/engines/dna_registry.dart';
import '../../domain/models.dart';
import '../../state/vault_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/pf_chrome.dart';

const List<int> _kSwatches = [
  0xFFE8A33D,
  0xFF5B8DEF,
  0xFF9B7FE0,
  0xFF4FAE7A,
  0xFF4FC3D9,
  0xFFE55A5A,
  0xFFD97BD0,
  0xFF7FB3E0,
  0xFFC9A15A,
  0xFFE58A5A,
  0xFF2FB5B0,
  0xFFA3C95B,
];

/// "11 active · 2 yours" for the Settings row.
String dnaSummary() {
  final all = DnaRegistry.all;
  final active = all.where((e) => e.enabled).length;
  final mine = all.where((e) => !e.builtin).length;
  return '$active active${mine > 0 ? ' · $mine of your own' : ''}';
}

/// Opens the editor for the Prompt DNA elements: add, rename, recolour, re-word, reorder, hide, delete.
Future<void> showDnaElementsEditor(BuildContext context) {
  return showPfSheet<void>(context, title: 'Prompt DNA elements', full: true, builder: (_) => const _DnaEditor());
}

class _DnaEditor extends ConsumerWidget {
  const _DnaEditor();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    // Watching the stored list keeps this sheet in step with every change (the registry is refreshed with it).
    final stored = ref.watch(vaultProvider.select((v) => v.data.settings.dnaElements));
    final elements = DnaRegistry.all;
    final vn = ref.read(vaultProvider.notifier);

    List<DnaElement> working() => [for (final e in DnaRegistry.all) e.clone()];
    Future<void> save(List<DnaElement> list) => vn.updateSettings(ref.read(vaultProvider).data.settings.clone()..dnaElements = list);

    Future<void> edit(DnaElement? existing) async {
      final result = await showPfSheet<DnaElement>(
        context,
        title: existing == null ? 'New DNA element' : 'Edit ${existing.label}',
        full: true,
        builder: (ctx) => _ElementForm(existing: existing, takenLabels: {for (final e in DnaRegistry.all) if (e.id != existing?.id) e.label.trim().toLowerCase()}),
      );
      if (result == null) return;
      final list = working();
      final i = list.indexWhere((e) => e.id == result.id);
      if (i >= 0) {
        list[i] = result;
      } else {
        list.add(result);
      }
      await save(list);
    }

    Future<void> toggle(DnaElement e, bool on) async {
      final list = working();
      final i = list.indexWhere((x) => x.id == e.id);
      if (i < 0) return;
      list[i].enabled = on;
      await save(list);
    }

    Future<void> delete(DnaElement e) async {
      final ok = await confirmDialog(context, title: 'Delete “${e.label}”?', message: 'The element disappears from the DNA strip and the + chips. Prompts that already use it keep their text.', confirmLabel: 'Delete', destructive: true);
      if (!ok) return;
      await save(working()..removeWhere((x) => x.id == e.id));
    }

    Future<void> resetOne(DnaElement e) async {
      final base = DnaRegistry.defaults().firstWhere((d) => d.id == e.id);
      final list = working();
      final i = list.indexWhere((x) => x.id == e.id);
      if (i < 0) return;
      base.enabled = e.enabled;
      list[i] = base;
      await save(list);
    }

    Future<void> resetAll() async {
      final ok = await confirmDialog(context, title: 'Reset to the built-in elements?', message: 'Your own elements are removed and the eleven built-in ones return in their original order, names and colours.', confirmLabel: 'Reset', destructive: true);
      if (!ok) return;
      await vn.updateSettings(ref.read(vaultProvider).data.settings.clone()..dnaElements = null);
    }

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: Text(
          'These elements make up the DNA strip and the + chips above the editor. Drag to reorder, switch off what you never use, or add elements of your own.',
          style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary),
        ),
      ),
      Flexible(
        child: ReorderableListView.builder(
          shrinkWrap: true,
          buildDefaultDragHandles: false,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          itemCount: elements.length,
          onReorder: (from, to) async {
            if (to > from) to -= 1;
            final list = working();
            final moved = list.removeAt(from);
            list.insert(to, moved);
            await save(list);
          },
          itemBuilder: (context, i) {
            final e = elements[i];
            final def = e.builtin ? DnaRegistry.defaults().where((d) => d.id == e.id).firstOrNull : null;
            final modified = def != null && (def.label != e.label || def.color != e.color || e.seed.isNotEmpty || e.keywords.isNotEmpty);
            return Container(
              key: ValueKey(e.id),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.borderSubtle)),
              child: Row(children: [
                ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.fromLTRB(12, 14, 8, 14), child: Icon(Icons.drag_indicator, size: 20, color: p.textTertiary))),
                Container(width: 12, height: 12, decoration: BoxDecoration(color: pfColor(e.color).withValues(alpha: e.enabled ? 1 : 0.35), borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => edit(e),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: e.enabled ? p.text : p.textTertiary)),
                        const SizedBox(height: 2),
                        Text(
                          e.builtin ? (modified ? 'Built-in · customised' : 'Built-in') : (e.keywords.isEmpty ? 'Your own · matched by its heading' : 'Your own · ${e.keywords.take(3).join(', ')}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: p.textTertiary),
                        ),
                      ]),
                    ),
                  ),
                ),
                Switch(value: e.enabled, onChanged: (v) => toggle(e, v)),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: Icon(Icons.more_vert, size: 20, color: p.textTertiary),
                  onSelected: (v) {
                    if (v == 'edit') edit(e);
                    if (v == 'reset') resetOne(e);
                    if (v == 'delete') delete(e);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (e.builtin && modified) const PopupMenuItem(value: 'reset', child: Text('Restore original')),
                    if (!e.builtin) PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: p.red))),
                  ],
                ),
              ]),
            );
          },
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
        child: Row(children: [
          PfBtn(label: 'Add element', icon: Icons.add, primary: true, onPressed: () => edit(null)),
          const SizedBox(width: 8),
          PfBtn(label: 'Reset', icon: Icons.restart_alt, onPressed: stored == null ? null : resetAll),
        ]),
      ),
    ]);
  }
}

class _ElementForm extends StatefulWidget {
  final DnaElement? existing;
  final Set<String> takenLabels;
  const _ElementForm({required this.existing, required this.takenLabels});

  @override
  State<_ElementForm> createState() => _ElementFormState();
}

class _ElementFormState extends State<_ElementForm> {
  late final TextEditingController _label = TextEditingController(text: widget.existing?.label ?? '');
  late final TextEditingController _keywords = TextEditingController(text: widget.existing?.keywords.join(', ') ?? '');
  late final TextEditingController _seed = TextEditingController(text: widget.existing?.seed ?? '');
  late int _color = widget.existing?.color ?? _kSwatches[2];
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _keywords.dispose();
    _seed.dispose();
    super.dispose();
  }

  void _save() {
    final label = _label.text.trim();
    if (label.isEmpty) {
      setState(() => _error = 'Give the element a name.');
      return;
    }
    if (widget.takenLabels.contains(label.toLowerCase())) {
      setState(() => _error = 'There is already an element called “$label”.');
      return;
    }
    final ex = widget.existing;
    final words = _keywords.text.split(RegExp(r'[,\n]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
    Navigator.pop(
      context,
      DnaElement(
        id: ex?.id ?? DnaRegistry.newId(),
        label: label,
        color: _color,
        seed: _seed.text,
        keywords: words,
        enabled: ex?.enabled ?? true,
        builtin: ex?.builtin ?? false,
      ),
    );
  }

  Widget _label2(PfPalette p, String t, String hint) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.textSecondary)),
          if (hint.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint, style: TextStyle(fontSize: 11.5, height: 1.4, color: p.textTertiary))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label2(p, 'Name', ''),
            TextField(controller: _label, textCapitalization: TextCapitalization.words, decoration: InputDecoration(hintText: 'e.g. Tone of voice', errorText: _error), onChanged: (_) => setState(() => _error = null)),
            _label2(p, 'Colour', ''),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final c in _kSwatches)
                GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: pfColor(c), borderRadius: BorderRadius.circular(10), border: Border.all(color: _color == c ? p.text : Colors.transparent, width: 2.5)),
                    child: _color == c ? const Icon(Icons.check, size: 18, color: Color(0xFF111111)) : null,
                  ),
                ),
            ]),
            _label2(p, 'Detect it by these words', 'Comma separated. The DNA strip lights up when any of them (or a “Name:” heading) appears in the prompt.'),
            TextField(controller: _keywords, minLines: 1, maxLines: 3, decoration: const InputDecoration(hintText: 'e.g. friendly, formal tone, voice')),
            _label2(p, 'Starter text', 'What the + chip inserts. Leave empty for the name followed by a colon.'),
            TextField(controller: _seed, minLines: 2, maxLines: 6, decoration: InputDecoration(hintText: '${_label.text.trim().isEmpty ? 'Name' : _label.text.trim()}:\n- ')),
          ]),
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
        child: Row(children: [
          PfBtn(label: 'Save', icon: Icons.check, primary: true, onPressed: _save),
          const SizedBox(width: 8),
          PfBtn(label: 'Cancel', onPressed: () => Navigator.pop(context)),
        ]),
      ),
    ]);
  }
}
