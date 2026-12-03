import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'pf_dialog.dart';

/// Returned by [showPfColorPicker] when the user taps "Reset" (go back to the default colour).
const int kPfColorReset = 0;

/// Quick colours shown next to the "any colour" button.
const List<int> kPfQuickColors = [0xFF9B7FE0, 0xFF5B8DEF, 0xFF4FAE7A, 0xFFE8A33D, 0xFFE55A5A, 0xFF4FC3D9, 0xFFE879B9, 0xFF94A3B8];

/// A wider set of ready-made colours inside the full picker.
const List<int> kPfSwatches = [
  0xFFEF4444, 0xFFF97316, 0xFFF59E0B, 0xFFEAB308, 0xFF84CC16, 0xFF22C55E, 0xFF10B981, 0xFF14B8A6, 0xFF06B6D4, 0xFF0EA5E9,
  0xFF3B82F6, 0xFF6366F1, 0xFF8B5CF6, 0xFFA855F7, 0xFFD946EF, 0xFFEC4899, 0xFFF43F5E, 0xFF78716C, 0xFF64748B, 0xFFE5E7EB,
];

/// "#RRGGBB" for an ARGB int.
String pfHex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Parses "#RRGGBB", "RRGGBB" or "#RGB" into an opaque ARGB int, or null when it is not a colour.
int? pfParseHex(String input) {
  var s = input.trim();
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
  if (s.length != 6) return null;
  final v = int.tryParse(s, radix: 16);
  if (v == null) return null;
  return 0xFF000000 | v;
}

/// Opens the full colour picker. Returns the chosen ARGB colour, [kPfColorReset] when "Reset" was tapped (only offered
/// when [allowReset] is true), or null when cancelled.
Future<int?> showPfColorPicker(BuildContext context, {int? initial, String title = 'Choose a colour', bool allowReset = false}) {
  return showPfBoxDialog<int>(
    context,
    title: title,
    maxWidth: 420,
    child: _PickerBody(initial: initial ?? 0xFF5B8DEF, allowReset: allowReset),
  );
}

/// A small round colour button (for example next to a block name). Tap to change it.
class PfColorDot extends StatelessWidget {
  final int color;
  final VoidCallback? onTap;
  final double size;
  final String tooltip;
  const PfColorDot({super.key, required this.color, this.onTap, this.size = 22, this.tooltip = 'Change colour'});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: Color(color), shape: BoxShape.circle, border: Border.all(color: p.text.withValues(alpha: 0.35), width: 1.5)),
          ),
        ),
      ),
    );
  }
}

/// Quick swatches plus an "any colour" button that opens the full picker, so the choice is never limited to a few colours.
class PfColorChoice extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  final List<int> quick;
  const PfColorChoice({super.key, required this.value, required this.onChanged, this.quick = kPfQuickColors});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final custom = !quick.contains(value);

    Widget ring({required bool on, required Widget child}) => Container(
          width: 34,
          height: 34,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? p.text : Colors.transparent, width: 2)),
          child: child,
        );

    return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (final c in quick)
        GestureDetector(
          onTap: () => onChanged(c),
          child: ring(on: c == value, child: DecoratedBox(decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle))),
        ),
      GestureDetector(
        onTap: () async {
          final v = await showPfColorPicker(context, initial: value);
          if (v != null && v != kPfColorReset) onChanged(v);
        },
        child: ring(
          on: custom,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: custom ? Color(value) : null,
              gradient: custom ? null : const SweepGradient(colors: [Color(0xFFFF0000), Color(0xFFFFFF00), Color(0xFF00FF00), Color(0xFF00FFFF), Color(0xFF0000FF), Color(0xFFFF00FF), Color(0xFFFF0000)]),
            ),
            child: Icon(custom ? Icons.edit : Icons.add, size: 14, color: Colors.white),
          ),
        ),
      ),
    ]);
  }
}

class _PickerBody extends StatefulWidget {
  final int initial;
  final bool allowReset;
  const _PickerBody({required this.initial, required this.allowReset});

