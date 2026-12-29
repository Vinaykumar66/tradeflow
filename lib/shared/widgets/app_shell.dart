import 'package:flutter/foundation.dart'; // kIsWeb
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/di/repository_providers.dart';
import 'package:tradeflow/features/business/application/active_business_selector.dart';
import 'package:tradeflow/shared/models/permission.dart';
import 'package:tradeflow/shared/models/business.dart'; // isRestaurant
import 'package:tradeflow/shared/utils/session_actions.dart';
import 'package:tradeflow/shared/widgets/help_chat_popup.dart';
import 'package:tradeflow/shared/widgets/nav_entries.dart';
import 'package:tradeflow/shared/widgets/nav_tabs_provider.dart';
import 'package:tradeflow/shared/widgets/nav_shell.dart';
import 'package:tradeflow/shared/widgets/side_nav.dart';
import '../../core/constants/permission_keys.dart';
import '../../core/preferences/shell_layout_provider.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../features/auth/application/auth_providers.dart';
import '../../features/business/application/business_providers.dart';
import '../../features/admin/application/permission_providers.dart';
import '../../features/help/presentation/help_chat_screen.dart';
import '../utils/helper.dart';

// ── NAVIGATION LAYOUT PREFERENCE ─────────────────────────────────────────────
// Remembers whether user prefers drawer or bottom tabs on mobile
// Web always uses drawer regardless of this setting
// Not used any more: both designs read shellLayoutProvider (Profile → Display)
final navLayoutProvider = StateProvider<bool?>((ref) => null);
final sidebarExpandedProvider = StateProvider<bool>((ref) => false);
// const kUseNewNav = true; // [kept from before] now Profile → Display → Design
// false = bottom tabs (default mobile)
// true  = side drawer

// ── TAB DEFINITION ────────────────────────────────────────────────────────────
class _Tab {
  final String path, label, screenKey;
  final IconData icon, activeIcon;
  // true = shown only for Hotel / Restaurant businesses (Tables & KOT)
  final bool restaurantOnly;
  // permission needed to see the tab (view; create for Tables & KOT)
  final PermissionAction action;
  const _Tab({
    required this.path,
    required this.label,
    required this.screenKey,
    required this.icon,
    required this.activeIcon,
    this.restaurantOnly = false,
    this.action = PermissionAction.view,
  });
}

/// Path of the first tab this member may open (same rules as the tab bar).
/// Used when the Home/Dashboard is not allowed for the role.
String? firstAllowedTabPath(WidgetRef ref) {
  final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;
  final biz = ref.watch(activeBusinessProvider).asData?.value;
  final perms = effectivePermissions(
      ref.watch(currentRolePermissionsProvider).asData?.value, biz?.id, role);
  for (final tab in _allTabs) {
    if (tab.restaurantOnly && !(biz?.isRestaurant ?? false)) continue;
    if (isFullAccessRole(role)) return tab.path;
    if (perms == null) continue;
    final ok = tab.action == PermissionAction.create
        ? perms.canCreate(tab.screenKey)
        : perms.canView(tab.screenKey);
    if (ok) return tab.path;
  }
  return null;
}

/// Wraps the Dashboard (the page shown right after login).
/// If the role may not see the Dashboard, jump to the first allowed tab
/// instead (before: the Dashboard was shown after login until something
/// else was clicked).
class DashboardGate extends ConsumerWidget {
  final Widget child;
  const DashboardGate({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(currentMemberProvider);
    if (member.isLoading ||
        ref.watch(currentRolePermissionsProvider).isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final allowed = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.dashboard, PermissionAction.view));
    if (allowed) return child;
    final path = firstAllowedTabPath(ref);
    if (path != null && path != AppRoutes.dashboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go(path);
      });
      return const Center(child: CircularProgressIndicator());
    }
    return const Center(
        child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'Your role has no screens yet. Ask the owner or admin to allow some in Permission Settings.',
                textAlign: TextAlign.center)));
  }
}

// Tabs of the old shell and firstAllowedTabPath: same list as the new menu
final List<_Tab> _allTabs = [
  for (final e in kNavEntries)
    _Tab(
        path: e.path!,
        label: e.label,
        screenKey: e.screenKey,
        icon: e.icon,
        activeIcon: e.activeIcon,
        restaurantOnly: e.restaurantOnly),
];

// ↓↓ [kept from before] own list, now in nav_entries.dart
// const _allTabs = [
//   _Tab(
//       path: AppRoutes.dashboard,
//       label: 'Home',
//       screenKey: AppScreenKeys.dashboard,
//       icon: Icons.home_outlined,
//       activeIcon: Icons.home_rounded),
//   // Hotels: waiters take orders here. Own switch in Permission Settings:
//   // TABLES & KOT → View (old settings follow Invoices → Create).
//
//   _Tab(
//       path: AppRoutes.catalog,
//       label: 'Catalog',
//       screenKey: AppScreenKeys.catalog,
//       icon: Icons.category_outlined,
//       activeIcon: Icons.category_rounded),
//   _Tab(
//       path: AppRoutes.inventory,
//       label: 'Inventory',
//       screenKey: AppScreenKeys.inventory,
//       icon: Icons.inventory_2_outlined,
//       activeIcon: Icons.inventory_2_rounded),
//   _Tab(
//       path: AppRoutes.customers,
//       label: 'Customers',
//       screenKey: AppScreenKeys.customers,
//       icon: Icons.people_outline,
//       activeIcon: Icons.people_rounded),
//   _Tab(
//       path: AppRoutes.vendors,
//       label: 'Vendors',
//       screenKey: AppScreenKeys.vendors,
//       icon: Icons.storefront_outlined,
//       activeIcon: Icons.storefront_rounded),
//   _Tab(
//       path: AppRoutes.invoices,
//       label: 'Invoices',
//       screenKey: AppScreenKeys.invoices,
//       icon: Icons.receipt_outlined,
//       activeIcon: Icons.receipt_rounded),
//   _Tab(
//       path: AppRoutes.salesOrders,
//       label: 'Sales Orders',
//       screenKey: AppScreenKeys.salesOrders,
//       icon: Icons.shopping_bag_outlined,
//       activeIcon: Icons.shopping_bag),
//   _Tab(
//       path: AppRoutes.kot,
//       label: 'Tables & KOT',
//       // screenKey: AppScreenKeys.invoices,
//       // action: PermissionAction.create,
//       screenKey: AppScreenKeys.kot,
//       restaurantOnly: true,
//       icon: Icons.table_restaurant_outlined,
//       activeIcon: Icons.table_restaurant),
//   _Tab(
//       path: AppRoutes.reports,
//       label: 'Reports',
//       screenKey: AppScreenKeys.reports,
//       icon: Icons.bar_chart_outlined,
//       activeIcon: Icons.bar_chart_rounded),
//   _Tab(
//       path: AppRoutes.purchases,
//       label: 'Purchases',
//       screenKey: AppScreenKeys.purchases,
//       icon: Icons.local_shipping_outlined,
//       activeIcon: Icons.local_shipping),
//   // Purchase Orders (D-42): own switch in Permission Settings
//   _Tab(
//       path: AppRoutes.purchaseOrders,
//       label: 'Purchase Orders',
//       screenKey: AppScreenKeys.purchaseOrders,
//       icon: Icons.assignment_outlined,
//       activeIcon: Icons.assignment),
//   _Tab(
//       path: AppRoutes.goodsReceipts,
//       label: 'Goods Receipt',
//       screenKey: AppScreenKeys.goodsReceipts,
//       icon: Icons.move_to_inbox_outlined,
//       activeIcon: Icons.move_to_inbox),
//   _Tab(
//       path: AppRoutes.admin,
//       label: 'Settings',
//       screenKey: AppScreenKeys.admin,
//       icon: Icons.settings_outlined,
//       activeIcon: Icons.settings_rounded),
// ];
// ↑↑ end

