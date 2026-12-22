import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart'; // NEW: ₹ + lakh format
import '../../../features/business/application/business_providers.dart';
import '../../../shared/models/purchase_bill.dart';
import '../../../core/utils/gst_period.dart';
import '../data/purchase_bill_repository.dart';
import '../../../core/constants/permission_keys.dart';
import '../../admin/application/permission_providers.dart';
import '../../purchase_orders/presentation/bill_against_po_screen.dart';

class PurchaseBillsScreen extends ConsumerStatefulWidget {
  const PurchaseBillsScreen({super.key});
  @override
  ConsumerState<PurchaseBillsScreen> createState() =>
      _PurchaseBillsScreenState();
}

class _PurchaseBillsScreenState extends ConsumerState<PurchaseBillsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  bool _showDeleted = false; // NEW (R-43): Active / Deleted switch

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // NEW: bring a bill back from Deleted
  Future<void> _restore(PurchaseBillListRow row) async {
    final ok = await showDialog<bool>(
        context: context,
        // FIX: pop the dialog with its own context (the screen's context popped
        // the page itself → "popped the last page" error)
        builder: (dCtx) => AlertDialog(
              title: const Text('Restore bill?'),
              content: Text(
                  '${row.docNumber ?? row.bill.billNumber} goes back to the active list. '
                  'Stock and the vendor balance are added again.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dCtx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(dCtx, true),
                    child: const Text('Restore')),
              ],
            ));
    if (ok != true) return;
    try {
      await PurchaseBillRepository().restore(row.bill.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Bill restored')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not restore: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final bizId = biz?.id;
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();
    // ASSUMPTION: Restore needs "create" on Purchases (same as posting a bill).
    // Change the action if your Permission Settings use another one.
    final canRestore = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchases, PermissionAction.create));

    return Scaffold(
      appBar: CustomAppBar(
        title: 'Purchase Bills',
        showBackButton: false,
        actions: [
          // Purchase Orders (D-42), only for roles that may see them
          if (ref.watch(hasScreenPermissionProvider(
              AppScreenKeys.purchases, PermissionAction.create)))
            IconButton(
                icon: const Icon(Icons.fact_check_outlined),
                tooltip: 'Bill against PO',
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const BillAgainstPoScreen()))),
          if (ref.watch(hasScreenPermissionProvider(
              AppScreenKeys.purchaseOrders, PermissionAction.view)))
            IconButton(
                icon: const Icon(Icons.assignment_outlined),
                tooltip: 'Purchase Orders',
                onPressed: () => context.push(AppRoutes.purchaseOrders)),
          IconButton(
              icon: const Icon(Icons.storefront_outlined),
              tooltip: 'Manage Vendors',
              onPressed: () => context.push(AppRoutes.vendors)),
        ],
        // AppBar(
        //   title: const Text('Purchase Bills'),
        //   actions: [
        //     IconButton(
        //         icon: const Icon(Icons.local_shippi  ng_outlined),
        //         tooltip: 'Manage Vendors',
        //         onPressed: () => context.push(AppRoutes.vendors)),
        //   ],
      ),
      body: DraggableFabArea(
        fab: FloatingActionButton.extended(
            onPressed: () => context.push(AppRoutes.createPurchaseBill),
            icon: const Icon(Icons.add),
            label: const Text('New Bill')),
        child: bizId == null
            ? const SizedBox.shrink()
            // NEW: list rows carry our doc number + deleted flag
            : StreamBuilder<List<PurchaseBillListRow>>(
                // Wide period — this screen browses history, not just
                // one GST return period like the compliance reports do.
                stream: PurchaseBillRepository().streamListRows(
                    bizId,
                    DateTime.now().subtract(const Duration(days: 365)),
                    DateTime.now()),
                builder: (context, snapshot) {
                  final all = (snapshot.data ?? [])
                      .where((r) => r.isDeleted == _showDeleted)
                      .toList();
                  final q = _query.toLowerCase();
                  // search: vendor's bill number OR our doc number
                  final filtered = q.isEmpty
                      ? all
                      : all
                          .where((r) =>
                              r.bill.billNumber.toLowerCase().contains(q) ||
                              (r.docNumber ?? '').toLowerCase().contains(q))
                          .toList();

                  final search = TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                          hintText: 'Search bill or doc number...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () => setState(() {
                                        _searchCtrl.clear();
                                        _query = '';
                                      }))
                              : null,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10))),
                      onChanged: (v) => setState(() => _query = v));
                  final filter = SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Active')),
                        ButtonSegment(
                            value: true,
                            icon: Icon(Icons.delete_outline),
                            label: Text('Deleted')),
                      ],
                      selected: {_showDeleted},
                      onSelectionChanged: (s) =>
                          setState(() => _showDeleted = s.first));

                  return Column(children: [
                    Padding(
                        padding: const EdgeInsets.all(12),
                        // wide screen: search + filter on one row; phone: two rows
                        child: LayoutBuilder(
                            builder: (context, c) => c.maxWidth >= 600
                                ? Row(children: [
                                    Expanded(child: search),
                                    const SizedBox(width: 12),
                                    filter,
                                  ])
                                : Column(children: [
                                    search,
                                    const SizedBox(height: 8),
                                    Align(
                                        alignment: Alignment.centerLeft,
                                        child: filter),
                                  ]))),
                    Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                    _showDeleted
                                        ? 'No deleted bills'
                                        : 'No purchase bills yet',
                                    style:
                                        const TextStyle(color: Colors.grey)))
                            : ListView.builder(
                                itemCount: filtered.length,
                                itemBuilder: (_, i) {
                                  final row = filtered[i];
                                  final bill = row.bill;
                                  final date =
                                      '${bill.billDate.day}/${bill.billDate.month}/${bill.billDate.year}';
                                  return Card(
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 4),
                                      child: ListTile(
                                          // title: OUR number; vendor's number below
                                          title: Text(
                                              row.docNumber ?? bill.billNumber,
                                              style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  color: row.isDeleted
                                                      ? Colors.grey
                                                      : null)),
                                          subtitle: Text(row.docNumber == null
                                              ? date
                                              : 'Vendor bill ${bill.billNumber} · $date'),
                                          trailing: row.isDeleted
                                              ? (canRestore
                                                  ? TextButton.icon(
                                                      icon: const Icon(
                                                          Icons.restore),
                                                      label:
                                                          const Text('Restore'),
                                                      onPressed: () =>
                                                          _restore(row))
                                                  : null)
                                              // [kept from before]
                                              // Text('Rs.${(bill.total / 100).toStringAsFixed(2)}', …)
                                              : Text(money(bill.total.round()),
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          AppColors.primary)),
                                          onTap: () => context.push(
                                              AppRoutes.purchases + '/detail',
                                              extra: bill)));
                                })),
                  ]);
                }),
      ),
      // floatingActionButton:
    );
  }
}

