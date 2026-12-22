import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/constants/permission_keys.dart';
import 'package:tradeflow/core/router/app_router.dart';
import 'package:tradeflow/core/utils/currency_formatter.dart';
import 'package:tradeflow/features/admin/application/permission_providers.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/vendors/application/vendor_providers.dart';
import 'package:tradeflow/shared/models/purchase_bill.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../data/purchase_bill_repository.dart';
import 'purchase_bill_guards.dart';

final purchaseBillProvider = FutureProvider.autoDispose
    .family<PurchaseBill?, String>(
        (ref, id) => PurchaseBillRepository().fetchWithItems(id));

/// NEW (R-43): when the bill was deleted (null = active)
final purchaseBillDeletedAtProvider = FutureProvider.autoDispose
    .family<DateTime?, String>(
        (ref, id) => PurchaseBillRepository().deletedAt(id));

class PurchaseBillDetailScreen extends ConsumerWidget {
  final String billId;
  const PurchaseBillDetailScreen({super.key, required this.billId});

  Future<void> _delete(BuildContext context, PurchaseBill bill) async {
    final repo = PurchaseBillRepository();
    try {
      final negative =
          await repo.productsGoingNegative(stockDelta(bill.items, const []));
      if (!context.mounted) return;
      if (!await confirmBillChange(context,
          verb: 'delete', negative: negative, billDate: bill.billDate)) return;
      await repo.delete(bill.id); // R-43: moves to Deleted
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Bill moved to Deleted. Restore it from the list.')));
        context.pop();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not delete: $e'),
            backgroundColor: Colors.red));
      }
    }
  }

  // NEW (R-43): bring a deleted bill back
  Future<void> _restore(
      BuildContext context, WidgetRef ref, PurchaseBill bill) async {
    final ok = await showDialog<bool>(
        context: context,
        // FIX: pop the dialog with its own context (the screen's context popped
        // the page itself → "popped the last page" error)
        builder: (dCtx) => AlertDialog(
              title: const Text('Restore bill?'),
              content: const Text(
                  'Stock, the vendor balance and the PO billed quantity are added again.'),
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
      await PurchaseBillRepository().restore(bill.id);
      ref.invalidate(purchaseBillDeletedAtProvider(billId));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Bill restored')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not restore: $e'),
            backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billAsync = ref.watch(purchaseBillProvider(billId));
    // NEW (R-43): a deleted bill is read only, with Restore
    final deletedAt =
        ref.watch(purchaseBillDeletedAtProvider(billId)).asData?.value;
    final isDeleted = deletedAt != null;
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final vendors = ref.watch(vendorListProvider).asData?.value ?? const [];
    final canEdit = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchases, PermissionAction.edit));
    final canDelete = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchases, PermissionAction.delete));
    String m(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();
    Widget row(String l, int v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(l,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          const Spacer(),
          Text(m(v),
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        ]));

    return billAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
          appBar: CustomAppBar(title: 'Purchase Bill'),
          body: Center(child: Text('Error: $e'))),
      data: (bill) {
        if (bill == null) {
          return Scaffold(
              appBar: CustomAppBar(title: 'Purchase Bill'),
              body: const Center(child: Text('This bill no longer exists.')));
        }
        final vendorName =
            vendors.where((v) => v.id == bill.vendorId).firstOrNull?.name;
        return Scaffold(
          appBar: CustomAppBar(title: bill.billNumber, actions: [
            // [kept from before] if (canEdit)
            if (canEdit && !isDeleted)
              IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit',
                  onPressed: () async {
                    await context.push(AppRoutes.editPurchaseBill,
                        extra: bill.id);
                    ref.invalidate(purchaseBillProvider(billId));
                  }),
            // [kept from before] if (canDelete)
            if (canDelete && !isDeleted)
              IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete',
                  onPressed: () => _delete(context, bill)),
            if (canDelete && isDeleted)
              TextButton.icon(
                  icon: const Icon(Icons.restore),
                  label: const Text('Restore'),
                  onPressed: () => _restore(context, ref, bill)),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (deletedAt != null) // same as isDeleted (lets Dart use the date)
              Card(
                  color: Colors.red.withValues(alpha: 0.08),
                  child: ListTile(
                      leading: const Icon(Icons.delete_outline,
                          color: Colors.red),
                      title: const Text('This bill is deleted'),
                      subtitle: Text(
                          'Deleted on ${deletedAt.day}/${deletedAt.month}/${deletedAt.year}. '
                          'It does not count in stock, the vendor balance or reports.'))),
            Text(
                'Date: ${bill.billDate.day}/${bill.billDate.month}/${bill.billDate.year}'),
            if (vendorName != null) Text('Vendor: $vendorName'),
            const Divider(height: 32),
            Text('Items', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final i in bill.items)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(i.name),
                  subtitle: Text(
                      '${i.quantity == i.quantity.roundToDouble() ? i.quantity.toStringAsFixed(0) : i.quantity} x ${m(i.unitPrice)}   Tax ${i.taxRate}%'),
                  trailing: Text(m(i.lineTotal),
                      style: const TextStyle(fontWeight: FontWeight.w600))),
            const Divider(height: 32),
            row('Subtotal', bill.subtotal),
            if (bill.cgstTotal > 0) row('CGST', bill.cgstTotal),
            if (bill.sgstTotal > 0) row('SGST', bill.sgstTotal),
            if (bill.igstTotal > 0) row('IGST', bill.igstTotal),
            if (bill.ugstTotal > 0) row('UGST', bill.ugstTotal),
            const Divider(),
            row('Total', bill.total, bold: true),
          ]),
        );
      },
    );
  }
}

