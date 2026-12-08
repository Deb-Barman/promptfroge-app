import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// The small building blocks the Customize screen is made of.

/// A collapsible card for one area of customisation. A dot next to the title shows that something in it has been
/// changed, and "Reset this section" puts just that area back.
class CzGroup extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool open;
  final bool changed;
  final VoidCallback? onReset;
  final List<Widget> children;
  const CzGroup({super.key, required this.icon, required this.title, required this.subtitle, required this.children, this.open = false, this.changed = false, this.onReset});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(PfShape.r(16)), border: Border.all(color: p.borderSubtle)),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey('$title|$open'),
            initiallyExpanded: open,
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(PfShape.r(11))), child: Icon(icon, size: 19, color: p.amber)),
            title: Row(children: [
              Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
              if (changed) ...[
                const SizedBox(width: 8),
                Tooltip(message: 'You changed something here', child: Container(width: 8, height: 8, decoration: BoxDecoration(color: p.amber, shape: BoxShape.circle))),
              ],
            ]),
            subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: p.textTertiary)),
            children: [
              ...children,
              if (onReset != null && changed)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: TextButton.icon(onPressed: onReset, icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Reset this section')),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CzLabel extends StatelessWidget {
  final String text;
  final String? hint;
  const CzLabel(this.text, {super.key, this.hint});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: p.textSecondary)),
        if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint!, style: TextStyle(fontSize: 11.5, height: 1.4, color: p.textTertiary))),
      ]),
    );
  }
}

/// A row of single-choice chips.
class CzChoice<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  const CzChoice({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options) PfChip(label: o.$2, selected: o.$1 == value, color: p.amber, onTap: () => onChanged(o.$1)),
    ]);
  }
}

class CzSliderRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final VoidCallback? onReset;
  const CzSliderRow({super.key, required this.label, required this.valueText, required this.value, required this.min, required this.max, required this.onChanged, this.divisions, this.onReset});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text))),
        Text(valueText, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.amber)),
        if (onReset != null) IconButton(visualDensity: VisualDensity.compact, tooltip: 'Reset', icon: Icon(Icons.restart_alt, size: 18, color: p.textTertiary), onPressed: onReset),
      ]),
      Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, divisions: divisions, onChanged: onChanged),
    ]);
  }
}

class CzSwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const CzSwitchRow({super.key, required this.title, required this.value, required this.onChanged, this.subtitle});

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(fontSize: 12)),
        value: value,
        onChanged: onChanged,
      );
}

class CzNavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const CzNavTile({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, color: p.amber, size: 21),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: Icon(Icons.chevron_right, color: p.textTertiary),
      onTap: onTap,
    );
  }
}

/// A tiny preview of a surface style: its background, a card and an accent dash.
class CzStyleCard extends StatelessWidget {
  final String label;
  final List<int> colors;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const CzStyleCard({super.key, required this.label, required this.colors, required this.accent, required this.selected, required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: 92,
        child: Column(children: [
          Container(
            height: 58,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: Color(colors[0]), borderRadius: BorderRadius.circular(12), border: Border.all(color: selected ? p.amber : Color(colors[6]), width: selected ? 2.2 : 1)),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: Color(colors[1]), borderRadius: BorderRadius.circular(8), border: Border.all(color: Color(colors[5]))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(height: 5, width: 34, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 5),
                Container(height: 4, width: 50, decoration: BoxDecoration(color: Color(colors[3]), borderRadius: BorderRadius.circular(3))),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w500, color: selected ? p.amber : p.textSecondary)),
        ]),
      ),
    );
  }
}

/// One colour setting as a row: a swatch, what it colours, its hex code and (when changed) a reset button.
class CzColorRow extends StatelessWidget {
  final String label;
  final String hint;
  final Color color;
  final bool changed;
  final VoidCallback onTap;
  final VoidCallback? onReset;
  const CzColorRow({super.key, required this.label, required this.hint, required this.color, required this.changed, required this.onTap, this.onReset});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final hex = '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: p.surface2,
        borderRadius: BorderRadius.circular(PfShape.r(12)),
        child: InkWell(
          borderRadius: BorderRadius.circular(PfShape.r(12)),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(PfShape.r(12)), border: Border.all(color: changed ? p.amber.withValues(alpha: 0.6) : p.borderSubtle)),
            child: Row(children: [
              Container(width: 34, height: 34, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(PfShape.r(10)), border: Border.all(color: p.text.withValues(alpha: 0.28)))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 1),
                  Text(hint, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, height: 1.3, color: p.textTertiary)),
                ]),
              ),
              Text(hex, style: TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 11.5, color: p.textSecondary)),
              if (onReset != null && changed) IconButton(visualDensity: VisualDensity.compact, tooltip: 'Back to the default', icon: Icon(Icons.restart_alt, size: 18, color: p.textTertiary), onPressed: onReset) else const SizedBox(width: 10),
            ]),
          ),
        ),
      ),
    );
  }
}
