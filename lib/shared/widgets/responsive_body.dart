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
      // 18.12: full width like the invoice item screen (the centred narrow
      // column did not look good). Wide screens only get compact fields and
      // buttons; side-by-side fields come from ResponsiveRow.
      return Theme(
        data: theme.copyWith(
          visualDensity: VisualDensity.compact,
          inputDecorationTheme:
              theme.inputDecorationTheme.copyWith(isDense: true),
        ),
        child: child,
      );
      // [kept from before] return Align(
      // [kept from before] alignment: Alignment.topCenter,
      // [kept from before] // Fixed size (full height, limited width) so lists, Expanded and
      // [kept from before] // floating buttons inside behave exactly as on a phone
      // [kept from before] child: SizedBox(
      // [kept from before] width: c.maxWidth < maxWidth ? c.maxWidth : maxWidth,
      // [kept from before] height: c.maxHeight.isFinite ? c.maxHeight : null,
      // [kept from before] child: Theme(
      // [kept from before] data: theme.copyWith(
      // [kept from before] visualDensity: VisualDensity.compact,
      // [kept from before] inputDecorationTheme:
      // [kept from before] theme.inputDecorationTheme.copyWith(isDense: true),
      // [kept from before] ),
      // [kept from before] child: child,
      // [kept from before] ),
      // [kept from before] ),
      // [kept from before] );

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