// import 'package:flutter/material.dart';
// import '../../../shared/models/purchase_bill.dart';
// import '../../../shared/utils/appbar_helper.dart';

// class PurchaseBillDetailScreen extends StatelessWidget {
//   final PurchaseBill bill;
//   const PurchaseBillDetailScreen({super.key, required this.bill});

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: CustomAppBar(title: 'Purchase Bill - ${bill.billNumber}'),
//       // AppBar(title: Text(bill.billNumber)),
//       body: ListView(padding: const EdgeInsets.all(16), children: [
//         Text(
//             'Bill Date: ${bill.billDate.day}/${bill.billDate.month}/${bill.billDate.year}'),
//         const Divider(height: 32),
//         Text('Items', style: Theme.of(context).textTheme.titleMedium),
//         const SizedBox(height: 8),
//         ...bill.items.map((item) => Padding(
//             padding: const EdgeInsets.symmetric(vertical: 6),
//             child: Row(children: [
//               Expanded(flex: 3, child: Text(item.name)),
//               Expanded(
//                   flex: 1,
//                   child: Text(item.quantity.toStringAsFixed(0),
//                       textAlign: TextAlign.center)),
//               Expanded(
//                   flex: 2,
//                   child: Text('Rs.${(item.lineTotal / 100).toStringAsFixed(2)}',
//                       textAlign: TextAlign.right)),
//             ]))),
//         const Divider(height: 32),
//         if (bill.cgstTotal > 0) _row('CGST', bill.cgstTotal),
//         if (bill.cgstTotal > 0) _row('SGST', bill.sgstTotal),
//         if (bill.igstTotal > 0) _row('IGST', bill.igstTotal),
//         if (bill.ugstTotal > 0) _row('UGST', bill.ugstTotal),
//         const Divider(),
//         _row('Total', bill.total, bold: true),
//       ]),
//     );
//   }

//   Widget _row(String label, int amountPaise, {bool bold = false}) => Padding(
//       padding: const EdgeInsets.symmetric(vertical: 4),
//       child: Row(children: [
//         Text(label,
//             style: TextStyle(
//                 fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
//         const Spacer(),
//         Text('₹. ${(amountPaise / 100).toStringAsFixed(2)}',
//             style: TextStyle(
//                 fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
//       ]));
// }
