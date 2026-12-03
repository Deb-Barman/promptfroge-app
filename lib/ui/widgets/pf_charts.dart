import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'common.dart';

/// A number that counts up to [value] when it first appears and whenever it changes.
class PfCountUp extends StatelessWidget {
  final num value;
  final TextStyle style;
  final String suffix;
  final int decimals;
  const PfCountUp({super.key, required this.value, required this.style, this.suffix = '', this.decimals = 0});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 750),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final text = decimals == 0 ? _grouped(v.round()) : v.toStringAsFixed(decimals);
        return Text('$text$suffix', style: style);
      },
    );
  }

  static String _grouped(int n) {
    final s = n.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return n < 0 ? '-$b' : b.toString();
  }
}

/// Compact stat tile for 2-column grids: tinted icon, big animated number, label and an optional small note.
class PfStatTile extends StatelessWidget {
  final IconData icon;
  final num value;
  final String label;
  final Color? color;
  final String? note;
  final bool noteGood;
  final VoidCallback? onTap;
  final String suffix;
  const PfStatTile({super.key, required this.icon, required this.value, required this.label, this.color, this.note, this.noteGood = true, this.onTap, this.suffix = ''});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final c = color ?? p.amber;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: p.borderSubtle)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: c),
              ),
              const Spacer(),
              if (note != null)
                Flexible(
                  child: Text(
                    note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: noteGood ? p.green : p.textTertiary),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            PfCountUp(
              value: value,
              suffix: suffix,
              style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.05, color: p.text),
            ),
            const SizedBox(height: 3),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.textTertiary)),
          ]),
        ),
      ),
    );
  }
}

/// Two tiles per row. Pass any number of children; an odd last one gets half the width.
class PfTileGrid extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const PfTileGrid({super.key, required this.children, this.gap = 10});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      rows.add(Padding(
        padding: EdgeInsets.only(bottom: i + 2 < children.length ? gap : 0),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: children[i]),
            SizedBox(width: gap),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
          ]),
        ),
      ));
    }
    return Column(children: rows);
  }
}

/// A card with a small caps title, an optional trailing widget and content.
class PfPanel extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? accent;
  final VoidCallback? onTap;
  const PfPanel({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(16), this.accent, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: accent ?? p.borderSubtle)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  Expanded(child: Text(title!.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: p.textTertiary))),
                  if (trailing != null) trailing!,
                ]),
              ),
            child,
          ]),
        ),
      ),
    );
  }
}

