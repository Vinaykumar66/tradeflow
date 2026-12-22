// Reports → Sales order reports
//  1. Open SOs          – ordered / invoiced / open value per sales order
//  2. Pending invoicing – SO lines still to invoice (line level)
//  3. Pending ordering  – SO lines not yet on a purchase order
//  4. By customer       – totals per customer
// Values are taxable value (excl. GST), after line discount. Share as CSV.
// Scope (R-07): cancelled and deleted SOs are left out; the items of a
// bundle (zero-value lines) are not listed – the bundle line carries the value.
// Each report has its own switch in Permission Settings (R-40).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../business/application/business_providers.dart';
import '../../purchase_orders/data/purchase_order_repository.dart'
    show fyStartMonth;
import '../../reports/application/report_access.dart';
import '../../reports/data/csv_export_service.dart';
import '../data/sales_order_repository.dart';

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
String _d(DateTime? d) => d == null ? '' : '${d.day}/${d.month}/${d.year}';
String _csvMoney(int p) => (p / 100).toStringAsFixed(2);

/// Taxable value of [qty] on a line: price after discount, without GST
int _value(SoLine l, double qty) {
  var unit = l.unitPrice * (1 - l.discountPct / 100);
  if (l.taxInclusive) unit = unit * 100 / (100 + l.taxRate);
  return (unit * qty).round();
}

/// A line that is listed: not one of a bundle's zero-value items
bool _listed(SoLine l) => l.bundleProductId == null;

/// The sales order reports, each with its own permission switch, in tab order
const kSoReportKeys = [
  AppScreenKeys.reportsSoOpen,
  AppScreenKeys.reportsSoPendingInvoice,
  AppScreenKeys.reportsSoPendingOrder,
  AppScreenKeys.reportsSoCustomer,
];
const kSoReportTitles = {
  AppScreenKeys.reportsSoOpen: 'Open SOs',
  AppScreenKeys.reportsSoPendingInvoice: 'Pending invoicing',
  AppScreenKeys.reportsSoPendingOrder: 'Pending ordering',
  AppScreenKeys.reportsSoCustomer: 'By customer',
};

class SoReportsScreen extends ConsumerStatefulWidget {
  const SoReportsScreen({super.key});
  @override
  ConsumerState<SoReportsScreen> createState() => _SoReportsScreenState();
}

class _SoReportsScreenState extends ConsumerState<SoReportsScreen> {
  // default: this fiscal year so far (same as the PO reports)
  late DateTime _from = _fyStart(DateTime.now());
  DateTime _to = DateTime.now();
  Future<List<SalesOrderView>>? _future;
  String? _bizId;

  static DateTime _fyStart(DateTime d) => DateTime(
      d.month >= fyStartMonth ? d.year : d.year - 1, fyStartMonth, 1);

