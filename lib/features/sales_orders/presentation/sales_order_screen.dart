// One sales order (Phase B): lines with progress, and the next steps
//   • Create PO       – buy the goods (reselling / bundle items), linked lines
//   • Create invoice  – the open quantities go to a normal tax invoice;
//                       stock goes down there (R-11); partial allowed (D-45)
//   • Edit / Cancel   – only while nothing is ordered or invoiced
//   • Document view   – the usual document screen (print / share)
// Lines: a table on wide screens, cards on phones.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/di/repository_providers.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/customer.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../admin/application/permission_providers.dart';
import '../../business/application/business_providers.dart';
import '../../invoices/presentation/create_invoice_screen.dart';
import '../../invoices/presentation/invoice_detail_screen.dart';
import '../../purchase_orders/presentation/po_line_sheets.dart'
    show kPoButtonStyle;
import '../../purchase_orders/presentation/purchase_order_screen.dart';
import '../../purchase_orders/presentation/purchase_orders_screen.dart'
    show PoStatusChip;
import '../data/sales_order_repository.dart';
import 'sales_orders_screen.dart' show soStatusColor;

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
String _d(DateTime? x) => x == null ? '' : '${x.day}/${x.month}/${x.year}';

class SalesOrderScreen extends ConsumerStatefulWidget {
  final String soId;
  const SalesOrderScreen({super.key, required this.soId});
  @override
  ConsumerState<SalesOrderScreen> createState() => _SalesOrderScreenState();
}