/// Circular progress ring with anything in the middle.
class PfRing extends StatelessWidget {
  final double value; // 0..1
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;
  const PfRing({super.key, required this.value, required this.color, this.size = 84, this.stroke = 8, this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final target = value.clamp(0.0, 1.0).toDouble();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: target),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => CustomPaint(size: Size.square(size), painter: _RingPainter(v, color, p.surface3, stroke)),
        ),
        if (child != null) child!,
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  final Color track;
  final double stroke;
  const _RingPainter(this.value, this.color, this.track, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (value <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color || old.track != track || old.stroke != stroke;
}

/// One slice of a [PfDonut].
class PfSlice {
  final String label;
  final double value;
  final Color color;
  const PfSlice(this.label, this.value, this.color);
}

/// Donut chart with a widget in the middle.
class PfDonut extends StatelessWidget {
  final List<PfSlice> slices;
  final double size;
  final double stroke;
  final Widget? center;
  const PfDonut({super.key, required this.slices, this.size = 132, this.stroke = 18, this.center});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => CustomPaint(size: Size.square(size), painter: _DonutPainter(slices, stroke, p.surface3, t)),
        ),
        if (center != null) center!,
      ]),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<PfSlice> slices;
  final double stroke;
  final Color track;
  final double t;
  const _DonutPainter(this.slices, this.stroke, this.track, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final total = slices.fold<double>(0, (a, s) => a + s.value);
    if (total <= 0) {
      canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
      return;
    }
    final gap = slices.length > 1 ? 0.035 : 0.0;
    var start = -math.pi / 2;
    for (final s in slices) {
      if (s.value <= 0) continue;
      final sweep = (s.value / total) * math.pi * 2 * t;
      final drawn = math.max(0.0, sweep - gap);
      canvas.drawArc(rect, start + gap / 2, drawn, false, paint..color = s.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.slices != slices || old.t != t || old.stroke != stroke || old.track != track;
}

/// Vertical bars (for example edits per day). The last bar can be highlighted.
class PfBars extends StatelessWidget {
  final List<int> values;
  final List<String>? labels;
  final Color color;
  final double height;
  final bool highlightLast;
  const PfBars({super.key, required this.values, this.labels, required this.color, this.height = 96, this.highlightLast = true});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final maxV = values.fold<int>(1, (m, v) => v > m ? v : m);
    final labelH = labels == null ? 0.0 : 18.0;
    final barArea = height - labelH;
    return SizedBox(
      height: height,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: values.length > 20 ? 1 : 2.5),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(
                    height: math.max(4.0, (barArea - 4) * (values[i] / maxV) * t),
                    decoration: BoxDecoration(
                      color: values[i] == 0 ? p.surface3 : (highlightLast && i == values.length - 1 ? color : color.withValues(alpha: 0.55)),
                      borderRadius: BorderRadius.circular(values.length > 20 ? 2 : 5),
                    ),
                  ),
                  if (labels != null)
                    SizedBox(height: labelH, child: Align(alignment: Alignment.bottomCenter, child: Text(i < labels!.length ? labels![i] : '', style: TextStyle(fontSize: 10, color: p.textTertiary)))),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// GitHub-style activity grid: [counts] is week after week, 7 values per week (Monday first); -1 marks days not yet reached.
class PfHeatmap extends StatelessWidget {
  final List<int> counts;
  final int weeks;
  final Color color;
  const PfHeatmap({super.key, required this.counts, required this.weeks, required this.color});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final maxV = counts.fold<int>(1, (m, v) => v > m ? v : m);
    const gap = 4.0;
    return LayoutBuilder(builder: (context, cons) {
      final cell = math.min(26.0, (cons.maxWidth - gap * (weeks - 1)) / weeks);
      Color tone(int v) {
        if (v < 0) return Colors.transparent;
        if (v == 0) return p.surface3;
        final level = v / maxV;
        return color.withValues(alpha: 0.28 + 0.72 * level);
      }

      return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var w = 0; w < weeks; w++)
          Padding(
            padding: EdgeInsets.only(right: w == weeks - 1 ? 0 : gap),
            child: Column(children: [
              for (var d = 0; d < 7; d++)
                Container(
                  width: cell,
                  height: cell,
                  margin: EdgeInsets.only(bottom: d == 6 ? 0 : gap),
                  decoration: BoxDecoration(color: tone(w * 7 + d < counts.length ? counts[w * 7 + d] : -1), borderRadius: BorderRadius.circular(math.max(3.0, cell * 0.22))),
                ),
            ]),
          ),
      ]);
    });
  }
}

/// Smooth area sparkline.
class PfSpark extends StatelessWidget {
  final List<num> values;
  final Color color;
  final double height;
  const PfSpark({super.key, required this.values, required this.color, this.height = 56});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => CustomPaint(size: Size(double.infinity, height), painter: _SparkPainter(values.map((v) => v.toDouble()).toList(), color, t)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final double t;
  const _SparkPainter(this.values, this.color, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxV = values.fold<double>(1, (m, v) => v > m ? v : m);
    const pad = 4.0;
    final h = size.height - pad * 2;
    Offset pt(int i) => Offset(i / (values.length - 1) * size.width, pad + h * (1 - (values[i] / maxV) * t));
    final line = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = pt(i - 1);
      final b = pt(i);
      final mid = (a.dx + b.dx) / 2;
      line.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0.0)]).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
    final last = pt(values.length - 1);
    canvas.drawCircle(last, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values || old.t != t || old.color != color;
}

/// A labelled horizontal bar row (label, bar, value).
class PfHBar extends StatelessWidget {
  final String label;
  final double fraction; // 0..1
  final String valueText;
  final Color color;
  final double labelWidth;
  const PfHBar({super.key, required this.label, required this.fraction, required this.valueText, required this.color, this.labelWidth = 104});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final f = fraction.clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(width: labelWidth, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.textSecondary))),
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: f),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: v, minHeight: 9, color: color, backgroundColor: p.surface3),
            ),
          ),
        ),
        SizedBox(width: 44, child: Text(valueText, textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: p.text))),
      ]),
    );
  }
}

/// Coloured dot + label (+ value) legend row.
class PfLegendRow extends StatelessWidget {
  final Color color;
  final String label;
  final String value;
  const PfLegendRow({super.key, required this.color, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.textSecondary))),
        Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.text)),
      ]),
    );
  }
}

/// Small rounded pill (for statuses, reasons, counts).
class PfPill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const PfPill(this.text, this.color, {super.key, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
        Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}
