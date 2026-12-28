// Which tabs and search pages the logged-in user sees, and in which order.
// Used by the side menu, the bottom tabs, the page search and the
// "Rearrange tabs" dialog, so they always agree.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/permission_keys.dart';
import '../../core/preferences/shell_layout_provider.dart';
import '../../features/admin/application/permission_providers.dart';
import '../../features/auth/application/auth_providers.dart';
import '../../features/business/application/business_providers.dart';
import '../models/business.dart'; // isRestaurant
import '../models/permission.dart';
import 'nav_entries.dart';
import 'side_nav.dart';

/// Tabs in the user's own order. Tabs that are not in [order] (for example
/// a tab added in an app update) come at the end.
List<NavEntry> sortTabs(List<NavEntry> tabs, List<String> order) {
  if (order.isEmpty) return tabs;
  return [
    for (final path in order) ...tabs.where((t) => t.path == path),
    ...tabs.where((t) => !order.contains(t.path)),
  ];
}

/// May this user open the page? Owner and admin: everything (D-28).
/// Other roles: Permission Settings (R-35, R-40).
bool _mayOpen(
    NavEntry e, String? role, RolePermissionSet? perms, bool isRestaurant) {
  if (e.restaurantOnly && !isRestaurant) return false;
  if (isFullAccessRole(role)) return true;
  if (e.ownerAdminOnly) return false;
  // Still loading: only Home, so nothing private flashes up
  if (role == null || perms == null) {
    return e.screenKey == AppScreenKeys.dashboard;
  }
  if (!perms.canView(e.screenKey)) return false;
  // Report groups have their own switch; no entry saved = no access
  final group = e.reportKey;
  return group == null || (perms.screen(group)?.canView ?? false);
}

/// The check above, filled in for the logged-in user and active business
final _mayOpenProvider = Provider.autoDispose<bool Function(NavEntry)>((ref) {
  final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;
  final biz = ref.watch(activeBusinessProvider).asData?.value;
  final perms = effectivePermissions(
      ref.watch(currentRolePermissionsProvider).asData?.value, biz?.id, role);
  final isRestaurant = biz?.isRestaurant ?? false;
  return (entry) => _mayOpen(entry, role, perms, isRestaurant);
});

/// Tabs for the side menu and the bottom bar
final visibleTabsProvider = Provider.autoDispose<List<NavEntry>>((ref) {
  final order = ref.watch(navOrderProvider);
  final tabs = sortTabs(
      kNavEntries.where(ref.watch(_mayOpenProvider)).toList(), order);
  // Own order: one list, the MAIN / WORKSPACE headings no longer fit
  return order.isEmpty
      ? tabs
      : [for (final t in tabs) t.withSection('MY TABS')];
});

/// Page search: all visible tabs plus useful pages inside Reports/Settings
final searchPagesProvider = Provider.autoDispose<List<NavEntry>>((ref) => [
      ...ref.watch(visibleTabsProvider),
      ...kExtraSearchPages.where(ref.watch(_mayOpenProvider)),
    ]);
