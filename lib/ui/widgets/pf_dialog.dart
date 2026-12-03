import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The "box" dialog used by New Prompt: title + close button, a divider, scrolling content, a divider and a footer with
/// Cancel and a primary button. Every "New …" / "Edit …" form uses it so they all look the same.
///
/// [child] fills the box under the title. Build it with [PfFormBody] (scrolling fields + footer buttons), or put your
/// own tabs above a [PfFormBody], as the add flow does.
Future<T?> showPfBoxDialog<T>(BuildContext context, {required String title, required Widget child, double maxWidth = 560}) {
  return showDialog<T>(
    context: context,
    builder: (ctx) {
      final p = ctx.pf;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 12, 14),
              child: Row(children: [
                Expanded(child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
                IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
              ]),
            ),
            Divider(height: 1, color: p.borderSubtle),
            Flexible(child: child),
          ]),
        ),
      );
    },
  );
}

/// Label above a field, with an optional small hint on the right ("optional", "comma-separated, optional").
class PfFieldLabel extends StatelessWidget {
  final String text;
  final String? hint;
  final EdgeInsetsGeometry padding;
  const PfFieldLabel(this.text, {super.key, this.hint, this.padding = const EdgeInsets.only(top: 14, bottom: 6)});

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Padding(
      padding: padding,
      child: Row(children: [
        Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textSecondary))),
        if (hint != null) Text(hint!, style: TextStyle(fontSize: 12, color: p.textTertiary)),
      ]),
    );
  }
}

/// Scrolling content, then a divider and a footer: Cancel + the primary button (and an optional [leading] widget on the
/// left, for example a Delete button). Put it inside [showPfBoxDialog].
class PfFormBody extends StatelessWidget {
  final Widget child;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final String cancelLabel;
  final VoidCallback? onCancel;
  final Widget? leading;
  final EdgeInsetsGeometry padding;
  const PfFormBody({
    super.key,
    required this.child,
    required this.primaryLabel,
    required this.onPrimary,
    this.cancelLabel = 'Cancel',
    this.onCancel,
    this.leading,
    this.padding = const EdgeInsets.fromLTRB(24, 0, 24, 12),
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pf;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(child: SingleChildScrollView(padding: padding, child: child)),
      Divider(height: 1, color: p.borderSubtle),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
        child: Row(children: [
          if (leading != null) leading!,
          const Spacer(),
          TextButton(
            onPressed: onCancel ?? () => Navigator.of(context).pop(),
            child: Text(cancelLabel, style: TextStyle(color: p.textSecondary, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 8),
          FilledButton(onPressed: onPrimary, child: Text(primaryLabel)),
        ]),
      ),
    ]);
  }
}
