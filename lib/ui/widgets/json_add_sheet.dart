import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'common.dart';

/// The "New Prompt" style add flow, reusable for any kind of item: **Fill in manually**, **Paste JSON** or
/// **Upload a JSON file**. [manual] is the item's own form (it saves and closes the sheet itself);
/// [onImport] receives the JSON text and returns the message to show (for example "Imported 3 chains").
/// Throw from [onImport] to show an error under the box.
Future<void> showJsonAddSheet(
  BuildContext context, {
  required String title,
  required Widget manual,
  required String exampleJson,
  required Future<String> Function(String raw) onImport,
  String manualLabel = 'Fill in\nmanually',
}) {
  final outer = context;
  return showPfSheet<void>(
    context,
    title: title,
    full: true,
    builder: (ctx) => _JsonAddBody(manual: manual, exampleJson: exampleJson, onImport: onImport, outer: outer, manualLabel: manualLabel),
  );
}

class _JsonAddBody extends StatefulWidget {
  final Widget manual;
  final String exampleJson;
  final Future<String> Function(String raw) onImport;
  final BuildContext outer;
  final String manualLabel;
  const _JsonAddBody({required this.manual, required this.exampleJson, required this.onImport, required this.outer, required this.manualLabel});

  @override
  State<_JsonAddBody> createState() => _JsonAddBodyState();
}

class _JsonAddBodyState extends State<_JsonAddBody> {
  int _tab = 0;
  final _paste = TextEditingController();
  String? _fileName;
  String? _fileText;
  bool _showExample = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  Future<void> _import(String raw) async {
    if (raw.trim().isEmpty) {
      setState(() => _error = 'Nothing to import yet.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final msg = await widget.onImport(raw);
      if (!mounted) return;
      Navigator.of(context).pop();
      if (widget.outer.mounted) toast(widget.outer, msg);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['json'], withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final text = f.bytes != null ? utf8.decode(f.bytes!, allowMalformed: true) : (f.path != null ? await File(f.path!).readAsString() : '');
    if (!mounted) return;
    setState(() {
      _fileName = f.name;
      _fileText = text;
      _error = null;
    });
  }

  Future<void> _pasteFromClipboard() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text == null || text.trim().isEmpty) {
      if (mounted) toast(context, 'The clipboard is empty.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _paste.text = text;
      _error = null;
    });
  }

  Widget _tabBtn(PfPalette p, int i, String label) {
    final on = _tab == i;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() {
          _tab = i;
          _error = null;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? p.amber : Colors.transparent, width: 2))),
          child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.25, color: on ? p.amber : p.textTertiary)),
        ),
      ),
    );
  }

  Widget _example(PfPalette p) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 12),
        InkWell(
          onTap: () => setState(() => _showExample = !_showExample),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('${_showExample ? '▾' : '▸'} Example JSON format', style: TextStyle(fontSize: 13, color: p.textTertiary))),
        ),
        if (_showExample)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.borderSubtle)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(widget.exampleJson, style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 12, height: 1.45, color: p.textSecondary))),
              IconButton(visualDensity: VisualDensity.compact, tooltip: 'Copy example', icon: Icon(Icons.copy, size: 16, color: p.textTertiary), onPressed: () => copyToClipboard(context, widget.exampleJson, message: 'Example copied')),
            ]),
          ),
      ]);

  Widget _error_(PfPalette p) => _error == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: p.red, fontSize: 12.5)));

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final Widget content;
    if (_tab == 0) {
      content = widget.manual;
    } else if (_tab == 1) {
      content = ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 14, 20, 20), children: [
        Row(children: [
          Expanded(child: Text('Paste JSON', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textSecondary))),
          TextButton.icon(icon: const Icon(Icons.content_paste, size: 16), label: const Text('Paste'), onPressed: _pasteFromClipboard),
        ]),
        TextField(
          controller: _paste,
          minLines: 8,
          maxLines: 12,
          autocorrect: false,
          enableSuggestions: false,
          style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 13),
          decoration: const InputDecoration(hintText: 'Paste a JSON object or array here…'),
        ),
        _example(p),
        _error_(p),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy ? null : () => _import(_paste.text), child: Text(_busy ? 'Importing…' : 'Import')),
      ]);
    } else {
      content = ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 14, 20, 20), children: [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Upload a .json file', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textSecondary))),
        InkWell(
          onTap: _pickFile,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: p.border)),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: p.surface3, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.border)),
                child: const Text('Choose File', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(_fileName ?? 'No file chosen', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: _fileName == null ? p.textTertiary : p.text))),
            ]),
          ),
        ),
        _example(p),
        _error_(p),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy || _fileText == null ? null : () => _import(_fileText!), child: Text(_busy ? 'Importing…' : 'Import')),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(children: [_tabBtn(p, 0, widget.manualLabel), _tabBtn(p, 1, 'Paste\nJSON'), _tabBtn(p, 2, 'Upload JSON\nfile')]),
      ),
      Divider(height: 1, color: p.borderSubtle),
      Flexible(child: content),
    ]);
  }
}
