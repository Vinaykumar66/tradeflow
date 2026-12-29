import 'package:flutter/material.dart';
import 'package:tradeflow/core/constants/permission_keys.dart';
import 'package:tradeflow/core/router/app_router.dart';
import 'side_nav.dart';

// THE list of tabs. The side menu, bottom tabs, page search, the old shell
// (_allTabs) and kTabPaths (active_tab.dart) all read it: add a new tab here
// only. Order = standard order; users can rearrange it in Profile → Display.
final kNavEntries = <NavEntry>[
  NavEntry(
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      path: AppRoutes.dashboard,
      screenKey: AppScreenKeys.dashboard),
  NavEntry(
      label: 'Invoices',
      icon: Icons.receipt_outlined,
      activeIcon: Icons.receipt_rounded,
      path: AppRoutes.invoices,
      screenKey: AppScreenKeys.invoices),
  NavEntry(
      label: 'Sales Orders',
      icon: Icons.shopping_bag_outlined,
      activeIcon: Icons.shopping_bag,
      path: AppRoutes.salesOrders,
      screenKey: AppScreenKeys.salesOrders),
  NavEntry(
      label: 'Tables & KOT',
      icon: Icons.table_restaurant_outlined,
      activeIcon: Icons.table_restaurant,
      path: AppRoutes.kot,
      screenKey: AppScreenKeys.kot,
      restaurantOnly: true),
  NavEntry(
      label: 'Customers',
      icon: Icons.people_outline,
      activeIcon: Icons.people_rounded,
      path: AppRoutes.customers,
      screenKey: AppScreenKeys.customers),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Catalog',
      icon: Icons.category_outlined,
      activeIcon: Icons.category_rounded,
      path: AppRoutes.catalog,
      screenKey: AppScreenKeys.catalog),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Inventory',
      icon: Icons.inventory_2_outlined,
      activeIcon: Icons.inventory_2_rounded,
      path: AppRoutes.inventory,
      screenKey: AppScreenKeys.inventory),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Purchase bills',
      icon: Icons.local_shipping_outlined,
      activeIcon: Icons.local_shipping,
      path: AppRoutes.purchases,
      screenKey: AppScreenKeys.purchases),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Purchase Orders',
      icon: Icons.assignment_outlined,
      activeIcon: Icons.assignment,
      path: AppRoutes.purchaseOrders,
      screenKey: AppScreenKeys.purchaseOrders),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Goods Receipt',
      icon: Icons.move_to_inbox_outlined,
      activeIcon: Icons.move_to_inbox,
      path: AppRoutes.goodsReceipts,
      screenKey: AppScreenKeys.goodsReceipts),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Vendors',
      icon: Icons.storefront_outlined,
      activeIcon: Icons.storefront_rounded,
      path: AppRoutes.vendors,
      screenKey: AppScreenKeys.vendors),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Reports',
      icon: Icons.bar_chart_outlined,
      activeIcon: Icons.bar_chart_rounded,
      path: AppRoutes.reports,
      screenKey: AppScreenKeys.reports),
  NavEntry(
      // section: 'WORKSPACE',
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      path: AppRoutes.admin,
      screenKey: AppScreenKeys.admin),
];

// Pages that are not tabs but can be found with the page search
final kExtraSearchPages = <NavEntry>[
  NavEntry(
      label: 'GST Compliance',
      icon: Icons.gavel_outlined,
      path: AppRoutes.gstCompliance,
      screenKey: AppScreenKeys.reports,
      reportKey: AppScreenKeys.reportsGst),
  NavEntry(
      label: 'Staff orders report',
      icon: Icons.insights_outlined,
      path: AppRoutes.staffOrdersReport,
      screenKey: AppScreenKeys.reports,
      reportKey: AppScreenKeys.reportsStaff,
      restaurantOnly: true),
  NavEntry(
      label: 'Business Settings',
      icon: Icons.store_outlined,
      path: AppRoutes.businessSettings,
      screenKey: AppScreenKeys.admin,
      ownerAdminOnly: true),
  NavEntry(
      label: 'Number Ranges',
      icon: Icons.pin_outlined,
      path: AppRoutes.numberRanges,
      screenKey: AppScreenKeys.admin,
      ownerAdminOnly: true),
  NavEntry(
      label: 'Permission Settings',
      icon: Icons.lock_outline,
      path: AppRoutes.permissionSettings,
      screenKey: AppScreenKeys.admin,
      ownerAdminOnly: true),
  NavEntry(
      label: 'Team members',
      icon: Icons.group_outlined,
      path: AppRoutes.manageTeamMembers,
      screenKey: AppScreenKeys.admin,
      ownerAdminOnly: true),
  NavEntry(
      label: 'Tax codes',
      icon: Icons.percent,
      path: AppRoutes.taxCodes,
      screenKey: AppScreenKeys.admin,
      ownerAdminOnly: true),
  NavEntry(
      label: 'Printing & templates',
      icon: Icons.print_outlined,
      path: AppRoutes.printSettings,
      screenKey: AppScreenKeys.admin,
      ownerAdminOnly: true),
];