// ── APP SHELL ─────────────────────────────────────────────────────────────────
class AppShell extends ConsumerWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // if (kUseNewNav) { // [kept from before]
    if (ref.watch(useNewNavProvider)) {
      final biz = ref.watch(activeBusinessProvider).asData?.value;
      final user = ref.watch(currentAppUserProvider).asData?.value;
      final role =
          ref.watch(currentMemberProvider).asData?.value?.roleValue ?? '';
      // Tabs this user may see, in their own order (nav_tabs_provider.dart)
      final entries = ref.watch(visibleTabsProvider);
      // ↓↓ [kept from before] showed every tab while permissions were loading
      // final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
      // // Same rule as your old shell: owners see everything, and while permissions load (or have no rows) show all
      // final entries = filterNav(
      //     kNavEntries,
      //     (key) =>
      //         role == 'owner' ||
      //         role == 'admin' ||
      //         perms == null ||
      //         perms.canView(key));
      // ↑↑ end
      return NavShell(
        entries: entries,
        searchEntries: ref.watch(searchPagesProvider),
        location: GoRouterState.of(context).uri.path,
        bizName: biz?.name ?? 'TradeFlow',
        bizLogoUrl: biz?.logoUrl,
        subtitle: role.isEmpty
            ? 'TradeFlow'
            : role[0].toUpperCase() + role.substring(1),
        userName: user?.name ?? '',
        userSubtitle: user?.email ?? '',
        // onGo: (p) => context.go(p), // [kept from before]
        // Tabs replace the page; other pages found by search open on top,
        // so Back returns to where the user was
        onGo: (p) => kNavEntries.any((e) => e.path == p)
            ? context.go(p)
            : context.push(p),
        onBusinessTap: () => _showBusinessPicker(context, ref),
        onProfile: () => context.push(AppRoutes.profile),
        onHelp: () => showHelpChat(context),
        // Navigator.push(
        //     context, MaterialPageRoute(builder: (_) => const HelpChatScreen())),
        onLogout: () async {
          if (await onWillPop(context, 'Logging out',
                  'Are you sure you want to log out?') ==
              true) {
            await signOutWithAudit(ref);
          }
        },
        child: child,
      );
    }
    final bizName =
        ref.watch(activeBusinessProvider).asData?.value?.name ?? 'TradeFlow';
    // final perms = ref.watch(currentRolePermissionsProvider).asData?.value; // [kept from before]
    // final useDrawer = ref.watch(navLayoutProvider); // [kept from before]
    // Menu style from Profile → Display; null = automatic
    final bool? useDrawer = switch (ref.watch(shellLayoutProvider)) {
      ShellLayoutMode.sidebar => true,
      ShellLayoutMode.bottomTabs => false,
      ShellLayoutMode.auto => null,
    };
    final screenWidth = MediaQuery.sizeOf(context).width;

    // Web or wide screen always uses drawer layout
    // Mobile uses whatever the user has toggled
    final isWideScreen = kIsWeb || screenWidth > 768;
    // final showDrawer = isWideScreen || useDrawer;
    final showDrawer = useDrawer ?? isWideScreen;

    // Filter tabs by permissions — show all while loading
    // final visibleTabs = _allTabs.where((tab) {
    //   if (perms == null) return true;
    //   return perms.canView(tab.screenKey);
    // }).toList();
    // Same tabs, permissions and own order as the new menu
    final visibleTabs = [
      for (final e in ref.watch(visibleTabsProvider))
        _Tab(
            path: e.path!,
            label: e.label,
            screenKey: e.screenKey,
            icon: e.icon,
            activeIcon: e.activeIcon,
            restaurantOnly: e.restaurantOnly),
    ];

    // ↓↓ [kept from before] own permission filter, now nav_tabs_provider.dart
    // // Owner/admin: every tab. Other roles: only what Permission Settings
    // // allows. A role with no saved settings gets the starter set
    // // (Dashboard + Invoices), never everything (a waiter saw Admin before).
    // final memberAsync = ref.watch(currentMemberProvider);
    // final role = memberAsync.asData?.value?.roleValue;
    // final effPerms = effectivePermissions(
    //     perms, ref.watch(activeBusinessProvider).asData?.value?.id, role);
    // final isRestaurantBiz =
    //     ref.watch(activeBusinessProvider).asData?.value?.isRestaurant ?? false;
    // final visibleTabs = _allTabs.where((tab) {
    //   // ↓↓ [kept from before] old code, replaced below – safe to delete later
    //   // [kept from before] if (perms == null) return true;
    //   // [kept from before] return perms.canView(tab.screenKey);
    //   // ↑↑ [kept from before] end
    //   if (tab.restaurantOnly && !isRestaurantBiz) return false;
    //   if (isFullAccessRole(role)) return true;
    //   if (tab.action == PermissionAction.create && effPerms != null) {
    //     return effPerms.canCreate(tab.screenKey);
    //   }
    //   // still loading: only the dashboard, so nothing private flashes up
    //   if (role == null || effPerms == null) {
    //     return tab.screenKey == AppScreenKeys.dashboard;
    //   }
    //   return effPerms.canView(tab.screenKey);
    // }).toList();
    // ↑↑ end

    // Safe selected index
    final location = GoRouterState.of(context).matchedLocation;
    int selected = visibleTabs
        .indexWhere((t) => t.path.length > 1 && location.startsWith(t.path));
    if (selected < 0) selected = 0;

    if (showDrawer) {
      // ── WEB / DRAWER LAYOUT ─────────────────────────────────────────
      return _DrawerLayout(
        bizName: bizName,
        visibleTabs: visibleTabs,
        selectedIndex: selected,
        isWideScreen: isWideScreen,
        ref: ref,
        child: child,
      );
    } else {
      // ── MOBILE BOTTOM TAB LAYOUT ────────────────────────────────────
      return _BottomTabLayout(
        bizName: bizName,
        visibleTabs: visibleTabs,
        selectedIndex: selected,
        ref: ref,
        child: child,
      );
    }
  }
}

// ── DRAWER LAYOUT (Web + Mobile drawer mode) ──────────────────────────────────
class _DrawerLayout extends ConsumerWidget {
  final Widget child;
  final String bizName;
  final List<_Tab> visibleTabs;
  final int selectedIndex;
  final bool isWideScreen;
  final WidgetRef ref;

  const _DrawerLayout({
    required this.child,
    required this.bizName,
    required this.visibleTabs,
    required this.selectedIndex,
    required this.isWideScreen,
    required this.ref,
  });
  // void _showBusinessPicker(BuildContext context, WidgetRef ref) {
  //   showModalBottomSheet(
  //       context: context,
  //       builder: (ctx) => Consumer(builder: (ctx, ref, _) {
  //             final businesses =
  //                 ref.watch(userBusinessListProvider).asData?.value ?? [];
  //             final current =
  //                 ref.watch(activeBusinessProvider).asData?.value?.id;

  //             return SafeArea(
  //                 child: Column(mainAxisSize: MainAxisSize.min, children: [
  //               const Padding(
  //                   padding: EdgeInsets.all(16),
  //                   child: Text('Switch Business',
  //                       style: TextStyle(fontWeight: FontWeight.bold))),
  //               ...businesses.map((b) => ListTile(
  //                   leading: b.id == current
  //                       ? const Icon(Icons.check_circle, color: Colors.green)
  //                       : const Icon(Icons.business_outlined),
  //                   title: Text(b.name),
  //                   onTap: () async {
  //                     await ref
  //                         .read(activeBusinessSelectorProvider.notifier)
  //                         .select(b.id);
  //                     ref.invalidate(activeBusinessProvider);
  //                     if (ctx.mounted) Navigator.pop(ctx);
  //                   })),
  //             ]));
  //           }));
  // }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isExpanded = ref.watch(sidebarExpandedProvider);