class _SalesOrderScreenState extends ConsumerState<SalesOrderScreen> {
  final _repo = SalesOrderRepository();
  SalesOrderView? _view;
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _pos = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await _repo.fetch(widget.soId);
      if (v == null) throw Exception('This sales order no longer exists.');
      final links = await _repo.linkedDocs([for (final l in v.lines) l.id]);
      if (!mounted) return;
      setState(() {
        _view = v;
        _invoices = links.invoices;
        _pos = links.pos;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      _toast('Could not load: $e', error: true);
      Navigator.pop(context);
    }
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(m), backgroundColor: error ? Colors.red : null));
  }

  Future<void> _push(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _load();
  }

  // ── actions ──
  Future<void> _createInvoice() async {
    final v = _view!;
    setState(() => _busy = true);
    try {
      Customer? customer;
      if (v.so.customerId != null) {
        customer = await ref
            .read(customerRepositoryProvider)
            .getCustomer(v.so.businessId, v.so.customerId!);
      }
      final items = [
        for (final l in v.lines)
          if (l.openToInvoice > 0)
            l.toInvoiceItem(v.so.businessId, l.openToInvoice)
      ];
      if (!mounted) return;
      setState(() => _busy = false);
      await _push(CreateInvoiceScreen(
          initialDocType: kDocTypeInvoice,
          initialCustomer: customer,
          prefillItems: items,
          fromSalesOrder: v.so));
    } catch (e) {
      setState(() => _busy = false);
      _toast('Could not start the invoice: $e', error: true);
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('Cancel ${_view!.so.invoiceNumber}?'),
                content: const Text(
                    'The sales order stays as a record, marked cancelled.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('No')),
                  ElevatedButton(
                      style: kPoButtonStyle,
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Cancel order')),
                ]));
    if (ok != true) return;
    try {
      await _repo.cancel(widget.soId);
      await _load();
    } catch (e) {
      _toast('Could not cancel: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _view == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final v = _view!;
    final so = v.so;
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    bool can(String key, PermissionAction a) =>
        ref.watch(hasScreenPermissionProvider(key, a));
    final canEditSo = can(AppScreenKeys.salesOrders, PermissionAction.edit);
    final canPo = can(AppScreenKeys.purchaseOrders, PermissionAction.create);
    final canInv = can(AppScreenKeys.invoices, PermissionAction.create);
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();
    final editable = canEditSo && !v.isCancelled && !v.hasLinks;

    return Scaffold(
      appBar: CustomAppBar(title: so.invoiceNumber, actions: [
        IconButton(
            tooltip: 'Document view (print / share)',
            icon: const Icon(Icons.description_outlined),
            onPressed: () => _push(InvoiceDetailScreen(invoice: so))),
        if (editable)
          IconButton(
              tooltip: 'Edit sales order',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _push(CreateInvoiceScreen(editInvoice: so))),
        if (editable)
          IconButton(
              tooltip: 'Cancel sales order',
              icon: const Icon(Icons.cancel_outlined),
              onPressed: _cancel),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PoStatusChip(soStatusLabel(so.status), soStatusColor(so.status)),
                Text(so.customerName ?? 'Walk-in',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('Date ${_d(so.issueDate)}'),
                if (so.dueDate != null) Text('Deliver by ${_d(so.dueDate)}'),
                Text('Total ${money(so.total)}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
          if (v.hasLinks && !v.isCancelled)
            const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                    'Ordered or invoiced already – the order can no longer be edited.',
                    style: TextStyle(fontSize: 12, color: Colors.grey))),
          const Divider(height: 24),
          Text('Lines', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          LayoutBuilder(
              builder: (_, c) => c.maxWidth >= 700
                  ? _linesTable(v, money)
                  : Column(children: [
                      for (final l in v.lines) _lineCard(l, money)
                    ])),
          const Divider(height: 24),
          Text('Purchase orders', style: Theme.of(context).textTheme.titleSmall),
          if (_pos.isEmpty)
            const Text('None yet', style: TextStyle(color: Colors.grey)),
          for (final p in _pos)
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.assignment_outlined),
                title: Text('${p['po_number']} · ${p['vendor_name'] ?? ''}'),
                subtitle: Text('${p['status']}'),
                onTap: () =>
                    _push(PurchaseOrderScreen(poId: p['id'] as String))),
          const SizedBox(height: 8),
          Text('Invoices', style: Theme.of(context).textTheme.titleSmall),
          if (_invoices.isEmpty)
            const Text('None yet', style: TextStyle(color: Colors.grey)),
          for (final i in _invoices)
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text('${i['invoice_number']}'),
                trailing: Text(money((i['total'] as num?)?.round() ?? 0)),
                onTap: () async {
                  final row = await _repo.invoiceRow(i['id'] as String);
                  if (row != null && mounted) {
                    await _push(InvoiceDetailScreen(invoice: row));
                  }
                }),
          const SizedBox(height: 80),
        ]),
      ),
      bottomNavigationBar: v.isCancelled
          ? null
          : SafeArea(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    if (canPo && v.canOrder)
                      ElevatedButton.icon(
                          style: kPoButtonStyle,
                          icon: const Icon(Icons.assignment_outlined),
                          label: const Text('Create PO'),
                          onPressed: _busy
                              ? null
                              : () => _push(PurchaseOrderScreen(
                                  fromSalesOrderId: so.id))),
                    if (canInv && v.canInvoice)
                      ElevatedButton.icon(
                          style: kPoButtonStyle,
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: const Text('Create invoice'),
                          onPressed: _busy ? null : _createInvoice),
                  ]))),
    );
  }

  // wide screen: one row per line
  Widget _linesTable(SalesOrderView v, String Function(int) money) {
    const h = TextStyle(fontWeight: FontWeight.bold, fontSize: 12);
    Widget cell(String t, {bool right = false, TextStyle? style}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Text(t,
            style: style,
            textAlign: right ? TextAlign.right : TextAlign.left));
    return Table(
        columnWidths: const {
          0: FlexColumnWidth(4),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
          3: FlexColumnWidth(1),
          4: FlexColumnWidth(1),
          5: FlexColumnWidth(1.5),
        },
        border: TableBorder(
            horizontalInside: BorderSide(color: Colors.grey.shade300)),
        children: [
          TableRow(children: [
            cell('Item', style: h),
            cell('Qty', right: true, style: h),
            cell('On PO', right: true, style: h),
            cell('Invoiced', right: true, style: h),
            cell('Open', right: true, style: h),
            cell('Amount', right: true, style: h),
          ]),
          for (final l in v.lines)
            TableRow(children: [
              cell(_lineName(l)),
              cell('${_n(l.quantity)} ${l.unit}', right: true),
              cell(l.isBundleHeader ? '–' : _n(l.orderedQty), right: true),
              cell(_n(l.invoicedQty), right: true),
              cell(_n(l.openToInvoice), right: true),
              cell(money(l.lineTotal), right: true),
            ]),
        ]);
  }

  // phone: one card per line
  Widget _lineCard(SoLine l, String Function(int) money) => Card(
      child: ListTile(
          title: Text(_lineName(l)),
          subtitle: Text(
              'Qty ${_n(l.quantity)} ${l.unit}'
              '${l.isBundleHeader ? '' : ' · on PO ${_n(l.orderedQty)}'}'
              ' · invoiced ${_n(l.invoicedQty)} · open ${_n(l.openToInvoice)}'),
          trailing: Text(money(l.lineTotal))));

  String _lineName(SoLine l) => l.isBundleHeader
      ? '${l.name} (bundle)'
      : l.bundleName != null
          ? '   ${l.name} – part of ${l.bundleName}'
          : l.name;
}