// ↓↓ [kept from before] list with groups, some tabs were missing
// final kNavEntries = <NavEntry>[
//   NavEntry(
//       label: 'Home',
//       icon: Icons.home_outlined,
//       activeIcon: Icons.home_rounded,
//       path: AppRoutes.dashboard,
//       screenKey: AppScreenKeys.dashboard),
//   NavEntry(
//       label: 'Invoices',
//       icon: Icons.receipt_outlined,
//       activeIcon: Icons.receipt_rounded,
//       path: AppRoutes.invoices,
//       screenKey: AppScreenKeys.invoices),
//   NavEntry(
//       label: 'Customers',
//       icon: Icons.people_outline,
//       activeIcon: Icons.people_rounded,
//       path: AppRoutes.customers,
//       screenKey: AppScreenKeys.customers),
//   NavEntry(
//       section: 'WORKSPACE',
//       label: 'Catalog',
//       icon: Icons.category_outlined,
//       activeIcon: Icons.category_rounded,
//       path: AppRoutes.catalog,
//       screenKey: AppScreenKeys.catalog),
//   NavEntry(
//       section: 'WORKSPACE',
//       label: 'Inventory',
//       icon: Icons.inventory_2_outlined,
//       activeIcon: Icons.inventory_2_rounded,
//       path: AppRoutes.inventory,
//       screenKey: AppScreenKeys.inventory),
//   NavEntry(
//       section: 'WORKSPACE',
//       label: 'Purchases',
//       icon: Icons.local_shipping_outlined,
//       activeIcon: Icons.local_shipping,
//       screenKey: AppScreenKeys.purchases,
//       children: [
//         NavEntry(
//             label: 'Purchase bills',
//             icon: Icons.description_outlined,
//             path: AppRoutes.purchases,
//             screenKey: AppScreenKeys.purchases),
//         NavEntry(
//             label: 'Vendors',
//             icon: Icons.store_outlined,
//             path: AppRoutes.vendors,
//             screenKey: AppScreenKeys.purchases),
//       ]),
//   NavEntry(
//       section: 'WORKSPACE',
//       label: 'Reports',
//       icon: Icons.bar_chart_outlined,
//       activeIcon: Icons.bar_chart_rounded,
//       screenKey: AppScreenKeys.reports,
//       children: [
//         NavEntry(
//             label: 'Reports',
//             icon: Icons.insights_outlined,
//             path: AppRoutes.reports,
//             screenKey: AppScreenKeys.reports),
//         NavEntry(
//             label: 'GST Compliance',
//             icon: Icons.gavel_outlined,
//             path: AppRoutes.gstCompliance,
//             screenKey: AppScreenKeys.reports),
//       ]),
//   NavEntry(
//       section: 'WORKSPACE',
//       label: 'Settings',
//       icon: Icons.settings_outlined,
//       activeIcon: Icons.settings_rounded,
//       path: AppRoutes.admin,
//       screenKey: AppScreenKeys.admin),
// ];
// ↑↑ end

// import 'package:flutter/material.dart';
// import 'package:tradeflow/core/constants/permission_keys.dart';
// import 'package:tradeflow/core/router/app_router.dart';
// import 'side_nav.dart';

// final kNavEntries = <NavEntry>[
//   const NavEntry(
//       label: 'Dashboard',
//       icon: Icons.dashboard_outlined,
//       activeIcon: Icons.dashboard,
//       path: AppRoutes.dashboard,
//       screenKey: AppScreenKeys.dashboard),
//   const NavEntry(
//       label: 'Customers',
//       icon: Icons.people_outline,
//       activeIcon: Icons.people,
//       path: AppRoutes.customers,
//       screenKey: AppScreenKeys.customers),
//   const NavEntry(
//       label: 'Invoices',
//       icon: Icons.receipt_long_outlined,
//       activeIcon: Icons.receipt_long,
//       path: AppRoutes.invoices,
//       screenKey: AppScreenKeys.invoices),
//   const NavEntry(
//       section: 'WORKSPACE',
//       label: 'Catalog',
//       icon: Icons.inventory_2_outlined,
//       activeIcon: Icons.inventory_2,
//       path: AppRoutes.inventory,
//       screenKey: AppScreenKeys.inventory),
//   const NavEntry(
//       section: 'WORKSPACE',
//       label: 'Purchases',
//       icon: Icons.local_shipping_outlined,
//       activeIcon: Icons.local_shipping,
//       screenKey: AppScreenKeys.purchases,
//       children: [
//         const NavEntry(
//             label: 'Purchase bills',
//             icon: Icons.description_outlined,
//             path: AppRoutes.purchases,
//             screenKey: AppScreenKeys.purchases),
//         const NavEntry(
//             label: 'Vendors',
//             icon: Icons.store_outlined,
//             path: AppRoutes.vendors,
//             screenKey: AppScreenKeys.purchases),
//       ]),
//   const NavEntry(
//       section: 'WORKSPACE',
//       label: 'Reports',
//       icon: Icons.bar_chart_outlined,
//       activeIcon: Icons.bar_chart,
//       screenKey: AppScreenKeys.reports,
//       children: [
//         const NavEntry(
//             label: 'Reports',
//             icon: Icons.insights_outlined,
//             path: AppRoutes.reports,
//             screenKey: AppScreenKeys.reports),
//         const NavEntry(
//             label: 'GST Compliance',
//             icon: Icons.gavel_outlined,
//             path: AppRoutes.gstCompliance,
//             screenKey: AppScreenKeys.reports),
//       ]),
//   const NavEntry(
//       section: 'WORKSPACE',
//       label: 'Admin Settings',
//       icon: Icons.settings_outlined,
//       activeIcon: Icons.settings,
//       path: AppRoutes.admin,
//       screenKey: AppScreenKeys.admin),
// ];