  void _reload() {
    if (_bizId == null) return;
    final future = SalesOrderRepository().forReport(_bizId!, _from, _to);
    setState(() {
      _future = future;
    });
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 365)),
        initialDateRange: DateTimeRange(start: _from, end: _to));
    if (r == null) return;
    _from = r.start;
    _to = r.end;
    _reload();
  }

  Future<void> _share(String fileName, List<List<String>> rows) async {
    try {
      // [kept from before] await CsvExportService.exportAndShare(fileName: fileName, rows: rows);
      // 2026-12-22: the file is downloaded; tell the user where it went
      final where =
          await CsvExportService.exportAndShare(fileName: fileName, rows: rows);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(where)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not download the CSV: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final allowed = <String>[
      for (final k in kSoReportKeys)
        if (ref.watch(reportAccessProvider(k))) k
    ];
    if (allowed.isEmpty) {
      return Scaffold(
          appBar: CustomAppBar(title: 'Sales order reports'),
          body: const Center(
              child: Text(
                  'No access to these reports.\n'
                  'Ask the owner or admin to allow them in Permission Settings.',
                  textAlign: TextAlign.center)));
    }
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    if (biz?.id != null && biz!.id != _bizId) {
      _bizId = biz.id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
    }
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();

    return DefaultTabController(
      // a new tab controller whenever the allowed list changes
      key: ValueKey(allowed.join(',')),
      length: allowed.length,
      child: Scaffold(
        appBar: CustomAppBar(title: 'Sales order reports'),
        body: Column(children: [
          ListTile(
              leading: const Icon(Icons.date_range_outlined),
              title: Text('SO date: ${_d(_from)} – ${_d(_to)}'),
              subtitle: const Text(
                  'Excludes cancelled and deleted SOs. Values excl. GST, after discount.',
                  style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.edit_outlined, size: 18),
              onTap: _pickRange),
          TabBar(isScrollable: true, tabs: [
            for (final k in allowed) Tab(text: kSoReportTitles[k]),
          ]),
          Expanded(
              child: FutureBuilder<List<SalesOrderView>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Center(child: Text('Could not load: ${snap.error}'));
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final sos = snap.data!;
                    return TabBarView(children: [
                      for (final k in allowed)
                        switch (k) {
                          AppScreenKeys.reportsSoOpen => _openSos(sos, money),
                          AppScreenKeys.reportsSoPendingInvoice =>
                            _pendingInvoice(sos, money),
                          AppScreenKeys.reportsSoPendingOrder =>
                            _pendingOrder(sos),
                          _ => _byCustomer(sos, money),
                        },
                    ]);
                  })),
        ]),
      ),
    );
  }

  // Shared list + Share CSV button
  Widget _table({
    required String fileName,
    required List<String> header,
    required List<List<String>> csvRows,
    required List<Widget> tiles,
    Widget? footer,
  }) {
    return Column(children: [
      Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
              // [kept from before] icon: const Icon(Icons.share_outlined),
              // [kept from before] label: const Text('Share as CSV'),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Download CSV'),
              onPressed: csvRows.isEmpty
                  ? null
                  : () => _share(fileName, [header, ...csvRows]))),
      Expanded(
          child: tiles.isEmpty
              ? const Center(
                  child: Text('Nothing in this period',
                      style: TextStyle(color: Colors.grey)))
              : ListView(children: [...tiles, if (footer != null) footer])),
    ]);
  }

  Widget _total(String label, String value) => Padding(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Expanded(
            child: Text(label,
                style: const TextStyle(fontWeight: FontWeight.bold))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]));

  String _customer(SalesOrderView v) => v.so.customerName ?? 'Walk-in';

  // 1 ── Open SOs (open and part invoiced)
  Widget _openSos(List<SalesOrderView> sos, String Function(int) money) {
    final open = sos.where((v) => v.so.status != kStatusConverted).toList();
    var tOrd = 0, tInv = 0;
    final rows = <List<String>>[];
    final tiles = <Widget>[];
    for (final v in open) {
      var ord = 0, inv = 0;
      for (final l in v.lines.where(_listed)) {
        ord += _value(l, l.quantity);
        inv += _value(l, l.invoicedQty);
      }
      tOrd += ord;
      tInv += inv;
      rows.add([
        v.so.invoiceNumber, _d(v.so.issueDate), _customer(v),
        soStatusLabel(v.so.status), _csvMoney(ord), _csvMoney(inv),
        _csvMoney(ord - inv),
      ]);
      tiles.add(ListTile(
          title: Text('${v.so.invoiceNumber} · ${_customer(v)}',
              overflow: TextOverflow.ellipsis),
          subtitle: Text(
              '${_d(v.so.issueDate)} · ${soStatusLabel(v.so.status)}\n'
              'Ordered ${money(ord)} · Invoiced ${money(inv)}'),
          trailing: Text('Open\n${money(ord - inv)}',
              textAlign: TextAlign.right),
          isThreeLine: true));
    }
    return _table(
        fileName: 'Open_SOs.csv',
        header: const ['SO', 'Date', 'Customer', 'Status', 'Ordered',
          'Invoiced', 'Open to invoice'],
        csvRows: rows,
        tiles: tiles,
        footer: _total('Ordered ${money(tOrd)} · Invoiced ${money(tInv)}',
            'Open ${money(tOrd - tInv)}'));
  }

  // 2 ── Pending invoicing (line level)
  Widget _pendingInvoice(
      List<SalesOrderView> sos, String Function(int) money) {
    var total = 0;
    final rows = <List<String>>[];
    final tiles = <Widget>[];
    for (final v in sos) {
      for (final l in v.lines.where((l) => _listed(l) && l.openToInvoice > 0)) {
        final val = _value(l, l.openToInvoice);
        total += val;
        rows.add([
          v.so.invoiceNumber, _d(v.so.issueDate), _customer(v), l.name,
          _n(l.quantity), _n(l.invoicedQty), _n(l.openToInvoice), l.unit,
          _csvMoney(val),
        ]);
        tiles.add(ListTile(
            title: Text(l.name, overflow: TextOverflow.ellipsis),
            subtitle: Text('${v.so.invoiceNumber} · ${_customer(v)}\n'
                'Ordered ${_n(l.quantity)} · invoiced ${_n(l.invoicedQty)}'),
            isThreeLine: true,
            trailing: Text('${_n(l.openToInvoice)} ${l.unit}\n${money(val)}',
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.bold))));
      }
    }
    return _table(
        fileName: 'SO_pending_invoicing.csv',
        header: const ['SO', 'Date', 'Customer', 'Item', 'Ordered',
          'Invoiced', 'Open', 'Unit', 'Value'],
        csvRows: rows,
        tiles: tiles,
        footer: _total('Still to invoice', money(total)));
  }

  // 3 ── Pending ordering (SO lines not yet on a PO; bundle line and
  //      lines without a product are never ordered, D-51)
  Widget _pendingOrder(List<SalesOrderView> sos) {
    final rows = <List<String>>[];
    final tiles = <Widget>[];
    for (final v in sos.where((v) => v.so.status != kStatusConverted)) {
      for (final l in v.lines.where((l) => l.openToOrder > 0)) {
        rows.add([
          v.so.invoiceNumber, _d(v.so.issueDate), _customer(v), l.name,
          _n(l.quantity), _n(l.orderedQty), _n(l.openToOrder), l.unit,
        ]);
        tiles.add(ListTile(
            leading: const Icon(Icons.assignment_late_outlined),
            title: Text(l.name, overflow: TextOverflow.ellipsis),
            subtitle: Text('${v.so.invoiceNumber} · ${_customer(v)}'
                ' · on POs ${_n(l.orderedQty)}'),
            trailing: Text('${_n(l.openToOrder)} ${l.unit}',
                style: const TextStyle(fontWeight: FontWeight.bold))));
      }
    }
    return _table(
        fileName: 'SO_pending_ordering.csv',
        header: const ['SO', 'Date', 'Customer', 'Item', 'Ordered by customer',
          'On POs', 'To order', 'Unit'],
        csvRows: rows,
        tiles: tiles);
  }

  // 4 ── By customer
  Widget _byCustomer(List<SalesOrderView> sos, String Function(int) money) {
    final byC = <String, List<int>>{}; // name → [count, ordered, invoiced]
    for (final v in sos) {
      final t = byC.putIfAbsent(_customer(v), () => [0, 0, 0]);
      t[0] += 1;
      for (final l in v.lines.where(_listed)) {
        t[1] += _value(l, l.quantity);
        t[2] += _value(l, l.invoicedQty);
      }
    }
    final names = byC.keys.toList()
      ..sort((a, b) => byC[b]![1].compareTo(byC[a]![1]));
    return _table(
        fileName: 'SO_by_customer.csv',
        header: const ['Customer', 'SOs', 'Ordered', 'Invoiced', 'Open'],
        csvRows: [
          for (final n in names)
            [
              n, '${byC[n]![0]}', _csvMoney(byC[n]![1]),
              _csvMoney(byC[n]![2]), _csvMoney(byC[n]![1] - byC[n]![2])
            ]
        ],
        tiles: [
          for (final n in names)
            ListTile(
                title: Text(n, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    '${byC[n]![0]} SO(s) · invoiced ${money(byC[n]![2])} · open ${money(byC[n]![1] - byC[n]![2])}'),
                trailing: Text(money(byC[n]![1]),
                    style: const TextStyle(fontWeight: FontWeight.bold))),
        ]);
  }
}