// ↓↓ [kept from before] old list body (vendor bill number only, no Deleted)
// : StreamBuilder<List<PurchaseBill>>(
//     stream: PurchaseBillRepository().streamForPeriod(
//         bizId,
//         DateTime.now().subtract(const Duration(days: 365)),
//         DateTime.now()),
//     builder: (context, snapshot) {
//       final all = snapshot.data ?? [];
//       final filtered = _query.isEmpty
//           ? all
//           : all
//               .where((b) => b.billNumber
//                   .toLowerCase()
//                   .contains(_query.toLowerCase()))
//               .toList();
//       return Column(children: [
//         Padding(… search TextField …),
//         Expanded(
//             child: filtered.isEmpty
//                 ? const Center(child: Text('No purchase bills yet', …))
//                 : ListView.builder(
//                     itemCount: filtered.length,
//                     itemBuilder: (_, i) {
//                       final bill = filtered[i];
//                       return Card(
//                           child: ListTile(
//                               title: Text(bill.billNumber, …),
//                               subtitle: Text('${bill.billDate.day}/${bill.billDate.month}/${bill.billDate.year}'),
//                               trailing: Text('Rs.${(bill.total / 100).toStringAsFixed(2)}', …),
//                               onTap: () => context.push(
//                                   AppRoutes.purchases + '/detail',
//                                   extra: bill)));
//                     })),
//       ]);
//     }),
// ↑↑ [kept from before] end