    // Collapsed width: icons only
    // Expanded width: icons + labels
    const collapsedWidth = 64.0;
    const expandedWidth = 240.0;
    // final kUseNewNav = false; // Set to true to use the new navigation shell
    // if (kUseNewNav) {
    //   final biz = ref.watch(activeBusinessProvider).asData?.value;
    //   final user = ref.watch(currentAppUserProvider).asData?.value;
    //   final role =
    //       ref.watch(currentMemberProvider).asData?.value?.roleValue ?? '';
    //   final entries = filterNav(
    //       kNavEntries,
    //       (key) => ref
    //           .watch(hasScreenPermissionProvider(key, PermissionAction.view)));
    //   return NavShell(
    //     entries: entries,
    //     location: GoRouterState.of(context).uri.path,
    //     bizName: biz?.name ?? 'TradeFlow',
    //     bizLogoUrl: biz?.logoUrl,
    //     subtitle: role.isEmpty
    //         ? 'TradeFlow'
    //         : role[0].toUpperCase() + role.substring(1),
    //     userName: user?.name ?? '',
    //     userSubtitle: user?.email ?? '',
    //     onGo: (p) => context.go(p),
    //     onBusinessTap: () => _showBusinessPicker(
    //         context, ref), // your existing business switcher
    //     onProfile: () => context.push(AppRoutes.profile),
    //     onHelp: () => Navigator.push(
    //         context, MaterialPageRoute(builder: (_) => const HelpChatScreen())),
    //     onLogout: () => signOutWithAudit(ref),
    //     child: child,
    //   );
    // }
    return isWideScreen
        ? Scaffold(
            // ── APP BAR ────────────────────────────────────────────────────────
            appBar: AppBar(
              title: Text(bizName),
              // Override default leading so hamburger is always visible
              automaticallyImplyLeading: false,
              leading: IconButton(
                icon:
                    !isExpanded ? Icon(Icons.menu) : Icon(Icons.close_outlined),
                tooltip: isExpanded ? 'Collapse Menu' : 'Expand Menu',
                onPressed: () => ref
                    .read(sidebarExpandedProvider.notifier)
                    .state = !isExpanded,
              ),
              actions: [
                // Show toggle button only on mobile — switches back to bottom tabs
                // if (!isWideScreen)
                //   IconButton(
                //       icon: const Icon(Icons.tab_outlined),
                //       tooltip: 'Switch to Bottom Tabs',
                //       onPressed: () {
                //         visibleTabs.length < 2
                //             ? null
                //             : ref.read(navLayoutProvider.notifier).state =
                //                 false;
                //       }),
                IconButton(
                  icon: const Icon(Icons.tab_outlined),
                  tooltip: 'Switch to Bottom Tabs',
                  // Bottom tabs need at least 2 tabs to be useful
                  onPressed: visibleTabs.length < 2
                      ? null
                      : () => ref
                          .read(shellLayoutProvider.notifier)
                          .set(ShellLayoutMode.bottomTabs),
                ),
                IconButton(
                    // icon: const Icon(Icons.switch_access_shortcut),
                    icon: const Icon(Icons.alt_route_outlined),
                    tooltip: 'Switch Business account',
                    onPressed: () => _showBusinessPicker(context, ref)),
                IconButton(
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () => context.push(AppRoutes.profile)),
                IconButton(
                    icon: const Icon(Icons.logout),
                    tooltip: 'Log out',
                    onPressed: () async {
                      final confirmLogout = await onWillPop(context,
                          'Logging out', 'Are you sure you want to log out?');
                      if (confirmLogout == true) {
                        _logout(context, ref);
                      }
                    }),
                IconButton(
                  icon: const Icon(Icons.auto_awesome),
                  tooltip: 'Assistant',
                  onPressed: () => showHelpChat(context),
                  // Navigator.push(
                  //     context,
                  //     MaterialPageRoute(
                  //         builder: (_) => const HelpChatScreen()))
                ),
              ],
            ),

            // ── BODY: Sidebar + Content in a Row ─────────────────────────────
            body: Row(children: [
              // ── PERSISTENT SIDEBAR ──────────────────────────────────────────
              AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  // Animate between collapsed and expanded widths
                  width: isExpanded ? expandedWidth : collapsedWidth,
                  decoration:
                      BoxDecoration(color: AppColors.primaryDark, boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(2, 0)),
                  ]),
                  child: Column(children: [
                    // ── SIDEBAR HEADER ────────────────────────────────────────
                    // AnimatedContainer(
                    //     duration: const Duration(milliseconds: 220),
                    //     height: 80,
                    //     color: AppColors.primary,
                    //     padding: const EdgeInsets.symmetric(horizontal: 12),
                    //     child:
                    //     Row(
                    //         mainAxisAlignment: isExpanded
                    //             ? MainAxisAlignment.start
                    //             : MainAxisAlignment.center,
                    //         children: [
                    //           // const Icon(Icons.store_outlined,
                    //           //     color: Colors.white, size: 28),
                    //           // Show business name only when expanded
                    //           if (isExpanded) ...[
                    //             const SizedBox(width: 12),
                    //             Expanded(
                    //                 child: Column(
                    //                     mainAxisAlignment: MainAxisAlignment.center,
                    //                     crossAxisAlignment: CrossAxisAlignment.start,
                    //                     children: [
                    //                   Text(bizName,
                    //                       style: const TextStyle(
                    //                           color: Colors.white,
                    //                           fontSize: 14,
                    //                           fontWeight: FontWeight.bold),
                    //                       overflow: TextOverflow.ellipsis,
                    //                       maxLines: 1),
                    //                   const Text('TradeFlow',
                    //                       style: TextStyle(
                    //                           color: Colors.white60, fontSize: 11)),
                    //                 ])),
                    //           ],
                    //         ]),
                    //         ),

                    // ── NAV ITEMS ─────────────────────────────────────────────
                    Expanded(
                        child: ListView(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            children: visibleTabs.asMap().entries.map((entry) {
                              final i = entry.key;
                              final tab = entry.value;
                              final isSelected = i == selectedIndex;

                              return Tooltip(
                                  // Show tooltip with label when collapsed
                                  // so user knows what each icon does
                                  message: isExpanded ? '' : tab.label,
                                  preferBelow: false,
                                  waitDuration:
                                      const Duration(milliseconds: 500),
                                  child: InkWell(
                                      onTap: () => context.go(tab.path),
                                      borderRadius: BorderRadius.circular(8),
                                      child: AnimatedContainer(
                                        width: isExpanded ? 240 : 70,
                                        curve: Curves.easeInOut,
                                        duration:
                                            const Duration(milliseconds: 200),
                                        margin: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 2),
                                        padding: EdgeInsets.symmetric(
                                            horizontal: isExpanded ? 12 : 0,
                                            vertical: 10),
                                        decoration: BoxDecoration(
                                            // Highlight selected item
                                            color: isSelected
                                                ? AppColors.primary
                                                    .withValues(alpha: 0.12)
                                                : Colors.transparent,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            // Left accent border for selected item
                                            border: isSelected
                                                ? const Border(
                                                    left: BorderSide(
                                                        color: AppColors.border,
                                                        width: 3),
                                                    // right: BorderSide(
                                                    //     color: AppColors.border,
                                                    //     width: 1),
                                                    // bottom: BorderSide(
                                                    //     color: AppColors.border,
                                                    //     width: 3),
                                                  )
                                                : null),
                                        clipBehavior: Clip.hardEdge,
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          child: SizedBox(
                                            // width: isExpanded ? 240 : 70,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 16),
                                              child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  mainAxisAlignment: isExpanded
                                                      ? MainAxisAlignment.start
                                                      : MainAxisAlignment
                                                          .center,
                                                  children: [
                                                    // Icon — always visible
                                                    Icon(
                                                        isSelected
                                                            ? tab.activeIcon
                                                            : tab.icon,
                                                        size: 22,
                                                        color: isSelected
                                                            ? AppColors.surface
                                                            : Colors.white),
                                                    // show label — only when expanded
                                                    if (isExpanded) ...[
                                                      const SizedBox(width: 20),
                                                      Flexible(
                                                          child: Text(tab.label,
                                                              style: TextStyle(
                                                                  fontSize: 13,
                                                                  fontWeight: isSelected
                                                                      ? FontWeight
                                                                          .bold
                                                                      : FontWeight
                                                                          .normal,
                                                                  color: isSelected
                                                                      ? AppColors
                                                                          .surface
                                                                      : Colors
                                                                          .grey
                                                                          .shade500),
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis)),
                                                    ],
                                                  ]),
                                            ),
                                          ),
                                        ),
                                      )));
                            }).toList())),

                    // ── SIDEBAR FOOTER ────────────────────────────────────────
                    const Divider(height: 1),
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: isExpanded
                            ? Text('TradeFlow v1.0',
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey.shade400))
                            : Icon(Icons.info_outline,
                                size: 16, color: Colors.grey.shade400)),
                  ])),

              // ── VERTICAL DIVIDER ────────────────────────────────────────────
              const VerticalDivider(width: 1, thickness: 1),

              // ── MAIN CONTENT AREA ───────────────────────────────────────────
              // Expands to fill remaining space beside the sidebar
              Expanded(child: child),
            ]),
          )
        : Scaffold(
            // ── APP BAR ────────────────────────────────────────────────────────
            appBar: AppBar(
              title: Text(bizName),
              // Hamburger icon opens/closes drawer
              leading: Builder(
                  builder: (ctx) => IconButton(
                        icon: const Icon(Icons.menu),
                        tooltip: 'Navigation Menu',
                        onPressed: () => Scaffold.of(ctx).openDrawer(),
                      )),
              actions: [
                // Show toggle button only on mobile — switches back to bottom tabs
                // if (!isWideScreen)
                IconButton(
                  icon: const Icon(Icons.tab_outlined),
                  tooltip: 'Switch to Bottom Tabs',
                  onPressed: () => ref
                      .read(shellLayoutProvider.notifier)
                      .set(ShellLayoutMode.bottomTabs),
                ),
                IconButton(
                    icon: const Icon(Icons.alt_route_outlined),
                    tooltip: 'Switch Business account',
                    onPressed: () => _showBusinessPicker(context, ref)),
                IconButton(
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () => context.push(AppRoutes.profile)),
                IconButton(
                    icon: const Icon(Icons.logout),
                    tooltip: 'Log out',
                    onPressed: () async {
                      final confirmLogout = await onWillPop(context,
                          'Logging out', 'Are you sure you want to log out?');
                      if (confirmLogout == true) {
                        _logout(context, ref);
                      }
                    }),
                IconButton(
                  icon: const Icon(Icons.help_outline),
                  tooltip: 'Help',
                  onPressed: () => showHelpChat(context),
                  // Navigator.push(
                  //     context,
                  //     MaterialPageRoute(
                  //         builder: (_) => const HelpChatScreen()))
                ),
              ],
            ),

            // ── SIDE DRAWER ────────────────────────────────────────────────────
            drawer: SafeArea(
              child: Drawer(
                width: 280,
                child: Column(children: [
                  // Drawer header with business name
                  // DrawerHeader(
                  //     decoration: BoxDecoration(color: AppColors.primary),
                  //     child: Column(
                  //         crossAxisAlignment: CrossAxisAlignment.start,
                  //         mainAxisAlignment: MainAxisAlignment.end,
                  //         children: [
                  //           const Icon(Icons.store_outlined,
                  //               color: Colors.white, size: 36),
                  //           const SizedBox(height: 8),
                  //           Text(bizName,
                  //               style: const TextStyle(
                  //                   color: Colors.white,
                  //                   fontSize: 20,
                  //                   fontWeight: FontWeight.bold)),
                  //           const Text('TradeFlow',
                  //               style: TextStyle(
                  //                   color: Colors.white60, fontSize: 12)),
                  //         ])),

                  // Navigation items
                  Expanded(
                      child: ListView(
                    padding: EdgeInsets.zero,
                    children: visibleTabs.asMap().entries.map((entry) {
                      final i = entry.key;
                      final tab = entry.value;
                      final isSelected = i == selectedIndex;
                      return ListTile(
                        // Highlight selected item
                        tileColor: isSelected
                            ? AppColors.primary.withValues(alpha: 0.1)
                            : null,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 2),
                        leading: Icon(isSelected ? tab.activeIcon : tab.icon,
                            color: isSelected
                                ? AppColors.primary
                                : Colors.grey.shade600),
                        title: Text(tab.label,
                            style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? AppColors.primary
                                    : Colors.black87)),
                        // Left accent bar for selected item
                        selected: isSelected,
                        selectedColor: AppColors.primary,
                        onTap: () {
                          // Close drawer then navigate
                          Navigator.of(context).pop();
                          context.go(tab.path);
                        },
                      );
                    }).toList(),
                  )),

                  // Bottom section — version or extra info
                  const Divider(),
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('TradeFlow v1.0',
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade400))),
                ]),
              ),
            ),

            // Main content
            body: child,
          );
  }
}

