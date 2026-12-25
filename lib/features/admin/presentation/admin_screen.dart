import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/admin/presentation/change_log_admin_tile.dart';
import '../../../shared/models/business.dart';
import '../../business/application/business_providers.dart';
import 'billing_options_screen.dart';
import '../application/permission_providers.dart';
import '../../auth/application/auth_providers.dart';
import 'restaurant_tables_screen.dart';
import 'roles_screen.dart';
// import '../../reports/presentation/staff_orders_report_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import 'permission_config_screen.dart';

// ↓↓ [kept from before] old code, replaced below – safe to delete later
// [kept from before] class AdminScreen extends StatelessWidget {
// ↑↑ [kept from before] end
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  // Opens a screen on top of Admin (no router change needed)
  void _open(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] Widget build(BuildContext context) {
  // ↑↑ [kept from before] end
  Widget build(BuildContext context, WidgetRef ref) {
    final isRestaurant =
        ref.watch(activeBusinessProvider).asData?.value?.isRestaurant ?? false;
    // Owner and admin only (D-28)
    final fullAccess = isFullAccessRole(
        ref.watch(currentMemberProvider).asData?.value?.roleValue);
    return Scaffold(
      appBar: AppBar(
        iconTheme: const IconThemeData(color: Color(0xFF2F4F4F)),
        backgroundColor: Color(0xF0FFFFFF),
        title: const Text(style: TextStyle(color: Colors.black), 'Admin'),
      ),
      body: ListView(
        children: [
          // ListTile(
          //   leading: const Icon(Icons.admin_panel_settings_outlined),
          //   title: const Text('Permission Settings'),
          //   subtitle: const Text('Control what each role can see and do'),
          //   trailing: const Icon(Icons.chevron_right),
          //   onTap: () => Navigator.push(
          //       context,
          //       MaterialPageRoute(
          //           builder: (_) => const PermissionConfigScreen())),
          // ),
          // Owner/admin only (waiters saw Manage Businesses before)
          if (fullAccess) ...[
            ListTile(
              leading: const Icon(Icons.security_outlined),
              title: const Text('Permission Settings'),
              subtitle: const Text('Control what each role can access'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => !kIsWeb
                  ? ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                          'This feature is available only on web. Please use web app to access this feature.'),
                      backgroundColor: AppColors.error,
                      behavior: SnackBarBehavior.floating))
                  : context.push(AppRoutes.permissionSettings),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.percent_outlined),
              title: const Text('Tax config'),
              subtitle: const Text('Configure tax codes'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.taxCodes),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.tag_outlined),
              title: const Text('Number Ranges'),
              subtitle: const Text('Codes for customers, vendors and products'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.numberRanges),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.business_outlined),
              title: const Text('Manage Businesses'),
              subtitle: const Text('Manage Business information and settings'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.businessSettings),
            ),
            const Divider(),
          ], // end: owner/admin only (permissions, tax, number ranges, businesses)
          ListTile(
            leading: const Icon(Icons.print_rounded),
            title: const Text('Configure default printer'),
            subtitle: const Text(
                'Set up default printer for printing invoices and receipts'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(AppRoutes.printerSettings),
          ),
          const Divider(),
          // Owner/admin only: a waiter or cashier must never manage the team,
          // roles, billing options or tables, even if Admin is allowed for them.
          if (fullAccess) ...[
            ListTile(
              leading: const Icon(Icons.group_outlined),
              title: const Text('Manage Team members'),
              subtitle: const Text('Modify team member roles and permissions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.manageTeamMembers),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Roles'),
              subtitle: const Text(
                  'Create roles such as waiter, cashier, store keeper'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, const RolesScreen()),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.tune_outlined),
              title: const Text('Billing options'),
              subtitle: Text(isRestaurant
                  ? 'Business type, tips, ITC, GST on food, KOT, waiter'
                  : 'Business type, tips, input tax credit'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, const BillingOptionsScreen()),
            ),
            const Divider(),
            // Purchase Orders: chart of accounts for PO lines and charges (D-44)
            ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: const Text('GL accounts'),
              subtitle:
                  const Text('Expense and asset accounts for purchase orders'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.glAccounts),
            ),
            const Divider(),
            if (isRestaurant) ...[
              ListTile(
                leading: const Icon(Icons.table_restaurant_outlined),
                title: const Text('Tables'),
                subtitle: const Text('Fixed list of tables for KOT'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, const RestaurantTablesScreen()),
              ),
              const Divider(),
              // Staff assessment: orders per waiter / table / day
              // ListTile(
              //   leading: const Icon(Icons.leaderboard_outlined),
              //   title: const Text('Staff orders report'),
              //   subtitle: const Text('Orders by waiter, table and date'),
              //   trailing: const Icon(Icons.chevron_right),
              //   onTap: () => _open(context, const StaffOrdersReportScreen()),
              // ),
              // const Divider(),
            ],
          ], // end: owner/admin only (team, roles, billing, tables)
          ListTile(
              leading: const Icon(Icons.print_outlined),
              title: const Text('Printing & templates'),
              subtitle: const Text('Printer, design, messages, bank details'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.printSettings)),
          const Divider(),
          // ListTile(
          //   leading: const Icon(Icons.add_business_outlined),
          //   title: const Text('Add or Modify businesses'),
          //   subtitle: const Text('Add or Modify Businesses'),
          //   trailing: const Icon(Icons.chevron_right),
          //   onTap: () => context.push(AppRoutes.businessSettings),
          // ),
          const ChangeLogAdminTile(),
          // ListTile(
          //   leading: const Icon(Icons.history),
          //   title: const Text('Change log'),
          //   subtitle: const Text('Who changed what, and when'),
          //   trailing: const Icon(Icons.chevron_right),
          //   onTap: () => context.push(AppRoutes.changeLog),
          // ),
          const Divider(),
        ],
      ),
    );
  }
}