  @override
  State<_PickerBody> createState() => _PickerBodyState();
}

class _PickerBodyState extends State<_PickerBody> {
  late HSVColor _hsv = HSVColor.fromColor(Color(widget.initial));
  final TextEditingController _hex = TextEditingController();
  bool _hexBad = false;

  @override
  void initState() {
    super.initState();
    _hex.text = pfHex(_argb);
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  int get _argb => _hsv.toColor().toARGB32();

  void _set(HSVColor v) {
    setState(() {
      _hsv = v;
      _hexBad = false;
      _hex.text = pfHex(_argb);
    });
  }

  void _fromHex(String text) {
    final v = pfParseHex(text);
    setState(() {
      if (v != null) {
        _hsv = HSVColor.fromColor(Color(v));
        _hexBad = false;
      } else {
        _hexBad = text.trim().isNotEmpty;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final color = _hsv.toColor();
    return PfFormBody(
      primaryLabel: 'Use colour',
      onPrimary: _hexBad ? null : () => Navigator.of(context).pop(_argb),
      leading: widget.allowReset ? TextButton(onPressed: () => Navigator.of(context).pop(kPfColorReset), child: const Text('Reset')) : null,
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth;
          const h = 170.0;
          void pick(Offset o) => _set(_hsv.withSaturation((o.dx / w).clamp(0.0, 1.0).toDouble()).withValue((1 - o.dy / h).clamp(0.0, 1.0).toDouble()));
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (d) => pick(d.localPosition),
            onPanUpdate: (d) => pick(d.localPosition),
            child: CustomPaint(size: Size(w, h), painter: _SvPainter(_hsv)),
          );
        }),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth;
          void pick(Offset o) => _set(_hsv.withHue((o.dx / w * 360).clamp(0.0, 359.9).toDouble()));
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (d) => pick(d.localPosition),
            onPanUpdate: (d) => pick(d.localPosition),
            child: CustomPaint(size: Size(w, 26), painter: _HuePainter(_hsv.hue)),
          );
        }),
        const SizedBox(height: 14),
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.border)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _hex,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              onChanged: _fromHex,
              decoration: InputDecoration(hintText: '#RRGGBB', errorText: _hexBad ? 'Use a colour like #5B8DEF' : null),
            ),
          ),
        ]),
        const PfFieldLabel('Ready-made colours'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in kPfSwatches)
            GestureDetector(
              onTap: () => _set(HSVColor.fromColor(Color(c))),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: c == _argb ? p.text : p.border, width: c == _argb ? 2.5 : 1)),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _SvPainter extends CustomPainter {
  final HSVColor hsv;
  const _SvPainter(this.hsv);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(10)));
    canvas.drawRect(rect, Paint()..shader = LinearGradient(colors: [Colors.white, HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor()]).createShader(rect));
    canvas.drawRect(
      rect,
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xFF000000)]).createShader(rect),
    );
    canvas.restore();
    final c = Offset(hsv.saturation * size.width, (1 - hsv.value) * size.height);
    canvas.drawCircle(c, 10.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x99000000));
    canvas.drawCircle(c, 9, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white);
  }

  @override
  bool shouldRepaint(_SvPainter old) => old.hsv != hsv;
}

class _HuePainter extends CustomPainter {
  final double hue;
  const _HuePainter(this.hue);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(13));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFF0000), Color(0xFFFFFF00), Color(0xFF00FF00), Color(0xFF00FFFF), Color(0xFF0000FF), Color(0xFFFF00FF), Color(0xFFFF0000)],
        ).createShader(rect),
    );
    final x = (hue / 360 * size.width).clamp(0.0, size.width).toDouble();
    final c = Offset(x, size.height / 2);
    canvas.drawCircle(c, 12.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x99000000));
    canvas.drawCircle(c, 11, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white);
  }

  @override
  bool shouldRepaint(_HuePainter old) => old.hue != hue;
}
