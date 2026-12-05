import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'quick_actions.dart';

/// Height reserved above / below the text while Focus mode is on, so the bars can fade in and out without the
/// text ever jumping.
const double kFocusTopInset = 50;
const double kFocusBottomInset = 42;

/// Widest the writing column gets on big screens (phones always use the full width).
const double kFocusMaxWidth = 780;

String _two(int n) => n.toString().padLeft(2, '0');

/// Top bar of Focus mode: title, save state, undo / redo / save and the exit button. Fades away while you type.
class FocusTopBar extends StatelessWidget {
  final bool visible;
  final String title;
  final String saveText;
  final Color saveColor;
  final UndoHistoryController undo;
  final VoidCallback onSave;
  final VoidCallback onCommands;
  final VoidCallback onExit;
  const FocusTopBar({
    super.key,
    required this.visible,
    required this.title,
    required this.saveText,
    required this.saveColor,
    required this.undo,
    required this.onSave,
    required this.onCommands,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      child: IgnorePointer(
        ignoring: !visible,
        child: Container(
          height: kFocusTopInset,
          padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.editorBg, p.editorBg.withValues(alpha: 0)]),
          ),
          child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: saveColor, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title.trim().isEmpty ? 'Untitled prompt' : title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                Text(saveText, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: saveColor)),
              ]),
            ),
            ValueListenableBuilder<UndoHistoryValue>(
              valueListenable: undo,
              builder: (context, v, _) => Row(children: [
                RailButton(icon: Icons.undo, tooltip: 'Undo', onTap: v.canUndo ? undo.undo : null),
                RailButton(icon: Icons.redo, tooltip: 'Redo', onTap: v.canRedo ? undo.redo : null),
              ]),
            ),
            RailButton(icon: Icons.save_outlined, tooltip: 'Save now', onTap: onSave),
            RailButton(icon: Icons.terminal, tooltip: 'Commands', onTap: onCommands),
            RailButton(icon: Icons.fullscreen_exit, tooltip: 'Exit focus mode', color: p.amber, onTap: onExit),
          ]),
        ),
      ),
    );
  }
}

/// Bottom bar of Focus mode: live counts, a session timer, an optional word goal and font size controls.
class FocusBottomBar extends StatelessWidget {
  final bool visible;
  final int words;
  final String tokens;
  final int sessionWords;
  final int goal;
  final DateTime startedAt;
  final int? score;
  final double fontSize;
  final VoidCallback onGoal;
  final ValueChanged<double> onFont;
  const FocusBottomBar({
    super.key,
    required this.visible,
    required this.words,
    required this.tokens,
    required this.sessionWords,
    required this.goal,
    required this.startedAt,
    required this.score,
    required this.fontSize,
    required this.onGoal,
    required this.onFont,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    final mono = TextStyle(fontFamily: kMonoFallback.first, fontFamilyFallback: kMonoFallback, fontSize: 11.5, color: p.textTertiary);
    final progress = goal > 0 ? (sessionWords / goal).clamp(0.0, 1.0).toDouble() : 0.0;
    final reached = goal > 0 && sessionWords >= goal;
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      child: IgnorePointer(
        ignoring: !visible,
        child: Container(
          height: kFocusBottomInset,
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [p.editorBg, p.editorBg.withValues(alpha: 0)]),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (goal > 0) SizedBox(height: 2, child: LinearProgressIndicator(value: progress, minHeight: 2, color: reached ? p.green : p.amber, backgroundColor: p.surface3)),
            SizedBox(
              height: 38,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        Text('$words words', style: mono),
                        Text('  ·  $tokens tok', style: mono),
                        Text('  ·  ', style: mono),
                        FocusClock(startedAt: startedAt, style: mono),
                        if (sessionWords != 0) Text('  ·  ${sessionWords > 0 ? '+' : ''}$sessionWords', style: mono.copyWith(color: sessionWords > 0 ? p.green : p.textTertiary, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                  if (score != null)
                    Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: scoreColor(context, score!).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                      child: Text('$score', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: scoreColor(context, score!))),
                    ),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onGoal,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(reached ? Icons.emoji_events : Icons.flag_outlined, size: 15, color: reached ? p.green : p.textSecondary),
                        const SizedBox(width: 4),
                        Text(goal > 0 ? '$sessionWords / $goal' : 'Goal', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: reached ? p.green : p.textSecondary)),
                      ]),
                    ),
                  ),
                  RailButtonMini(icon: Icons.text_decrease, tooltip: 'Smaller text', onTap: fontSize <= 11 ? null : () => onFont(-1)),
                  RailButtonMini(icon: Icons.text_increase, tooltip: 'Larger text', onTap: fontSize >= 28 ? null : () => onFont(1)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Small square icon button for dense bars.
class RailButtonMini extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const RailButtonMini({super.key, required this.icon, required this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(width: 34, height: 34, child: Icon(icon, size: 18, color: onTap == null ? p.textTertiary.withValues(alpha: 0.4) : p.textSecondary)),
      ),
    );
  }
}

/// Session timer that ticks on its own, so the editor is not rebuilt every second.
class FocusClock extends StatefulWidget {
  final DateTime startedAt;
  final TextStyle style;
  const FocusClock({super.key, required this.startedAt, required this.style});

  @override
  State<FocusClock> createState() => _FocusClockState();
}

class _FocusClockState extends State<FocusClock> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.now().difference(widget.startedAt);
    final h = d.inHours;
    final text = h > 0 ? '$h:${_two(d.inMinutes % 60)}:${_two(d.inSeconds % 60)}' : '${_two(d.inMinutes)}:${_two(d.inSeconds % 60)}';
    return Text(text, style: widget.style);
  }
}

/// Lets the writer pick a word goal for this session. Returns 0 for "no goal", null when dismissed.
Future<int?> showFocusGoalSheet(BuildContext context, int current) {
  return showPfSheet<int>(
    context,
    title: 'Session word goal',
    builder: (ctx) {
      final p = ctx.pf;
      return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
          child: Text('Counts the words you add during this focus session. A thin bar at the bottom shows your progress.', style: TextStyle(fontSize: 13, height: 1.45, color: p.textTertiary)),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final g in const [0, 50, 100, 250, 500, 1000, 2000])
            PfChip(label: g == 0 ? 'No goal' : '$g words', selected: g == current, color: p.amber, onTap: () => Navigator.pop(ctx, g)),
        ]),
      ]);
    },
  );
}
