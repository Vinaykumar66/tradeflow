// Form layout rule (user request 2026-12-20, extends R-30):
//   • wide screen (≥ 600 px of available width): fields two per row
//   • phone: ONE field per row (two fields side by side look cramped)
// Decided on the space the form really has (LayoutBuilder), not the
// device, so it also works inside sheets and dialogs.
//
// Usage:
//   ResponsiveFields(children: [fieldA, fieldB, fieldC])
// A child wrapped in FullWidthField always takes a whole row.

import 'package:flutter/material.dart';

class FullWidthField extends StatelessWidget {
  final Widget child;
  const FullWidthField({super.key, required this.child});
  @override
  Widget build(BuildContext context) => child;
}

class ResponsiveFields extends StatelessWidget {
  final List<Widget> children;
  final double twoColumnWidth; // from this width on: two per row
  final double gap;
  const ResponsiveFields({
    super.key,
    required this.children,
    this.twoColumnWidth = 600,
    this.gap = 12,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final twoCols = c.maxWidth >= twoColumnWidth;
      if (!twoCols) {
        // phone: one field per row
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final w in children)
                Padding(padding: EdgeInsets.only(bottom: gap / 2), child: w),
            ]);
      }
      // wide: pair the fields; a FullWidthField gets its own row
      final rows = <Widget>[];
      Widget? pending;
      void flush() {
        if (pending != null) {
          rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: pending!),
            SizedBox(width: gap),
            const Expanded(child: SizedBox.shrink()),
          ]));
          pending = null;
        }
      }

      for (final w in children) {
        if (w is FullWidthField) {
          flush();
          rows.add(w);
        } else if (pending == null) {
          pending = w;
        } else {
          rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: pending!),
            SizedBox(width: gap),
            Expanded(child: w),
          ]));
          pending = null;
        }
      }
      flush();
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final r in rows)
              Padding(padding: EdgeInsets.only(bottom: gap / 2), child: r),
          ]);
    });
  }
}
