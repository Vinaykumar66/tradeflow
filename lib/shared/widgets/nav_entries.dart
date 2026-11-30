import 'package:flutter/material.dart';
import 'package:tradeflow/core/constants/permission_keys.dart';
import 'package:tradeflow/core/router/app_router.dart';
import 'side_nav.dart';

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
      label: 'Customers',
      icon: Icons.people_outline,
      activeIcon: Icons.people_rounded,
      path: AppRoutes.customers,
      screenKey: AppScreenKeys.customers),
  NavEntry(
      section: 'WORKSPACE',
      label: 'Catalog',
      icon: Icons.category_outlined,
      activeIcon: Icons.category_rounded,
      path: AppRoutes.catalog,
      screenKey: AppScreenKeys.catalog),
  NavEntry(
      section: 'WORKSPACE',
      label: 'Inventory',
      icon: Icons.inventory_2_outlined,
      activeIcon: Icons.inventory_2_rounded,
      path: AppRoutes.inventory,
      screenKey: AppScreenKeys.inventory),
  NavEntry(
      section: 'WORKSPACE',
      label: 'Purchases',
      icon: Icons.local_shipping_outlined,
      activeIcon: Icons.local_shipping,
      screenKey: AppScreenKeys.purchases,
      children: [
        NavEntry(
            label: 'Purchase bills',
            icon: Icons.description_outlined,
            path: AppRoutes.purchases,
            screenKey: AppScreenKeys.purchases),
        NavEntry(
            label: 'Vendors',
            icon: Icons.store_outlined,
            path: AppRoutes.vendors,
            screenKey: AppScreenKeys.purchases),
      ]),
  NavEntry(
      section: 'WORKSPACE',
      label: 'Reports',
      icon: Icons.bar_chart_outlined,
      activeIcon: Icons.bar_chart_rounded,
      screenKey: AppScreenKeys.reports,
      children: [
        NavEntry(
            label: 'Reports',
            icon: Icons.insights_outlined,
            path: AppRoutes.reports,
            screenKey: AppScreenKeys.reports),
        NavEntry(
            label: 'GST Compliance',
            icon: Icons.gavel_outlined,
            path: AppRoutes.gstCompliance,
            screenKey: AppScreenKeys.reports),
      ]),
  NavEntry(
      section: 'WORKSPACE',
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      path: AppRoutes.admin,
      screenKey: AppScreenKeys.admin),
];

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
