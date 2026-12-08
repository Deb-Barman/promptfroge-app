import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/customize.dart';
import '../theme/app_theme.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';
import '../widgets/pf_chrome.dart';
import 'customize_parts.dart';

/// Ready-made chips the user can add with one tap (text to insert at the cursor).
const List<QuickChip> kChipIdeas = [
  QuickChip(id: 'idea_concise', label: 'Be concise', text: 'Answer in at most three sentences.\n'),
  QuickChip(id: 'idea_steps', label: 'Step by step', text: 'Think through this step by step before you answer.\n'),
  QuickChip(id: 'idea_json', label: 'Reply as JSON', text: 'Reply only with valid JSON. No extra text.\n'),
  QuickChip(id: 'idea_eli12', label: 'Explain simply', text: 'Explain it so a 12-year-old could follow.\n'),
  QuickChip(id: 'idea_ask', label: 'Ask me first', text: 'If anything is unclear, ask me questions before you start.\n'),
  QuickChip(id: 'idea_cite', label: 'Cite sources', text: 'Cite a source for every factual claim.\n'),
  QuickChip(id: 'idea_table', label: 'Use a table', text: 'Present the answer as a table.\n'),
  QuickChip(id: 'idea_noapology', label: 'No filler', text: 'No introduction, no apologies, no closing remarks. Just the answer.\n'),
];

/// Add, edit, recolour, reorder and delete the text chips that sit at the end of the editor's quick tools row.
Future<void> showQuickChipsEditor(BuildContext context) {
  return showPfSheet<void>(context, title: 'My quick chips', full: true, builder: (_) => const _ChipsSheet());
}

class _ChipsSheet extends ConsumerWidget {
  const _ChipsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pf;
    final c = ref.watch(customizeProvider);
    final n = ref.read(customizeProvider.notifier);

    Future<void> edit(QuickChip? existing) async {
      final result = await showPfSheet<QuickChip>(context, title: existing == null ? 'New chip' : 'Edit chip', full: true, builder: (_) => _ChipForm(existing: existing));
      if (result == null) return;
      final cur = ref.read(customizeProvider);
      final list = [...cur.chips];
      final i = list.indexWhere((x) => x.id == result.id);
      if (i >= 0) {
        list[i] = result;
      } else {
        list.add(result);
      }
      n.set(cur.copyWith(chips: list));
    }

    final unused = [for (final i in kChipIdeas) if (!c.chips.any((x) => x.label.toLowerCase() == i.label.toLowerCase())) i];

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: Text('A chip inserts its text at the cursor with one tap. Use them for phrases, role lines or formats you type again and again. Long-press a chip in the editor to edit it.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary)),
      ),
      Flexible(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), children: [
          if (c.chips.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12), child: Text('No chips yet. Add your own below, or tap an idea.', style: TextStyle(color: p.textTertiary)))
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: c.chips.length,
              onReorder: (from, to) {
                if (to > from) to -= 1;
                final cur = ref.read(customizeProvider);
                final list = [...cur.chips];
                list.insert(to, list.removeAt(from));
                n.set(cur.copyWith(chips: list));
              },
              itemBuilder: (context, i) {
                final chip = c.chips[i];
                final col = chip.color == 0 ? p.textSecondary : Color(chip.color);
                return Container(
                  key: ValueKey(chip.id),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(PfShape.r(12)), border: Border.all(color: p.borderSubtle)),
                  child: Row(children: [
                    ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.fromLTRB(12, 14, 8, 14), child: Icon(Icons.drag_indicator, size: 20, color: p.textTertiary))),
                    Container(width: 12, height: 12, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(4))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () => edit(chip),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(chip.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                            const SizedBox(height: 2),
                            Text(chip.text.replaceAll('\n', ' ⏎ '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                          ]),
                        ),
                      ),
                    ),
                    IconButton(tooltip: 'Edit', icon: Icon(Icons.edit_outlined, size: 19, color: p.textSecondary), onPressed: () => edit(chip)),
                    IconButton(
                      tooltip: 'Delete',
                      icon: Icon(Icons.delete_outline, size: 20, color: p.red),
                      onPressed: () async {
                        final ok = await confirmDialog(context, title: 'Delete “${chip.label}”?', message: 'The chip is removed from the editor.', confirmLabel: 'Delete', destructive: true);
                        if (!ok) return;
                        final cur = ref.read(customizeProvider);
                        n.set(cur.copyWith(chips: [for (final x in cur.chips) if (x.id != chip.id) x]));
                      },
                    ),
                  ]),
                );
              },
            ),
          if (unused.isNotEmpty) ...[
            const CzLabel('Ideas', hint: 'Tap to add one to your chips.'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final i in unused)
                PfChip(
                  label: i.label,
                  icon: Icons.add,
                  color: p.amber,
                  onTap: () {
                    final cur = ref.read(customizeProvider);
                    n.set(cur.copyWith(chips: [...cur.chips, QuickChip(id: DateTime.now().microsecondsSinceEpoch.toString(), label: i.label, text: i.text)]));
                  },
                ),
            ]),
          ],
        ]),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borderSubtle))),
        child: Row(children: [PfBtn(label: 'Add chip', icon: Icons.add, primary: true, onPressed: () => edit(null))]),
      ),
    ]);
  }
}

class _ChipForm extends StatefulWidget {
  final QuickChip? existing;
  const _ChipForm({required this.existing});

  @override
  State<_ChipForm> createState() => _ChipFormState();
}

class _ChipFormState extends State<_ChipForm> {
  late final TextEditingController _label = TextEditingController(text: widget.existing?.label ?? '');
  late final TextEditingController _text = TextEditingController(text: widget.existing?.text ?? '');
  late int _color = widget.existing?.color ?? 0;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final label = _label.text.trim();
    if (label.isEmpty) {
      setState(() => _error = 'Give the chip a short name.');
      return;
    }
    if (_text.text.isEmpty) {
      setState(() => _error = 'Add the text it should insert.');
      return;
    }
    Navigator.pop(context, QuickChip(id: widget.existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(), label: label, text: _text.text, color: _color));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CzLabel('Name on the chip'),
            TextField(controller: _label, maxLength: 24, decoration: const InputDecoration(hintText: 'e.g. Be concise', counterText: ''), onChanged: (_) => setState(() => _error = null)),
            const CzLabel('Colour', hint: 'Optional. Any colour, or leave it plain.'),
            Row(children: [
              Expanded(child: PfColorChoice(value: _color == 0 ? p.textSecondary.toARGB32() : _color, onChanged: (v) => setState(() => _color = v))),
              if (_color != 0) TextButton(onPressed: () => setState(() => _color = 0), child: const Text('Plain')),
            ]),
            const CzLabel('Text to insert', hint: 'Line breaks are kept. It is inserted where your cursor is.'),
            TextField(controller: _text, minLines: 4, maxLines: 10, decoration: InputDecoration(hintText: 'Answer in at most three sentences.', errorText: _error), onChanged: (_) => setState(() => _error = null)),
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
