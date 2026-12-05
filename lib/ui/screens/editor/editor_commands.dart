import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// One action in the editor's command palette.
class EditorCommand {
  final String group;
  final String label;
  final String hint;
  final IconData icon;
  final VoidCallback? run;

  /// Optional state shown on the right ("On" / "Off", a value).
  final String? state;
  const EditorCommand({required this.group, required this.label, required this.icon, required this.run, this.hint = '', this.state});
}

/// Every editor action in one searchable list: type a few letters ("ver", "wrap", "compare") and tap.
Future<void> showEditorCommands(BuildContext context, List<EditorCommand> commands) {
  return showPfSheet<void>(context, title: 'Commands', full: true, builder: (ctx) => _Palette(commands: commands));
}

class _Palette extends StatefulWidget {
  final List<EditorCommand> commands;
  const _Palette({required this.commands});

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final TextEditingController _ctl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  bool _match(EditorCommand c) {
    final words = _q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final hay = '${c.label} ${c.hint} ${c.group}'.toLowerCase();
    return words.every(hay.contains);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final list = widget.commands.where(_match).toList();
    final rows = <Object>[];
    String? last;
    for (final c in list) {
      if (c.group != last) {
        rows.add(c.group);
        last = c.group;
      }
      rows.add(c);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: SearchField(controller: _ctl, hint: 'Type a command…', onChanged: (v) => setState(() => _q = v)),
      ),
      Flexible(
        child: list.isEmpty
            ? Padding(padding: const EdgeInsets.all(28), child: Text('No command matches “${_q.trim()}”.', style: TextStyle(color: p.textTertiary)))
            : ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 20),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  if (r is String) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                      child: Text(r.toUpperCase(), style: TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.w800, color: p.textTertiary)),
                    );
                  }
                  final c = r as EditorCommand;
                  final on = c.run != null;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: !on
                        ? null
                        : () {
                            Navigator.pop(context);
                            c.run!();
                          },
                    child: Opacity(
                      opacity: on ? 1 : 0.4,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                        child: Row(children: [
                          Container(width: 34, height: 34, decoration: BoxDecoration(color: p.surface3, borderRadius: BorderRadius.circular(10)), child: Icon(c.icon, size: 18, color: p.textSecondary)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(c.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                              if (c.hint.isNotEmpty) Text(c.hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.textTertiary)),
                            ]),
                          ),
                          if (c.state != null) Text(c.state!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.amber)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}