// ── BOTTOM TAB LAYOUT (Mobile default) ───────────────────────────────────────
class _BottomTabLayout extends ConsumerWidget {
  final Widget child;
  final String bizName;
  final List<_Tab> visibleTabs;
  final int selectedIndex;
  final WidgetRef ref;

  const _BottomTabLayout({
    required this.child,
    required this.bizName,
    required this.visibleTabs,
    required this.selectedIndex,
    required this.ref,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      // ── APP BAR ────────────────────────────────────────────────────────
      appBar: AppBar(
        title: Text(bizName),
        actions: [
          // Toggle button — switches to drawer/sidebar view
          IconButton(
            icon: const Icon(Icons.view_sidebar_outlined),
            tooltip: 'Switch to Side Drawer',
            onPressed: () => ref
                .read(shellLayoutProvider.notifier)
                .set(ShellLayoutMode.sidebar),
          ),
          IconButton(
              icon: const Icon(Icons.alt_route_outlined),
              tooltip: 'Switch Business account',
              onPressed: () => _showBusinessPicker(context, ref)),
          IconButton(
              icon: const Icon(Icons.account_circle_outlined),
              onPressed: () => context.push(AppRoutes.profile)),
          IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Log out',
              onPressed: () async {
                final confirmLogout = await onWillPop(context, 'Logging out',
                    'Are you sure you want to log out?');
                if (confirmLogout == true) {
                  _logout(context, ref);
                }
              }),
          IconButton(
              icon: const Icon(Icons.help_outline),
              tooltip: 'Help',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const HelpChatScreen()))),
        ],
      ),

      // Main content
      body: child,

      // ── SCROLLABLE BOTTOM TAB BAR ───────────────────────────────────────
      // Custom scrollable bottom nav — NavigationBar does not scroll
      // Shows all tabs without crowding even with 6-7 items
      bottomNavigationBar: visibleTabs.isEmpty
          ? null
          : _ScrollableBottomNav(
              tabs: visibleTabs,
              selectedIndex: selectedIndex,
              onTap: (i) => context.go(visibleTabs[i].path),
            ),
    );
  }
}

// ── SCROLLABLE BOTTOM NAVIGATION BAR ─────────────────────────────────────────
// Custom widget because Flutter's NavigationBar does not support scrolling
// Each tab has an icon + label, selected tab highlighted with primary color
class _ScrollableBottomNav extends StatelessWidget {
  final List<_Tab> tabs;
  final int selectedIndex;
  final void Function(int) onTap;

  const _ScrollableBottomNav({
    required this.tabs,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Stop the tab labels growing too big when the phone font is set to max.
    // Only affects this bar, not the rest of the app.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: DecoratedBox(
        // Background + shadow. It now also covers the area behind the
        // phone's own navigation buttons, so no gap shows there.
        decoration: BoxDecoration(color: AppColors.surface, boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, -2)),
        ]),
        // SafeArea adds the phone's bottom gap BELOW the tabs,
        // instead of squeezing the tabs into a fixed 64 px box.
        child: SafeArea(
          top: false,
          child:
              // SingleChildScrollView(
              //   scrollDirection: Axis.horizontal, // still scrolls sideways
              //   padding: const EdgeInsets.symmetric(horizontal: 4),
              //   child: Row(
              //     crossAxisAlignment: CrossAxisAlignment.center,
              //     children: tabs.asMap().entries.map((entry) {
              LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal, // still scrolls sideways
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ConstrainedBox(
                // At least the bar's full width, so tabs can be centered.
                // On phones with many tabs it still scrolls as before.
                constraints: BoxConstraints(minWidth: constraints.maxWidth - 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: tabs.asMap().entries.map((entry) {
                    final i = entry.key;
                    final tab = entry.value;
                    final isSelected = i == selectedIndex;

                    return GestureDetector(
                      onTap: () => onTap(i),
                      behavior:
                          HitTestBehavior.opaque, // whole pill is tappable
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        // Selected tab is a wider pill, others are narrower
                        width: isSelected ? 100 : 64,
                        // Minimum height only: can grow taller, never squeezed
                        constraints: const BoxConstraints(minHeight: 52),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        margin: const EdgeInsets.symmetric(
                            horizontal: 2, vertical: 4),
                        decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.primary.withValues(alpha: 0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          mainAxisSize:
                              MainAxisSize.min, // only as tall as needed
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(isSelected ? tab.activeIcon : tab.icon,
                                size: 22,
                                color: isSelected
                                    ? AppColors.primary
                                    : Colors.grey.shade500),
                            const SizedBox(height: 3),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                tab.label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: isSelected ? 10 : 9,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: isSelected
                                        ? AppColors.primary
                                        : Colors.grey.shade500),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _showBusinessPicker(BuildContext context, WidgetRef ref) {
  showModalBottomSheet(
      context: context,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
            final businesses =
                ref.watch(userBusinessListProvider).asData?.value ?? [];
            final current = ref.watch(activeBusinessProvider).asData?.value?.id;

            return SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Switch Business',
                      style: TextStyle(fontWeight: FontWeight.bold))),
              ...businesses.map((b) => ListTile(
                  leading: b.id == current
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : const Icon(Icons.business_outlined),
                  title: Text(b.name),
                  onTap: () async {
                    await ref
                        .read(activeBusinessSelectorProvider.notifier)
                        .select(b.id);
                    ref.invalidate(activeBusinessProvider);
                    if (ctx.mounted) Navigator.pop(ctx);
                  })),
            ]));
          }));
}

// ── SHARED LOGOUT FUNCTION ────────────────────────────────────────────────────
Future<void> _logout(BuildContext context, WidgetRef ref) async {
  final user = ref.read(currentAppUserProvider).asData?.value;
  final bizId = ref.read(activeBusinessProvider).asData?.value?.id ?? '';

  if (user != null) {
    await ref
        .read(auditServiceProvider)
        .logLogout(userId: user.id, userName: user.name, businessId: bizId);
  }
  await ref.read(loginNotifierProvider.notifier).signOut();
}

