// Reports → Purchase order reports
//  1. Open POs            – ordered / received / billed value per PO
//  2. Pending deliveries  – lines still to be received, overdue marked
//  3. Received not billed – goods in, vendor bill not yet entered
//  4. By vendor           – totals per vendor
// Values are taxable value (excl. GST), after line discount. Share as CSV.
// Scope (R-07): draft and cancelled POs are left out; charges (freight …)
// are not in these figures.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../business/application/business_providers.dart';
import '../../admin/application/permission_providers.dart';
import '../../../core/constants/permission_keys.dart';
import '../../reports/application/report_access.dart';
import '../../reports/data/csv_export_service.dart';
import '../application/purchase_order_providers.dart';
import '../data/purchase_order_repository.dart';
import '../domain/purchase_order_models.dart';

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
String _d(DateTime? d) => d == null ? '' : '${d.day}/${d.month}/${d.year}';
String _csvMoney(int p) => (p / 100).toStringAsFixed(2);

// value of a quantity on a line (taxable, after discount)
int _value(PoLine l, double qty) => (l.netUnitPrice * qty).round();

/// The PO reports, each with its own permission switch, in tab order
const kPoReportKeys = [
  AppScreenKeys.reportsPoOpen,
  AppScreenKeys.reportsPoPending,
  AppScreenKeys.reportsPoUnbilled,
  AppScreenKeys.reportsPoVendor,
];
const kPoReportTitles = {
  AppScreenKeys.reportsPoOpen: 'Open POs',
  AppScreenKeys.reportsPoPending: 'Pending deliveries',
  AppScreenKeys.reportsPoUnbilled: 'Received not billed',
  AppScreenKeys.reportsPoVendor: 'By vendor',
};

class PoReportsScreen extends ConsumerStatefulWidget {
  const PoReportsScreen({super.key});
  @override
  ConsumerState<PoReportsScreen> createState() => _PoReportsScreenState();
}

class _PoReportsScreenState extends ConsumerState<PoReportsScreen> {
  // default: this fiscal year so far (April start, same as PO numbers)
  late DateTime _from = _fyStart(DateTime.now());
  DateTime _to = DateTime.now();
  Future<List<PurchaseOrder>>? _future;
  String? _bizId;

  static DateTime _fyStart(DateTime d) =>
      DateTime(d.month >= fyStartMonth ? d.year : d.year - 1, fyStartMonth, 1);

  void _reload() {
    if (_bizId == null) return;
    // ↓↓ [kept from before] the arrow returned the Future from setState,
    // which Flutter refuses (assert) → the screen never rebuilt → endless spinner
    // setState(() => _future = ref
    //     .read(purchaseOrderRepositoryProvider)
    //     .forReport(_bizId!, _from, _to)
    //     .then((all) => all
    //         .where((p) => p.status != kPoDraft && p.status != kPoCancelled)
    //         .toList()));
    // ↑↑ [kept from before] end
    final future = ref
        .read(purchaseOrderRepositoryProvider)
        .forReport(_bizId!, _from, _to)
        .then((all) => all
            .where((p) => p.status != kPoDraft && p.status != kPoCancelled)
            .toList());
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

  @override
  Widget build(BuildContext context) {
    // ↓↓ [kept from before] one switch for all PO reports
    // if (!ref.watch(hasScreenPermissionProvider(
    //     AppScreenKeys.purchaseOrders, PermissionAction.view))) { … }
    // ↑↑ [kept from before] end
    // Each PO report has its own switch in Permission Settings (same rule as
    // GST / Staff reports: Reports tab + the report's switch; owner/admin all)
    final allowed = <String>[
      for (final k in kPoReportKeys)
        if (ref.watch(reportAccessProvider(k))) k
    ];
    if (allowed.isEmpty) {
      return Scaffold(
          appBar: CustomAppBar(title: 'Purchase order reports'),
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
      // FIX (setState during build): when the allowed list changes (e.g. the
      // permissions reload after Share), DefaultTabController swapped its
      // TabController while TabBarView was building → crash. The key makes
      // Flutter build a fresh TabBar + TabBarView whenever the list changes.
      key: ValueKey(allowed.join(',')),
      // [kept from before] length: 4,
      length: allowed.length,
      child: Scaffold(
        appBar: CustomAppBar(title: 'Purchase order reports'),
        body: Column(children: [
          ListTile(
              leading: const Icon(Icons.date_range_outlined),
              title: Text('PO date: ${_d(_from)} – ${_d(_to)}'),
              subtitle: const Text(
                  'Excludes draft and cancelled POs. Values excl. GST, after discount; charges not included.',
                  style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.edit_outlined, size: 18),
              onTap: _pickRange),
          // [kept from before] const TabBar(isScrollable: true, tabs: [ all 4 ]),
          TabBar(isScrollable: true, tabs: [
            for (final k in allowed) Tab(text: kPoReportTitles[k]),
          ]),
          Expanded(
              child: FutureBuilder<List<PurchaseOrder>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Center(
                          child: Text('Could not load: ${snap.error}'));
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final pos = snap.data!;
                    // [kept from before] TabBarView(children: [ all 4 ])
                    return TabBarView(children: [
                      for (final k in allowed)
                        switch (k) {
                          AppScreenKeys.reportsPoOpen => _openPos(pos, money),
                          AppScreenKeys.reportsPoPending => _pending(pos),
                          AppScreenKeys.reportsPoUnbilled =>
                            _notBilled(pos, money),
                          _ => _byVendor(pos, money),
                        },
                    ]);
                  })),
        ]),
      ),
    );
  }

