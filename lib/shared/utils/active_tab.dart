import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/router/app_router.dart';

// ASSUMPTION: change this import to wherever AppRoutes lives in your project.
import '../../core/router/app_router.dart';
import '../widgets/nav_entries.dart';

/// Paths of all tabs, taken from the one tab list (nav_entries.dart)
final List<String> kTabPaths = [for (final e in kNavEntries) e.path!];

// ↓↓ [kept from before] own copy; Sales/Purchase Orders and Goods Receipt
// were missing
// /// Tab paths, in the same order as the tabs in app_shell.dart.
// /// Kept here because `_allTabs` in app_shell.dart is private.
// final List<String> kTabPaths = [
//   AppRoutes.dashboard,
//   AppRoutes.catalog,
//   AppRoutes.inventory,
//   AppRoutes.customers,
//   AppRoutes.vendors,
//   AppRoutes.invoices,
//   AppRoutes.reports,
//   AppRoutes.purchases,
//   AppRoutes.admin,
//   AppRoutes.kot,
// ];
// ↑↑ end

/// The full path of the current screen, e.g. "/admin/number-ranges".
/// Works anywhere under the router, including dialogs and bottom sheets.
String currentPath(BuildContext context) {
  return GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
}

/// Returns the tab path that is active right now, or null if the screen
/// is outside the tabs (for example /settings/print).
String? activeTabPath(BuildContext context) {
  final path = currentPath(context);

  String? best;
  for (final tab in kTabPaths) {
    // "/" (if dashboard uses it) only counts as an exact match,
    // otherwise it would match every screen.
    final matches =
        tab == '/' ? path == '/' : (path == tab || path.startsWith('$tab/'));
    // Keep the longest match, e.g. "/admin" for "/admin/number-ranges".
    if (matches && (best == null || tab.length > best.length)) {
      best = tab;
    }
  }
  return best;
}

/// Shortcut: is this tab active?
bool isTabActive(BuildContext context, String tabPath) =>
    activeTabPath(context) == tabPath;