void _showCustomHeightDrawer(BuildContext context) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: "Drawer",
    barrierColor: Colors.black54, // Dim background
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (context, animation, secondaryAnimation) {
      return Align(
        alignment: Alignment.topLeft, // Change to Alignment.topCenter or Left
        child: Container(
          width: MediaQuery.of(context).size.width * 0.75, // 75% width
          height: 400, // <--- SET YOUR CUSTOM REDUCED HEIGHT HERE
          margin: const EdgeInsets.only(
              top: 56, left: 0), // Offset below AppBar if needed
          child: Material(
            color: Colors.white,
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const DrawerHeader(
                  child: Text('Custom Height Drawer'),
                ),
                ListTile(
                  leading: const Icon(Icons.home),
                  title: const Text('Home'),
                  onTap: () => Navigator.pop(context),
                ),
                ListTile(
                  leading: const Icon(Icons.settings),
                  title: const Text('Settings'),
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      // Slide-in animation from the left
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(-1.0, 0.0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      );
    },
  );
}

// import 'package:flutter/material.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:go_router/go_router.dart';
// import 'package:tradeflow/shared/models/permission.dart';
// import '../../core/constants/permission_keys.dart';
// import '../../core/di/repository_providers.dart';
// import '../../core/router/app_router.dart';
// import '../../core/theme/app_colors.dart';
// import '../../features/admin/application/permission_providers.dart';
// import '../../features/auth/application/auth_providers.dart' as auth_providers;
// import '../../features/business/application/business_providers.dart'
//     as business_providers;
// import 'package:riverpod_annotation/riverpod_annotation.dart';

// class _Tab {
//   final String path, label, screenKey;
//   final IconData icon, activeIcon;
//   const _Tab(
//       {required this.path,
//       required this.label,
//       required this.screenKey,
//       required this.icon,
//       required this.activeIcon});
// }

// const _allTabs = [
//   _Tab(
//       path: AppRoutes.dashboard,
//       label: 'Home',
//       screenKey: AppScreenKeys.dashboard,
//       icon: Icons.home_outlined,
//       activeIcon: Icons.home_rounded),
//   _Tab(
//       path: AppRoutes.catalog,
//       label: 'Catalog',
//       screenKey: AppScreenKeys.catalog, // add this key to AppScreenKeys
//       icon: Icons.storefront_outlined,
//       activeIcon: Icons.storefront_rounded),
//   _Tab(
//       path: AppRoutes.inventory,
//       label: 'Inventory',
//       screenKey: AppRoutes.inventory,
//       icon: Icons.inventory_2_outlined,
//       activeIcon: Icons.inventory_2_rounded),
//   _Tab(
//       path: AppRoutes.customers,
//       label: 'Customers',
//       screenKey: AppRoutes.customers,
//       icon: Icons.people_outline,
//       activeIcon: Icons.people_rounded),
//   _Tab(
//       path: AppRoutes.invoices,
//       label: 'Invoices',
//       screenKey: AppScreenKeys.invoices,
//       icon: Icons.receipt_outlined,
//       activeIcon: Icons.receipt_rounded),
//   _Tab(
//       path: AppRoutes.reports,
//       label: 'Reports',
//       screenKey: AppScreenKeys.reports,
//       icon: Icons.bar_chart_outlined,
//       activeIcon: Icons.bar_chart_rounded),
//   _Tab(
//       path: AppRoutes.admin,
//       label: 'Settings',
//       screenKey: AppScreenKeys.admin,
//       icon: Icons.settings_outlined,
//       activeIcon: Icons.settings_rounded),
// ];

// class AppShell extends ConsumerWidget {
//   final Widget child;
//   const AppShell({super.key, required this.child});
//   @override
//   Widget build(BuildContext context, WidgetRef ref) {
//     final bizAsync = ref.watch(business_providers.activeBusinessProvider);
//     final bizName = bizAsync.valueOrNull?.name ?? 'TradeFlow';

// //Filter tabs by current user's view permissions

//     final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
//     final visibleTabs = _allTabs.where((tab) {
//       if (perms == null) {
//         return true;
//       } //return tab.screenKey == AppScreenKeys.dashboard;
//       return perms.canView(tab.screenKey);
//     }).toList();

// // Selected tab index — safe calculation
//     final location = GoRouterState.of(context).matchedLocation;
//     // Step 1: try exact match first
//     int selected = visibleTabs.indexWhere((t) => location.startsWith(t.path));
// // Step 2: if no exact match, try prefix match
//     // BUT skip single-character paths like '/' to avoid false matches
//     if (selected < 0) {
//       selected = visibleTabs.indexWhere(
//         (t) => t.path.length > 1 && location.startsWith(t.path),
//       );
//     }
//     // Step 3: if still no match (e.g. /profile, /upgrade, /admin/users)
//     // default to 0 — never pass a negative value to NavigationBar
//     if (selected < 0) selected = 0;

//     return Scaffold(
//       appBar: AppBar(
//         title: Text(bizName),
//         actions: [
//           IconButton(
//             onPressed: () => context.push(AppRoutes.profile),
//             icon: const Icon(Icons.account_circle_outlined),
//           ),
//           IconButton(
//             icon: const Icon(Icons.logout),
//             tooltip: 'Log out',
//             onPressed: () async {
//               //Audit layer : log logout before signing out
//               //if we signout first audit write may fail
//               final user =
//                   ref.read(auth_providers.currentAppUserProvider).asData?.value;
//               final biz =
//                   ref.read(business_providers.activeBusinessIdProvider) ?? '';
//               if (user != null) {
//                 await ref.read(auditServiceProvider).logLogout(
//                       userId: user.id,
//                       userName: user.name,
//                       businessId: biz.toString(),
//                     );
//               }
//               //signout after audit is confirmed written
//               await ref
//                   .read(auth_providers.loginNotifierProvider.notifier)
//                   .signOut();
//               //GoRouter redirect handles navigation to /login
//             },
//           ),
//         ],
//       ),
//       body: child,
//       bottomNavigationBar: visibleTabs.length < 2
//           ? null
//           : NavigationBar(
//               selectedIndex: selected,
//               backgroundColor: AppColors.surface,
//               indicatorColor: AppColors.primary.withValues(alpha: 0.12),
//               labelBehavior:
//                   NavigationDestinationLabelBehavior.onlyShowSelected,
//               onDestinationSelected: (i) => context.go(visibleTabs[i].path),
//               destinations: visibleTabs
//                   .map((t) => NavigationDestination(
//                         icon: Icon(t.icon),
//                         selectedIcon:
//                             Icon(t.activeIcon, color: AppColors.primary),
//                         label: t.label,
//                       ))
//                   .toList(),
//             ),
//     );
//   }
// }


// appshell.dart changed on 19.11.2026
/*
import 'package:flutter/foundation.dart'; // kIsWeb
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/di/repository_providers.dart';
import 'package:tradeflow/features/business/application/active_business_selector.dart';
import 'package:tradeflow/shared/models/permission.dart';
import 'package:tradeflow/shared/utils/session_actions.dart';
import 'package:tradeflow/shared/widgets/nav_entries.dart';
import 'package:tradeflow/shared/widgets/nav_shell.dart';
import 'package:tradeflow/shared/widgets/side_nav.dart';
import '../../core/constants/permission_keys.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../features/auth/application/auth_providers.dart';
import '../../features/business/application/business_providers.dart';
import '../../features/admin/application/permission_providers.dart';
import '../../features/help/presentation/help_chat_screen.dart';
import '../utils/helper.dart';

// ── NAVIGATION LAYOUT PREFERENCE ─────────────────────────────────────────────
// Remembers whether user prefers drawer or bottom tabs on mobile
// Web always uses drawer regardless of this setting
final navLayoutProvider = StateProvider<bool>((ref) => false);
final sidebarExpandedProvider = StateProvider<bool>((ref) => false);
// false = bottom tabs (default mobile)
// true  = side drawer

// ── TAB DEFINITION ────────────────────────────────────────────────────────────
class _Tab {
  final String path, label, screenKey;
  final IconData icon, activeIcon;
  const _Tab({
    required this.path,
    required this.label,
    required this.screenKey,
    required this.icon,
    required this.activeIcon,
  });
}

const _allTabs = [
  _Tab(
      path: AppRoutes.dashboard,
      label: 'Home',
      screenKey: AppScreenKeys.dashboard,
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded),
  _Tab(
      path: AppRoutes.catalog,
      label: 'Catalog',
      screenKey: AppScreenKeys.catalog,
      icon: Icons.category_outlined,
      activeIcon: Icons.category_rounded),
  _Tab(
      path: AppRoutes.inventory,
      label: 'Inventory',
      screenKey: AppScreenKeys.inventory,
      icon: Icons.inventory_2_outlined,
      activeIcon: Icons.inventory_2_rounded),
  _Tab(
      path: AppRoutes.customers,
      label: 'Customers',
      screenKey: AppScreenKeys.customers,
      icon: Icons.people_outline,
      activeIcon: Icons.people_rounded),
  // _Tab(
  //     path: AppRoutes.vendors,
  //     label: 'Vendors',
  //     screenKey: AppScreenKeys.vendors,
  //     icon: Icons.store_outlined,
  //     activeIcon: Icons.store_rounded),
  _Tab(
      path: AppRoutes.invoices,
      label: 'Invoices',
      screenKey: AppScreenKeys.invoices,
      icon: Icons.receipt_outlined,
      activeIcon: Icons.receipt_rounded),
  _Tab(
      path: AppRoutes.reports,
      label: 'Reports',
      screenKey: AppScreenKeys.reports,
      icon: Icons.bar_chart_outlined,
      activeIcon: Icons.bar_chart_rounded),
  _Tab(
      path: AppRoutes.purchases,
      label: 'Purchases',
      screenKey: AppScreenKeys.purchases,
      icon: Icons.local_shipping_outlined,
      activeIcon: Icons.local_shipping),
  _Tab(
      path: AppRoutes.admin,
      label: 'Settings',
      screenKey: AppScreenKeys.admin,
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded),
];

// ── APP SHELL ─────────────────────────────────────────────────────────────────
class AppShell extends ConsumerWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bizName =
        ref.watch(activeBusinessProvider).asData?.value?.name ?? 'TradeFlow';
    final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
    final useDrawer = ref.watch(navLayoutProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;

    // Web or wide screen always uses drawer layout
    // Mobile uses whatever the user has toggled
    final isWideScreen = kIsWeb || screenWidth > 768;
    final showDrawer = isWideScreen || useDrawer;

    // Filter tabs by permissions — show all while loading
    final visibleTabs = _allTabs.where((tab) {
      if (perms == null) return true;
      return perms.canView(tab.screenKey);
    }).toList();

    // Safe selected index
    final location = GoRouterState.of(context).matchedLocation;
    int selected = visibleTabs
        .indexWhere((t) => t.path.length > 1 && location.startsWith(t.path));
    if (selected < 0) selected = 0;

    if (showDrawer) {
      // ── WEB / DRAWER LAYOUT ─────────────────────────────────────────
      return _DrawerLayout(
        bizName: bizName,
        visibleTabs: visibleTabs,
        selectedIndex: selected,
        isWideScreen: isWideScreen,
        ref: ref,
        child: child,
      );
    } else {
      // ── MOBILE BOTTOM TAB LAYOUT ────────────────────────────────────
      return _BottomTabLayout(
        bizName: bizName,
        visibleTabs: visibleTabs,
        selectedIndex: selected,
        ref: ref,
        child: child,
      );
    }
  }
}

// ── DRAWER LAYOUT (Web + Mobile drawer mode) ──────────────────────────────────
class _DrawerLayout extends ConsumerWidget {
  final Widget child;
  final String bizName;
  final List<_Tab> visibleTabs;
  final int selectedIndex;
  final bool isWideScreen;
  final WidgetRef ref;

  const _DrawerLayout({
    required this.child,
    required this.bizName,
    required this.visibleTabs,
    required this.selectedIndex,
    required this.isWideScreen,
    required this.ref,
  });
  void _showBusinessPicker(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
        context: context,
        builder: (ctx) => Consumer(builder: (ctx, ref, _) {
              final businesses =
                  ref.watch(userBusinessListProvider).asData?.value ?? [];
              final current =
                  ref.watch(activeBusinessProvider).asData?.value?.id;

              return SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Switch Business',
                        style: TextStyle(fontWeight: FontWeight.bold))),
                ...businesses.map((b) => ListTile(
                    leading: b.id == current
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : const Icon(Icons.business_outlined),
                    title: Text(b.name),
                    onTap: () async {
                      await ref
                          .read(activeBusinessSelectorProvider.notifier)
                          .select(b.id);
                      ref.invalidate(activeBusinessProvider);
                      if (ctx.mounted) Navigator.pop(ctx);
                    })),
              ]));
            }));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isExpanded = ref.watch(sidebarExpandedProvider);

    // Collapsed width: icons only
    // Expanded width: icons + labels
    const collapsedWidth = 64.0;
    const expandedWidth = 240.0;
    final kUseNewNav = false; // Set to true to use the new navigation shell
    if (kUseNewNav) {
      final biz = ref.watch(activeBusinessProvider).asData?.value;
      final user = ref.watch(currentAppUserProvider).asData?.value;
      final role =
          ref.watch(currentMemberProvider).asData?.value?.roleValue ?? '';
      final entries = filterNav(
          kNavEntries,
          (key) => ref
              .watch(hasScreenPermissionProvider(key, PermissionAction.view)));
      return NavShell(
        entries: entries,
        location: GoRouterState.of(context).uri.path,
        bizName: biz?.name ?? 'TradeFlow',
        bizLogoUrl: biz?.logoUrl,
        subtitle: role.isEmpty
            ? 'TradeFlow'
            : role[0].toUpperCase() + role.substring(1),
        userName: user?.name ?? '',
        userSubtitle: user?.email ?? '',
        onGo: (p) => context.go(p),
        onBusinessTap: () => _showBusinessPicker(
            context, ref), // your existing business switcher
        onProfile: () => context.push(AppRoutes.profile),
        onHelp: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const HelpChatScreen())),
        onLogout: () => signOutWithAudit(ref),
        child: child,
      );
    }
    return isWideScreen
        ? Scaffold(
            // ── APP BAR ────────────────────────────────────────────────────────
            appBar: AppBar(
              title: Text(bizName),
              // Override default leading so hamburger is always visible
              automaticallyImplyLeading: false,
              leading: IconButton(
                icon:
                    !isExpanded ? Icon(Icons.menu) : Icon(Icons.close_outlined),
                tooltip: isExpanded ? 'Collapse Menu' : 'Expand Menu',
                onPressed: () => ref
                    .read(sidebarExpandedProvider.notifier)
                    .state = !isExpanded,
              ),
              actions: [
                // Show toggle button only on mobile — switches back to bottom tabs
                if (!isWideScreen)
                  IconButton(
                      icon: const Icon(Icons.tab_outlined),
                      tooltip: 'Switch to Bottom Tabs',
                      onPressed: () {
                        visibleTabs.length < 2
                            ? null
                            : ref.read(navLayoutProvider.notifier).state =
                                false;
                      }),
                IconButton(
                    icon: const Icon(Icons.switch_access_shortcut),
                    tooltip: 'Switch Business account',
                    onPressed: () => _showBusinessPicker(context, ref)),
                IconButton(
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () => context.push(AppRoutes.profile)),
                IconButton(
                    icon: const Icon(Icons.logout),
                    tooltip: 'Log out',
                    onPressed: () async {
                      final confirmLogout = await onWillPop(context,
                          'Logging out', 'Are you sure you want to log out?');
                      if (confirmLogout == true) {
                        _logout(context, ref);
                      }
                    }),
                IconButton(
                    icon: const Icon(Icons.help_outline),
                    tooltip: 'Help',
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const HelpChatScreen()))),
              ],
            ),

            // ── BODY: Sidebar + Content in a Row ─────────────────────────────
            body: Row(children: [
              // ── PERSISTENT SIDEBAR ──────────────────────────────────────────
              AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  // Animate between collapsed and expanded widths
                  width: isExpanded ? expandedWidth : collapsedWidth,
                  decoration:
                      BoxDecoration(color: AppColors.primaryDark, boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(2, 0)),
                  ]),
                  child: Column(children: [
                    // ── SIDEBAR HEADER ────────────────────────────────────────
                    // AnimatedContainer(
                    //     duration: const Duration(milliseconds: 220),
                    //     height: 80,
                    //     color: AppColors.primary,
                    //     padding: const EdgeInsets.symmetric(horizontal: 12),
                    //     child:
                    //     Row(
                    //         mainAxisAlignment: isExpanded
                    //             ? MainAxisAlignment.start
                    //             : MainAxisAlignment.center,
                    //         children: [
                    //           // const Icon(Icons.store_outlined,
                    //           //     color: Colors.white, size: 28),
                    //           // Show business name only when expanded
                    //           if (isExpanded) ...[
                    //             const SizedBox(width: 12),
                    //             Expanded(
                    //                 child: Column(
                    //                     mainAxisAlignment: MainAxisAlignment.center,
                    //                     crossAxisAlignment: CrossAxisAlignment.start,
                    //                     children: [
                    //                   Text(bizName,
                    //                       style: const TextStyle(
                    //                           color: Colors.white,
                    //                           fontSize: 14,
                    //                           fontWeight: FontWeight.bold),
                    //                       overflow: TextOverflow.ellipsis,
                    //                       maxLines: 1),
                    //                   const Text('TradeFlow',
                    //                       style: TextStyle(
                    //                           color: Colors.white60, fontSize: 11)),
                    //                 ])),
                    //           ],
                    //         ]),
                    //         ),

                    // ── NAV ITEMS ─────────────────────────────────────────────
                    Expanded(
                        child: ListView(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            children: visibleTabs.asMap().entries.map((entry) {
                              final i = entry.key;
                              final tab = entry.value;
                              final isSelected = i == selectedIndex;

                              return Tooltip(
                                  // Show tooltip with label when collapsed
                                  // so user knows what each icon does
                                  message: isExpanded ? '' : tab.label,
                                  preferBelow: false,
                                  waitDuration:
                                      const Duration(milliseconds: 500),
                                  child: InkWell(
                                      onTap: () => context.go(tab.path),
                                      borderRadius: BorderRadius.circular(8),
                                      child: AnimatedContainer(
                                        width: isExpanded ? 240 : 70,
                                        curve: Curves.easeInOut,
                                        duration:
                                            const Duration(milliseconds: 200),
                                        margin: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 2),
                                        padding: EdgeInsets.symmetric(
                                            horizontal: isExpanded ? 12 : 0,
                                            vertical: 10),
                                        decoration: BoxDecoration(
                                            // Highlight selected item
                                            color: isSelected
                                                ? AppColors.primary
                                                    .withValues(alpha: 0.12)
                                                : Colors.transparent,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            // Left accent border for selected item
                                            border: isSelected
                                                ? const Border(
                                                    left: BorderSide(
                                                        color: AppColors.border,
                                                        width: 3),
                                                    // right: BorderSide(
                                                    //     color: AppColors.border,
                                                    //     width: 1),
                                                    // bottom: BorderSide(
                                                    //     color: AppColors.border,
                                                    //     width: 3),
                                                  )
                                                : null),
                                        clipBehavior: Clip.hardEdge,
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          child: SizedBox(
                                            // width: isExpanded ? 240 : 70,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 16),
                                              child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  mainAxisAlignment: isExpanded
                                                      ? MainAxisAlignment.start
                                                      : MainAxisAlignment
                                                          .center,
                                                  children: [
                                                    // Icon — always visible
                                                    Icon(
                                                        isSelected
                                                            ? tab.activeIcon
                                                            : tab.icon,
                                                        size: 22,
                                                        color: isSelected
                                                            ? AppColors.surface
                                                            : Colors.white),
                                                    // show label — only when expanded
                                                    if (isExpanded) ...[
                                                      const SizedBox(width: 20),
                                                      Flexible(
                                                          child: Text(tab.label,
                                                              style: TextStyle(
                                                                  fontSize: 13,
                                                                  fontWeight: isSelected
                                                                      ? FontWeight
                                                                          .bold
                                                                      : FontWeight
                                                                          .normal,
                                                                  color: isSelected
                                                                      ? AppColors
                                                                          .surface
                                                                      : Colors
                                                                          .grey
                                                                          .shade500),
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis)),
                                                    ],
                                                  ]),
                                            ),
                                          ),
                                        ),
                                      )));
                            }).toList())),

                    // ── SIDEBAR FOOTER ────────────────────────────────────────
                    const Divider(height: 1),
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: isExpanded
                            ? Text('TradeFlow v1.0',
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey.shade400))
                            : Icon(Icons.info_outline,
                                size: 16, color: Colors.grey.shade400)),
                  ])),

              // ── VERTICAL DIVIDER ────────────────────────────────────────────
              const VerticalDivider(width: 1, thickness: 1),

              // ── MAIN CONTENT AREA ───────────────────────────────────────────
              // Expands to fill remaining space beside the sidebar
              Expanded(child: child),
            ]),
          )
        : Scaffold(
            // ── APP BAR ────────────────────────────────────────────────────────
            appBar: AppBar(
              title: Text(bizName),
              // Hamburger icon opens/closes drawer
              leading: Builder(
                  builder: (ctx) => IconButton(
                        icon: const Icon(Icons.menu),
                        tooltip: 'Navigation Menu',
                        onPressed: () => Scaffold.of(ctx).openDrawer(),
                      )),
              actions: [
                // Show toggle button only on mobile — switches back to bottom tabs
                // if (!isWideScreen)
                IconButton(
                  icon: const Icon(Icons.tab_outlined),
                  tooltip: 'Switch to Bottom Tabs',
                  onPressed: () =>
                      ref.read(navLayoutProvider.notifier).state = false,
                ),
                IconButton(
                    icon: const Icon(Icons.switch_access_shortcut),
                    tooltip: 'Switch Business account',
                    onPressed: () => _showBusinessPicker(context, ref)),
                IconButton(
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () => context.push(AppRoutes.profile)),
                IconButton(
                    icon: const Icon(Icons.logout),
                    tooltip: 'Log out',
                    onPressed: () async {
                      final confirmLogout = await onWillPop(context,
                          'Logging out', 'Are you sure you want to log out?');
                      if (confirmLogout == true) {
                        _logout(context, ref);
                      }
                    }),
              ],
            ),

            // ── SIDE DRAWER ────────────────────────────────────────────────────
            drawer: SafeArea(
              child: Drawer(
                width: 280,
                child: Column(children: [
                  // Drawer header with business name
                  // DrawerHeader(
                  //     decoration: BoxDecoration(color: AppColors.primary),
                  //     child: Column(
                  //         crossAxisAlignment: CrossAxisAlignment.start,
                  //         mainAxisAlignment: MainAxisAlignment.end,
                  //         children: [
                  //           const Icon(Icons.store_outlined,
                  //               color: Colors.white, size: 36),
                  //           const SizedBox(height: 8),
                  //           Text(bizName,
                  //               style: const TextStyle(
                  //                   color: Colors.white,
                  //                   fontSize: 20,
                  //                   fontWeight: FontWeight.bold)),
                  //           const Text('TradeFlow',
                  //               style: TextStyle(
                  //                   color: Colors.white60, fontSize: 12)),
                  //         ])),

                  // Navigation items
                  Expanded(
                      child: ListView(
                    padding: EdgeInsets.zero,
                    children: visibleTabs.asMap().entries.map((entry) {
                      final i = entry.key;
                      final tab = entry.value;
                      final isSelected = i == selectedIndex;
                      return ListTile(
                        // Highlight selected item
                        tileColor: isSelected
                            ? AppColors.primary.withValues(alpha: 0.1)
                            : null,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 2),
                        leading: Icon(isSelected ? tab.activeIcon : tab.icon,
                            color: isSelected
                                ? AppColors.primary
                                : Colors.grey.shade600),
                        title: Text(tab.label,
                            style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? AppColors.primary
                                    : Colors.black87)),
                        // Left accent bar for selected item
                        selected: isSelected,
                        selectedColor: AppColors.primary,
                        onTap: () {
                          // Close drawer then navigate
                          Navigator.of(context).pop();
                          context.go(tab.path);
                        },
                      );
                    }).toList(),
                  )),

                  // Bottom section — version or extra info
                  const Divider(),
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('TradeFlow v1.0',
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade400))),
                ]),
              ),
            ),

            // Main content
            body: child,
          );
  }
}

// ── BOTTOM TAB LAYOUT (Mobile default) ───────────────────────────────────────
class _BottomTabLayout extends ConsumerWidget {
  final Widget child;
  final String bizName;
  final List<_Tab> visibleTabs;
  final int selectedIndex;
  final WidgetRef ref;

  const _BottomTabLayout({
    required this.child,
    required this.bizName,
    required this.visibleTabs,
    required this.selectedIndex,
    required this.ref,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      // ── APP BAR ────────────────────────────────────────────────────────
      appBar: AppBar(
        title: Text(bizName),
        actions: [
          // Toggle button — switches to drawer/sidebar view
          IconButton(
            icon: const Icon(Icons.view_sidebar_outlined),
            tooltip: 'Switch to Side Drawer',
            onPressed: () => ref.read(navLayoutProvider.notifier).state = true,
          ),
          IconButton(
              icon: const Icon(Icons.account_circle_outlined),
              onPressed: () => context.push(AppRoutes.profile)),
          IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Log out',
              onPressed: () async {
                final confirmLogout = await onWillPop(context, 'Logging out',
                    'Are you sure you want to log out?');
                if (confirmLogout == true) {
                  _logout(context, ref);
                }
              }),
        ],
      ),

      // Main content
      body: child,

      // ── SCROLLABLE BOTTOM TAB BAR ───────────────────────────────────────
      // Custom scrollable bottom nav — NavigationBar does not scroll
      // Shows all tabs without crowding even with 6-7 items
      bottomNavigationBar: visibleTabs.isEmpty
          ? null
          : _ScrollableBottomNav(
              tabs: visibleTabs,
              selectedIndex: selectedIndex,
              onTap: (i) => context.go(visibleTabs[i].path),
            ),
    );
  }
}

// ── SCROLLABLE BOTTOM NAVIGATION BAR ─────────────────────────────────────────
// Custom widget because Flutter's NavigationBar does not support scrolling
// Each tab has an icon + label, selected tab highlighted with primary color
class _ScrollableBottomNav extends StatelessWidget {
  final List<_Tab> tabs;
  final int selectedIndex;
  final void Function(int) onTap;

  const _ScrollableBottomNav({
    required this.tabs,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
        height: 64,
        decoration: BoxDecoration(color: AppColors.surface, boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, -2)),
        ]),
        child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal, // ← enables horizontal scroll
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                  children: tabs.asMap().entries.map((entry) {
                final i = entry.key;
                final tab = entry.value;
                final isSelected = i == selectedIndex;

                return GestureDetector(
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      // Selected tab gets a wider pill background
                      // Unselected tabs are narrower icon-only
                      width: isSelected ? 100 : 64,
                      height: 52,
                      margin: const EdgeInsets.symmetric(
                          horizontal: 2, vertical: 4),
                      decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12)),
                      clipBehavior: Clip.hardEdge,
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(isSelected ? tab.activeIcon : tab.icon,
                                size: 22,
                                color: isSelected
                                    ? AppColors.primary
                                    : Colors.grey.shade500),
                            const SizedBox(height: 3),
                            Text(
                              tab.label,
                              style: TextStyle(
                                  fontSize: isSelected ? 10 : 9,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: isSelected
                                      ? AppColors.primary
                                      : Colors.grey.shade500),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ])),
                );
              }).toList()),
            )));
  }
}

// ── SHARED LOGOUT FUNCTION ────────────────────────────────────────────────────
Future<void> _logout(BuildContext context, WidgetRef ref) async {
  final user = ref.read(currentAppUserProvider).asData?.value;
  final bizId = ref.read(activeBusinessProvider).asData?.value?.id ?? '';

  if (user != null) {
    await ref
        .read(auditServiceProvider)
        .logLogout(userId: user.id, userName: user.name, businessId: bizId);
  }
  await ref.read(loginNotifierProvider.notifier).signOut();
}

void _showCustomHeightDrawer(BuildContext context) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: "Drawer",
    barrierColor: Colors.black54, // Dim background
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (context, animation, secondaryAnimation) {
      return Align(
        alignment: Alignment.topLeft, // Change to Alignment.topCenter or Left
        child: Container(
          width: MediaQuery.of(context).size.width * 0.75, // 75% width
          height: 400, // <--- SET YOUR CUSTOM REDUCED HEIGHT HERE
          margin: const EdgeInsets.only(
              top: 56, left: 0), // Offset below AppBar if needed
          child: Material(
            color: Colors.white,
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const DrawerHeader(
                  child: Text('Custom Height Drawer'),
                ),
                ListTile(
                  leading: const Icon(Icons.home),
                  title: const Text('Home'),
                  onTap: () => Navigator.pop(context),
                ),
                ListTile(
                  leading: const Icon(Icons.settings),
                  title: const Text('Settings'),
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      // Slide-in animation from the left
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(-1.0, 0.0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      );
    },
  );
}

// import 'package:flutter/material.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:go_router/go_router.dart';
// import 'package:tradeflow/shared/models/permission.dart';
// import '../../core/constants/permission_keys.dart';
// import '../../core/di/repository_providers.dart';
// import '../../core/router/app_router.dart';
// import '../../core/theme/app_colors.dart';
// import '../../features/admin/application/permission_providers.dart';
// import '../../features/auth/application/auth_providers.dart' as auth_providers;
// import '../../features/business/application/business_providers.dart'
//     as business_providers;
// import 'package:riverpod_annotation/riverpod_annotation.dart';

// class _Tab {
//   final String path, label, screenKey;
//   final IconData icon, activeIcon;
//   const _Tab(
//       {required this.path,
//       required this.label,
//       required this.screenKey,
//       required this.icon,
//       required this.activeIcon});
// }

// const _allTabs = [
//   _Tab(
//       path: AppRoutes.dashboard,
//       label: 'Home',
//       screenKey: AppScreenKeys.dashboard,
//       icon: Icons.home_outlined,
//       activeIcon: Icons.home_rounded),
//   _Tab(
//       path: AppRoutes.catalog,
//       label: 'Catalog',
//       screenKey: AppScreenKeys.catalog, // add this key to AppScreenKeys
//       icon: Icons.storefront_outlined,
//       activeIcon: Icons.storefront_rounded),
//   _Tab(
//       path: AppRoutes.inventory,
//       label: 'Inventory',
//       screenKey: AppRoutes.inventory,
//       icon: Icons.inventory_2_outlined,
//       activeIcon: Icons.inventory_2_rounded),
//   _Tab(
//       path: AppRoutes.customers,
//       label: 'Customers',
//       screenKey: AppRoutes.customers,
//       icon: Icons.people_outline,
//       activeIcon: Icons.people_rounded),
//   _Tab(
//       path: AppRoutes.invoices,
//       label: 'Invoices',
//       screenKey: AppScreenKeys.invoices,
//       icon: Icons.receipt_outlined,
//       activeIcon: Icons.receipt_rounded),
//   _Tab(
//       path: AppRoutes.reports,
//       label: 'Reports',
//       screenKey: AppScreenKeys.reports,
//       icon: Icons.bar_chart_outlined,
//       activeIcon: Icons.bar_chart_rounded),
//   _Tab(
//       path: AppRoutes.admin,
//       label: 'Settings',
//       screenKey: AppScreenKeys.admin,
//       icon: Icons.settings_outlined,
//       activeIcon: Icons.settings_rounded),
// ];

// class AppShell extends ConsumerWidget {
//   final Widget child;
//   const AppShell({super.key, required this.child});
//   @override
//   Widget build(BuildContext context, WidgetRef ref) {
//     final bizAsync = ref.watch(business_providers.activeBusinessProvider);
//     final bizName = bizAsync.valueOrNull?.name ?? 'TradeFlow';

// //Filter tabs by current user's view permissions

//     final perms = ref.watch(currentRolePermissionsProvider).asData?.value;
//     final visibleTabs = _allTabs.where((tab) {
//       if (perms == null) {
//         return true;
//       } //return tab.screenKey == AppScreenKeys.dashboard;
//       return perms.canView(tab.screenKey);
//     }).toList();

// // Selected tab index — safe calculation
//     final location = GoRouterState.of(context).matchedLocation;
//     // Step 1: try exact match first
//     int selected = visibleTabs.indexWhere((t) => location.startsWith(t.path));
// // Step 2: if no exact match, try prefix match
//     // BUT skip single-character paths like '/' to avoid false matches
//     if (selected < 0) {
//       selected = visibleTabs.indexWhere(
//         (t) => t.path.length > 1 && location.startsWith(t.path),
//       );
//     }
//     // Step 3: if still no match (e.g. /profile, /upgrade, /admin/users)
//     // default to 0 — never pass a negative value to NavigationBar
//     if (selected < 0) selected = 0;

//     return Scaffold(
//       appBar: AppBar(
//         title: Text(bizName),
//         actions: [
//           IconButton(
//             onPressed: () => context.push(AppRoutes.profile),
//             icon: const Icon(Icons.account_circle_outlined),
//           ),
//           IconButton(
//             icon: const Icon(Icons.logout),
//             tooltip: 'Log out',
//             onPressed: () async {
//               //Audit layer : log logout before signing out
//               //if we signout first audit write may fail
//               final user =
//                   ref.read(auth_providers.currentAppUserProvider).asData?.value;
//               final biz =
//                   ref.read(business_providers.activeBusinessIdProvider) ?? '';
//               if (user != null) {
//                 await ref.read(auditServiceProvider).logLogout(
//                       userId: user.id,
//                       userName: user.name,
//                       businessId: biz.toString(),
//                     );
//               }
//               //signout after audit is confirmed written
//               await ref
//                   .read(auth_providers.loginNotifierProvider.notifier)
//                   .signOut();
//               //GoRouter redirect handles navigation to /login
//             },
//           ),
//         ],
//       ),
//       body: child,
//       bottomNavigationBar: visibleTabs.length < 2
//           ? null
//           : NavigationBar(
//               selectedIndex: selected,
//               backgroundColor: AppColors.surface,
//               indicatorColor: AppColors.primary.withValues(alpha: 0.12),
//               labelBehavior:
//                   NavigationDestinationLabelBehavior.onlyShowSelected,
//               onDestinationSelected: (i) => context.go(visibleTabs[i].path),
//               destinations: visibleTabs
//                   .map((t) => NavigationDestination(
//                         icon: Icon(t.icon),
//                         selectedIcon:
//                             Icon(t.activeIcon, color: AppColors.primary),
//                         label: t.label,
//                       ))
//                   .toList(),
//             ),
//     );
//   }
// }

}*/