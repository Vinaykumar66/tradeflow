import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/features/invoices/presentation/create_invoice_screen.dart';
import 'package:tradeflow/shared/utils/active_tab.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/models/business.dart';
import '../../kot/presentation/running_tables_screen.dart';
import 'widgets/invoice_status_badge.dart';
import '../application/invoice_providers.dart';
import '../../sales_orders/presentation/sales_orders_screen.dart';
import '../../../core/constants/permission_keys.dart';
import '../../admin/application/permission_providers.dart';
import '../data/invoice_repository.dart'; // NEW (R-43): delete / restore

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});
  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  String _query = '';

  static const _tabs = [
    (label: 'All', status: null),
    (label: 'Draft', status: kStatusDraft),
    (label: 'Sent', status: kStatusSent),
    (label: 'Paid', status: kStatusPaid),
    (label: 'Overdue', status: 'overdue'),
    (label: 'Deleted', status: 'deleted'),
  ];

  // NEW (R-43): deleted documents (one stream per business)
  String? _deletedBizId;
  Stream<List<Invoice>>? _deletedStream;
  Stream<List<Invoice>> _deleted(String bizId) {
    if (_deletedBizId != bizId || _deletedStream == null) {
      _deletedBizId = bizId;
      _deletedStream = InvoiceRepository().streamDeletedInvoices(bizId);
    }
    return _deletedStream!;
  }

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m), backgroundColor: error ? Colors.red : null));

  Future<bool> _confirm(String title, String text, String button) async =>
      await showDialog<bool>(
          context: context,
          // FIX: pop the dialog with its own context (the screen's context popped
          // the page itself → "popped the last page" error)
          builder: (dCtx) => AlertDialog(
                title: Text(title),
                content: Text(text),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dCtx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dCtx, true),
                      child: Text(button)),
                ],
              )) ==
      true;

  // NEW: a draft is removed for good; anything else moves to Deleted
  Future<void> _delete(Invoice inv) async {
    final isDraft = inv.status == kStatusDraft;
    final ok = await _confirm(
        isDraft
            ? 'Delete draft ${inv.invoiceNumber}?'
            : 'Delete ${inv.invoiceNumber}?',
        isDraft
            ? 'The draft is removed for good. This cannot be undone.'
            : 'It moves to the Deleted tab. Stock and the customer balance are '
                'corrected. You can restore it later.',
        'Delete');
    if (!ok) return;
    try {
      if (isDraft) {
        await InvoiceRepository().deleteDraft(inv.id);
        _snack('Draft deleted');
      } else {
        await InvoiceRepository().softDelete(inv.id);
        _snack('Moved to Deleted');
      }
    } catch (e) {
      // the database explains why (payments, credit notes, converted …)
      _snack('Could not delete: $e', error: true);
    }
  }

  // D-63: quotation / proforma / estimate → draft invoice or final invoice
  static const _convertible = {
    kDocTypeQuotation,
    kDocTypeProforma,
    kDocTypeEstimate
  };
  bool _canConvert(Invoice i) =>
      _convertible.contains(i.documentType) &&
      i.status != kStatusConverted &&
      i.status != kStatusCancelled;

  Future<void> _convert(Invoice inv) async {
    final choice = await showDialog<String>(
        context: context,
        builder: (dCtx) => AlertDialog(
              title: Text('Convert ${inv.invoiceNumber} to an invoice?'),
              content: const Text(
                  '• Draft invoice: gets a DRAFT number; you can still change '
                  'it, and it gets the real invoice number when you save it '
                  'as final.\n'
                  '• Invoice: gets the real invoice number now.\n\n'
                  'The original stays as a record and is marked converted.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dCtx),
                    child: const Text('Cancel')),
                OutlinedButton(
                    onPressed: () => Navigator.pop(dCtx, 'draft'),
                    child: const Text('Draft invoice')),
                FilledButton(
                    onPressed: () => Navigator.pop(dCtx, 'final'),
                    child: const Text('Invoice')),
              ],
            ));
    if (choice == null) return;
    try {
      final created = await InvoiceRepository()
          .convertToInvoice(inv, asDraft: choice == 'draft');
      if (!mounted) return;
      _snack('${created.invoiceNumber} created from ${inv.invoiceNumber}');
      // a draft opens in the editor, a final invoice in the detail screen
      if (choice == 'draft') {
        context.push(AppRoutes.createInvoice,
            extra: CreateInvoiceArgs(editInvoice: created));
      } else {
        context.push(AppRoutes.invoiceDetail, extra: created);
      }
    } catch (e) {
      _snack('Could not convert: $e', error: true);
    }
  }

  Future<void> _restore(Invoice inv) async {
    final ok = await _confirm('Restore ${inv.invoiceNumber}?',
        'Stock and the customer balance are updated again.', 'Restore');
    if (!ok) return;
    try {
      await InvoiceRepository().restore(inv.id);
      _snack('Restored');
    } catch (e) {
      _snack('Could not restore: $e', error: true);
    }
  }

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final sym = biz?.currencySymbol ?? '';
    final lakh = biz?.useLakhFormat ?? false;
    // Use the invoices stream from the app layer.
    // [kept from before] final all = ref.watch(invoiceListProvider()).asData?.value ?? [];
    // Sales orders have their own screen (button in the app bar)
    final all = (ref.watch(invoiceListProvider()).asData?.value ?? [])
        .where((i) => i.documentType != kDocTypeSalesOrder)
        .toList();
    final canSo = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.salesOrders, PermissionAction.view));
    final tab = activeTabPath(context);
    // NEW (R-43): Delete / Restore need Invoices → Delete
    final canDelete = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.invoices, PermissionAction.delete));
    // D-63: converting makes a new invoice → needs Invoices → Create
    final canCreate = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.invoices, PermissionAction.create));
    // Filter by tab and search query
    List<Invoice> filter(String? status) {
      var list = status == null
          ? all
          : status == 'overdue'
              ? all.where((i) => i.isOverdue).toList()
              : all.where((i) => i.status == status).toList();
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        list = list
            .where((i) => i.invoiceNumber.toLowerCase().contains(q))
            .toList();
      }
      return list;
    }

    return Scaffold(
      appBar: CustomAppBar(
        title: 'Invoices',
        showBackButton: tab == AppRoutes.invoices ? false : true,
        actions: [
          // Phase B: Sales Orders
          if (canSo)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                icon: const Icon(Icons.shopping_bag_outlined),
                label: const Text('Sales Orders'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const SalesOrdersScreen())),
              ),
            ),
          if (biz?.isRestaurant ?? false)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                icon: const Icon(Icons.table_restaurant_outlined),
                label: const Text('Tables & KOT'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const RunningTablesScreen())),
              ),
            ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: _tabs.map((t) => Tab(text: t.label)).toList(),
        ),
      ),
      // AppBar(
      //   // title: const Text('Invoices'),

      //   backgroundColor: Color(0xF0FFFFFF),
      //   title: const Text(style: TextStyle(color: Colors.black), 'Invoices'),
      //   // Hotels / restaurants: open the Tables & KOT screen
      //   actions: [
      //     if (biz?.isRestaurant ?? false)
      //       Padding(
      //         padding: const EdgeInsets.only(right: 8),
      //         child: TextButton.icon(
      //           icon: const Icon(Icons.table_restaurant_outlined),
      //           label: const Text('Tables & KOT'),
      //           onPressed: () => Navigator.push(
      //               context,
      //               MaterialPageRoute(
      //                   builder: (_) => const RunningTablesScreen())),
      //         ),
      //       ),
      //   ],

      //   bottom: TabBar(
      //     controller: _tabCtrl,
      //     isScrollable: true,
      //     tabs: _tabs.map((t) => Tab(text: t.label)).toList(),
      //   ),
      // ),
      body: DraggableFabArea(
        fab: FloatingActionButton.extended(
            onPressed: () => context.push(AppRoutes.createInvoice),
            icon: const Icon(Icons.add),
            label: const Text('New Invoice')),
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                      hintText: 'Search invoice number...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(() {
                                    _searchCtrl.clear();
                                    _query = '';
                                  }))
                          : null),
                  onChanged: (value) => setState(() => _query = value))),
          Expanded(
              child: TabBarView(
                  controller: _tabCtrl,
                  children: _tabs.map((t) {
                    // NEW (R-43): Deleted tab
                    if (t.status == 'deleted') {
                      if (biz == null) return const SizedBox.shrink();
                      return StreamBuilder<List<Invoice>>(
                          stream: _deleted(biz.id),
                          builder: (context, snap) {
                            var list = snap.data ?? const <Invoice>[];
                            if (_query.isNotEmpty) {
                              final q = _query.toLowerCase();
                              list = list
                                  .where((i) =>
                                      i.invoiceNumber.toLowerCase().contains(q))
                                  .toList();
                            }
                            if (list.isEmpty) {
                              return const Center(
                                  child: Text('No deleted documents',
                                      style: TextStyle(color: Colors.grey)));
                            }
                            return ListView.builder(
                                itemCount: list.length,
                                itemBuilder: (_, i) => _InvoiceTile(
                                    inv: list[i],
                                    sym: sym,
                                    lakh: lakh,
                                    deleted: true,
                                    onRestore: canDelete
                                        ? () => _restore(list[i])
                                        : null));
                          });
                    }
                    final invoices = filter(t.status);
                    if (invoices.isEmpty)
                      return const Center(
                          child: Text('No invoices',
                              style: TextStyle(color: Colors.grey)));
                    return ListView.builder(
                        itemCount: invoices.length,
                        // [kept from before] itemBuilder: (_, i) => _InvoiceTile(
                        // [kept from before]     inv: invoices[i], sym: sym, lakh: lakh));
                        itemBuilder: (_, i) => _InvoiceTile(
                            inv: invoices[i],
                            sym: sym,
                            lakh: lakh,
                            onDelete:
                                canDelete ? () => _delete(invoices[i]) : null,
                            onConvert: canCreate && _canConvert(invoices[i])
                                ? () => _convert(invoices[i])
                                : null));
                  }).toList())),
        ]),
      ),
      // floatingActionButton:
    );
  }
}

