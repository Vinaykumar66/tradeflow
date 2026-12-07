import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import 'permission_config_screen.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
          ListTile(
            leading: const Icon(Icons.print_rounded),
            title: const Text('Configure default printer'),
            subtitle: const Text(
                'Set up default printer for printing invoices and receipts'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(AppRoutes.printerSettings),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.group_outlined),
            title: const Text('Manage Team members'),
            subtitle: const Text('Modify team member roles and permissions'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(AppRoutes.manageTeamMembers),
          ),
          const Divider(),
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
          // const Divider(),
        ],
      ),
    );
  }
}