  // NEW: share the CSV and show a message if it fails (instead of a red error)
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
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not download the CSV: $e')));
    }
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
              // [kept from before] errors were not caught
              // onPressed: csvRows.isEmpty
              //     ? null
              //     : () => CsvExportService.exportAndShare(
              //         fileName: fileName, rows: [header, ...csvRows]))),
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
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        const Spacer(),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]));

  // 1 ── Open POs
  Widget _openPos(List<PurchaseOrder> pos, String Function(int) money) {
    final open = pos
        .where((p) =>
            p.isOpen || (p.status == kPoClosed && p.billingStatus != kBillFull))
        .toList();
    var tOrd = 0, tRcv = 0, tBill = 0;
    final rows = <List<String>>[];
    final tiles = <Widget>[];
    for (final p in open) {
      var ord = 0, rcv = 0, bill = 0;
      for (final l in p.lines) {
        ord += _value(l, l.quantity);
        rcv += _value(l, l.receivedQty);
        bill += _value(l, l.billedQty);
      }
      tOrd += ord;
      tRcv += rcv;
      tBill += bill;
      rows.add([
        p.poNumber,
        _d(p.poDate),
        p.vendorName ?? '',
        poStatusLabel(p.status),
        billStatusLabel(p.billingStatus),
        _csvMoney(ord),
        _csvMoney(rcv),
        _csvMoney(bill),
        _csvMoney(ord - rcv),
      ]);
      tiles.add(ListTile(
          title: Text('${p.poNumber} · ${p.vendorName ?? ''}'),
          subtitle: Text(
              '${_d(p.poDate)} · ${poStatusLabel(p.status)} · ${billStatusLabel(p.billingStatus)}\n'
              'Ordered ${money(ord)} · Received ${money(rcv)} · Billed ${money(bill)}'),
          trailing:
              Text('Open\n${money(ord - rcv)}', textAlign: TextAlign.right),
          isThreeLine: true));
    }
    return _table(
        fileName: 'Open_POs.csv',
        header: const [
          'PO',
          'Date',
          'Vendor',
          'Status',
          'Billing',
          'Ordered',
          'Received',
          'Billed',
          'Open to receive'
        ],
        csvRows: rows,
        tiles: tiles,
        footer: _total('Ordered ${money(tOrd)} · Received ${money(tRcv)}',
            'Billed ${money(tBill)}'));
  }

  // 2 ── Pending deliveries (line level)
  Widget _pending(List<PurchaseOrder> pos) {
    final today = DateTime.now();
    final rows = <List<String>>[];
    final tiles = <Widget>[];
    for (final p in pos
        .where((p) => p.status == kPoReleased || p.status == kPoPartReceived)) {
      for (final l in p.lines.where((l) => l.openToReceive > 0)) {
        final due = l.deliveryDate ?? p.deliveryDate;
        final overdue = due != null &&
            due.isBefore(DateTime(today.year, today.month, today.day));
        rows.add([
          p.poNumber,
          p.vendorName ?? '',
          l.name,
          _n(l.quantity),
          _n(l.receivedQty),
          _n(l.openToReceive),
          l.unit,
          _d(due),
          overdue ? 'OVERDUE' : '',
        ]);
        tiles.add(ListTile(
            leading: Icon(overdue ? Icons.warning_amber : Icons.schedule,
                color: overdue ? Colors.red : Colors.grey),
            title: Text(l.name),
            subtitle: Text('${p.poNumber} · ${p.vendorName ?? ''}'
                '${due == null ? '' : ' · due ${_d(due)}'}'),
            trailing: Text('${_n(l.openToReceive)} ${l.unit}',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: overdue ? Colors.red : null))));
      }
    }
    return _table(
        fileName: 'PO_pending_deliveries.csv',
        header: const [
          'PO',
          'Vendor',
          'Item',
          'Ordered',
          'Received',
          'Open',
          'Unit',
          'Due',
          'Overdue'
        ],
        csvRows: rows,
        tiles: tiles);
  }

  // 3 ── Received not billed (goods in, vendor bill missing)
  Widget _notBilled(List<PurchaseOrder> pos, String Function(int) money) {
    var total = 0;
    final rows = <List<String>>[];
    final tiles = <Widget>[];
    for (final p in pos) {
      for (final l in p.lines.where((l) => l.openToBill > 0)) {
        final v = _value(l, l.openToBill);
        total += v;
        rows.add([
          p.poNumber,
          p.vendorName ?? '',
          l.name,
          _n(l.receivedQty),
          _n(l.billedQty),
          _n(l.openToBill),
          _csvMoney(v),
        ]);
        tiles.add(ListTile(
            title: Text(l.name),
            subtitle: Text('${p.poNumber} · ${p.vendorName ?? ''}\n'
                'Received ${_n(l.receivedQty)} · billed ${_n(l.billedQty)}'),
            isThreeLine: true,
            trailing: Text(money(v),
                style: const TextStyle(fontWeight: FontWeight.bold))));
      }
    }
    return _table(
        fileName: 'PO_received_not_billed.csv',
        header: const [
          'PO',
          'Vendor',
          'Item',
          'Received',
          'Billed',
          'To bill',
          'Value'
        ],
        csvRows: rows,
        tiles: tiles,
        footer: _total('Waiting for vendor bills', money(total)));
  }

  // 4 ── By vendor
  Widget _byVendor(List<PurchaseOrder> pos, String Function(int) money) {
    final byV =
        <String, List<int>>{}; // name → [count, ordered, received, billed]
    for (final p in pos) {
      final k = p.vendorName ?? '-';
      final t = byV.putIfAbsent(k, () => [0, 0, 0, 0]);
      t[0] += 1;
      for (final l in p.lines) {
        t[1] += _value(l, l.quantity);
        t[2] += _value(l, l.receivedQty);
        t[3] += _value(l, l.billedQty);
      }
    }
    final names = byV.keys.toList()
      ..sort((a, b) => byV[b]![1].compareTo(byV[a]![1]));
    return _table(fileName: 'PO_by_vendor.csv', header: const [
      'Vendor',
      'POs',
      'Ordered',
      'Received',
      'Billed'
    ], csvRows: [
      for (final n in names)
        [
          n,
          '${byV[n]![0]}',
          _csvMoney(byV[n]![1]),
          _csvMoney(byV[n]![2]),
          _csvMoney(byV[n]![3])
        ]
    ], tiles: [
      for (final n in names)
        ListTile(
            title: Text(n),
            subtitle: Text(
                '${byV[n]![0]} PO(s) · received ${money(byV[n]![2])} · billed ${money(byV[n]![3])}'),
            trailing: Text(money(byV[n]![1]),
                style: const TextStyle(fontWeight: FontWeight.bold))),
    ]);
  }
}
