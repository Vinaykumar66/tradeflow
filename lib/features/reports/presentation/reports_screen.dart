// Reports tab. Shows only the report groups the role may open
// (Permission Settings → GST REPORTS / STAFF ORDERS REPORT; owner/admin: all).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/shared/models/business.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/router/app_router.dart';
import '../../business/application/business_providers.dart';
import '../../purchase_orders/presentation/po_reports_screen.dart';
import '../../sales_orders/presentation/so_reports_screen.dart';
import '../application/report_access.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final canGst = ref.watch(reportAccessProvider(AppScreenKeys.reportsGst));
    final canStaff =
        ref.watch(reportAccessProvider(AppScreenKeys.reportsStaff)) &&
            (biz?.isRestaurant ?? false); // staff report is for hotels
    // Purchase order reports: each has its own switch; the tile shows when
    // at least one is allowed, the screen shows only the allowed ones
    final canPo =
        kPoReportKeys.any((k) => ref.watch(reportAccessProvider(k)));
    // Sales order reports: same rule as the PO reports
    final canSo =
        kSoReportKeys.any((k) => ref.watch(reportAccessProvider(k)));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xF0FFFFFF),
        title: const Text(style: TextStyle(color: Colors.black), 'Reports'),
      ),
      body: ListView(children: [
        if (canGst) ...[
          _section(context, 'GST'),
          ListTile(
              leading: const Icon(Icons.gavel_outlined),
              title: const Text('GST Compliance'),
              subtitle: const Text('GSTR-1, HSN Summary, GSTR-3B'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.gstCompliance)),
        ],
        if (canStaff) ...[
          _section(context, 'Staff'),
          ListTile(
              leading: const Icon(Icons.leaderboard_outlined),
              title: const Text('Staff orders report'),
              subtitle: const Text('Orders by waiter, table and date'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.staffOrdersReport)),
        ],
        if (canPo) ...[
          _section(context, 'Purchasing'),
          ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: const Text('Purchase order reports'),
              subtitle: const Text(
                  'Open POs, pending deliveries, received not billed, by vendor'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const PoReportsScreen()))),
        ],
        if (canSo) ...[
          _section(context, 'Sales'),
          ListTile(
              leading: const Icon(Icons.shopping_bag_outlined),
              title: const Text('Sales order reports'),
              subtitle: const Text(
                  'Open SOs, pending invoicing, pending ordering, by customer'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const SoReportsScreen()))),
        ],
        // [kept from before] if (!canGst && !canStaff)
        // [kept from before] if (!canGst && !canStaff && !canPo)
        if (!canGst && !canStaff && !canPo && !canSo)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'No reports are allowed for your role.\n'
              'Ask the owner or admin to allow them in Permission Settings.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ),
      ]),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(title.toUpperCase(),
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: Colors.grey, fontWeight: FontWeight.w600)),
      );
}

// ↓↓ [kept from before] old screen (one GST tile, no permission check)
// import 'package:flutter/material.dart';
// import 'package:go_router/go_router.dart';
// import '../../../core/router/app_router.dart';
//
// class ReportsScreen extends StatelessWidget {
//   const ReportsScreen({super.key});
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         backgroundColor: Color(0xF0FFFFFF),
//         title: const Text(style: TextStyle(color: Colors.black), 'Reports'),
//       ),
//       body: ListTile(
//           leading: const Icon(Icons.gavel_outlined),
//           title: const Text('GST Compliance'),
//           subtitle: const Text('GSTR-1, HSN Summary, GSTR-3B'),
//           trailing: const Icon(Icons.chevron_right),
//           onTap: () => context.push(AppRoutes.gstCompliance)),
//
//       // Center(
//       //   child: Text('Reports - coming soon'),
//     );
//   }
// }
// ↑↑ [kept from before] end
