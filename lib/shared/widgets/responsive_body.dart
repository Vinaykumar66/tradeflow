// Keeps screens readable on web / desktop.
// On a wide window the content is centred and limited to [maxWidth], and
// buttons / text fields use the compact size, so a form no longer stretches
// across a 2,500 px screen with giant fields. On phones nothing changes.
//
// Usage:  body: ResponsiveBody(child: ListView(...))
// Side-by-side fields: ResponsiveRow(children: [fieldA, fieldB])

import 'package:flutter/material.dart';

const kWideBreakpoint = 700.0; // same idea as the invoice item tile (600 px)

class ResponsiveBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ResponsiveBody({super.key, required this.child, this.maxWidth = 760});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < kWideBreakpoint) return child; // phone: unchanged
      final theme = Theme.of(context);
      return Align(
        alignment: Alignment.topCenter,
        // Fixed size (full height, limited width) so lists, Expanded and
        // floating buttons inside behave exactly as on a phone
        child: SizedBox(
          width: c.maxWidth < maxWidth ? c.maxWidth : maxWidth,
          height: c.maxHeight.isFinite ? c.maxHeight : null,
          child: Theme(
            data: theme.copyWith(
              visualDensity: VisualDensity.compact,
              inputDecorationTheme:
                  theme.inputDecorationTheme.copyWith(isDense: true),
            ),
            child: child,
          ),
        ),
      );
    });
  }
}

/// Two or more fields side by side on wide screens, one under the other on
/// phones (same rule as InvoiceLineItemTile).
class ResponsiveRow extends StatelessWidget {
  final List<Widget> children;
  final double spacing;
  const ResponsiveRow({super.key, required this.children, this.spacing = 12});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 600) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(height: spacing),
              children[i],
            ],
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            Expanded(child: children[i]),
          ],
        ],
      );
    });
  }
}