class _InvoiceTile extends StatelessWidget {
  final Invoice inv;
  final String sym;
  final bool lakh;
  // NEW (R-43)
  final bool deleted; // shown in the Deleted tab (read only)
  final VoidCallback? onDelete;
  final VoidCallback? onRestore;
  final VoidCallback? onConvert; // D-63: quotation / proforma / estimate
  // [kept from before] const _InvoiceTile(
  // [kept from before]     {required this.inv, required this.sym, required this.lakh});
  const _InvoiceTile(
      {required this.inv,
      required this.sym,
      required this.lakh,
      this.deleted = false,
      this.onDelete,
      this.onRestore,
      this.onConvert});
  @override
  Widget build(BuildContext context) {
    final fmt = (int v) => CurrencyFormatter.format(v, sym: sym, lakh: lakh);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        title: Row(children: [
          // FIX (overflow): the number shrinks with "…" when space is short
          // [kept from before] Text(inv.invoiceNumber,
          // [kept from before]     style: const TextStyle(fontWeight: FontWeight.w600)),
          Flexible(
              child: Text(inv.invoiceNumber,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          InvoiceStatusBadge(status: inv.status, overdue: inv.isOverdue),
        ]),
        subtitle:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              'Due: ' +
                  (inv.dueDate == null
                      ? '--'
                      : inv.dueDate!.day.toString() +
                          '/' +
                          inv.dueDate!.month.toString() +
                          '/' +
                          inv.dueDate!.year.toString()),
              style:
                  TextStyle(color: inv.isOverdue ? Colors.red : Colors.grey)),
          if (inv.balanceDue > 0)
            Text('Balance: ${fmt(inv.balanceDue)}',
                style: const TextStyle(color: Colors.orange, fontSize: 12)),
        ]),
        // [kept from before] trailing: Text(fmt(inv.total), …)
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(fmt(inv.total),
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: deleted ? Colors.grey : AppColors.primary,
                  fontSize: 15)),
          // NEW (R-43): ⋮ menu with Delete or Restore
          // [kept from before] menu with Delete / Restore only
          if ((!deleted && (onDelete != null || onConvert != null)) ||
              (deleted && onRestore != null))
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) {
                if (v == 'restore') {
                  onRestore!();
                } else if (v == 'convert') {
                  onConvert!();
                } else {
                  onDelete!();
                }
              },
              itemBuilder: (_) => [
                if (deleted)
                  const PopupMenuItem(value: 'restore', child: Text('Restore'))
                else ...[
                  if (onConvert != null)
                    const PopupMenuItem(
                        value: 'convert', child: Text('Convert to invoice')),
                  if (onDelete != null)
                    PopupMenuItem(
                        value: 'delete',
                        child: Text(inv.status == kStatusDraft
                            ? 'Delete draft'
                            : 'Delete (move to Deleted)')),
                ],
              ],
            ),
        ]),
        // a deleted document is not opened (restore it first)
        onTap: deleted
            ? null
            : () {
                // Drafts open in the editor; all other statuses open the detail screen.
                if (inv.status == kStatusDraft) {
                  // Drafts open in the editor
                  context.push(AppRoutes.createInvoice,
                      extra: CreateInvoiceArgs(editInvoice: inv));
                } else {
                  context.push(AppRoutes.invoiceDetail, extra: inv);
                }
              },
      ),
    );
  }
}
// import 'package:flutter/material.dart';

// class InvoicesScreen extends StatelessWidget {
//   const InvoicesScreen({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         backgroundColor: Color(0xF0FFFFFF),
//         title: const Text(style: TextStyle(color: Colors.black), 'Invoices'),
//       ),
//       body: Center(
//         child: Text('Invoices - coming soon'),
//       ),
//     );
//   }
// }
