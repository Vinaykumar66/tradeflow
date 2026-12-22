import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/constants/permission_keys.dart';
import 'package:tradeflow/core/router/app_router.dart';
import 'package:tradeflow/core/supabase/supabase_client.dart';
import 'package:tradeflow/features/admin/application/permission_providers.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/presentation/create_invoice_screen.dart'; // CreateInvoiceArgs
import 'package:tradeflow/shared/models/customer.dart';
import 'package:tradeflow/shared/models/invoice.dart';

class CustomerInvoiceActions extends ConsumerWidget {
  final Customer customer;
  const CustomerInvoiceActions({super.key, required this.customer});

  void _snack(BuildContext c, String m) =>
      ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

  // Sent, overdue and part-paid invoices with something still owed.
  Future<List<Invoice>> _unpaid(String bizId) async {
    final rows = await supabase
        .from('invoices')
        .select()
        .eq('business_id', bizId)
        .eq('customer_id', customer.id)
        .eq('document_type', kDocTypeInvoice)
        .neq('status', kStatusDraft)
        .neq('status', kStatusCancelled)
        .isFilter('deleted_at', null) // R-43
        .order('issue_date');
    // PostgREST cannot compare two columns, so filter here
    return rows
        .map<Invoice>(Invoice.fromJson)
        .where((i) => i.balanceDue > 0)
        .toList();
  }

  Future<void> _newInvoice(BuildContext context) =>
      context.push(AppRoutes.createInvoice,
          extra: CreateInvoiceArgs(customer: customer));

  Future<void> _payment(BuildContext context, WidgetRef ref) async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return;
    try {
      final unpaid = await _unpaid(bizId);
      if (!context.mounted) return;
      if (unpaid.isEmpty) {
        // [kept from before] _snack(context, '${customer.name} has no unpaid invoices.');
        // The outstanding on the card is kept by a database trigger; when it
        // does not match the invoices, say so instead of a plain "none".
        _snack(
            context,
            customer.outstanding > 0
                ? '${customer.name} has no unpaid invoices, but the outstanding '
                    'balance is not zero. The balance needs correcting – '
                    'no payment can be taken against it here.'
                : '${customer.name} has no unpaid invoices.');
        return;
      }
      final chosen =
          unpaid.length == 1 ? unpaid.first : await _pick(context, unpaid);
      if (chosen == null || !context.mounted) return;
      await context.push(AppRoutes.recordPayment, extra: chosen);
    } catch (e) {
      if (context.mounted) _snack(context, 'Could not load invoices: $e');
    }
  }

  Future<Invoice?> _pick(BuildContext context, List<Invoice> list) =>
      showModalBottomSheet<Invoice>(
          context: context,
          isScrollControlled: true,
          builder: (ctx) => SafeArea(
              child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.7),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Which invoice is this payment for?',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16))),
                    Flexible(
                        child: ListView(shrinkWrap: true, children: [
                      for (final inv in list)
                        ListTile(
                            title: Text(inv.invoiceNumber),
                            subtitle: Text(
                                '${inv.issueDate.day}/${inv.issueDate.month}/${inv.issueDate.year}'
                                '${inv.dueDate != null && inv.dueDate!.isBefore(DateTime.now()) ? '  -  overdue' : ''}'),
                            trailing: Text(inv.formattedBalanceDue,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            onTap: () => Navigator.pop(ctx, inv)),
                    ])),
                  ]))));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canCreate = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.invoices, PermissionAction.create));
    return Row(children: [
      Expanded(
          child: OutlinedButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('New Invoice'),
              onPressed: canCreate ? () => _newInvoice(context) : null)),
      const SizedBox(width: 12),
      Expanded(
          child: OutlinedButton.icon(
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Payment'),
              onPressed: canCreate ? () => _payment(context, ref) : null)),
    ]);
  }
}
