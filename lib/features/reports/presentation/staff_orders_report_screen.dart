// Staff orders report (hotels) – for internal staff assessment.
// Who took which orders (KOTs), for which tables, on which days.
// Owner/admin only (opened from Admin → Staff orders report).
//
// Tabs: By staff | By table | By day | Orders
// Filters: date range, waiter, table. "Share" sends the order list as CSV.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../data/csv_export_service.dart'; // 2026-12-22: Download CSV
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../admin/application/permission_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../business/application/business_providers.dart';
import '../data/staff_orders_repository.dart';
import '../application/report_access.dart';
import '../../../core/constants/permission_keys.dart';

class StaffOrdersReportScreen extends ConsumerStatefulWidget {
  const StaffOrdersReportScreen({super.key});

  @override
  ConsumerState<StaffOrdersReportScreen> createState() =>
      _StaffOrdersReportScreenState();
}

class _StaffOrdersReportScreenState
    extends ConsumerState<StaffOrdersReportScreen> {
  final _repo = StaffOrdersRepository();

  // Date range (local dates, both days included). Default: today.
  late DateTime _from;
  late DateTime _to;
  String _period = 'today';

  // Filters ('' = all)
  String _waiter = '';
  String _table = '';

  StaffReportData? _data;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _from = DateTime(now.year, now.month, now.day);
    _to = _from;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _repo.load(businessId: bizId, from: _from, to: _to);
      if (!mounted) return;
      setState(() => _data = d);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Period chips ─────────────────────────────────────────────────────
  Future<void> _setPeriod(String p) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (p) {
      case 'today':
        _from = today;
        _to = today;
      case 'yesterday':
        _from = today.subtract(const Duration(days: 1));
        _to = _from;
      case '7days':
        _from = today.subtract(const Duration(days: 6));
        _to = today;
      case 'month':
        _from = DateTime(today.year, today.month, 1);
        _to = today;
      case 'custom':
        final picked = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2024),
          lastDate: today,
          initialDateRange: DateTimeRange(start: _from, end: _to),
        );
        if (picked == null) return; // cancelled: keep old range
        _from = picked.start;
        _to = picked.end;
    }
    setState(() => _period = p);
    _load();
  }

  // ── Filtered lists ───────────────────────────────────────────────────
  List<StaffOrder> get _orders => (_data?.orders ?? const <StaffOrder>[])
      .where((o) =>
          (_waiter.isEmpty || o.waiterKey == _waiter) &&
          (_table.isEmpty || o.tableNo == _table))
      .toList();

  List<StaffBill> get _bills => (_data?.bills ?? const <StaffBill>[])
      .where((b) =>
          (_waiter.isEmpty || b.waiterKey == _waiter) &&
          (_table.isEmpty || b.tableNo == _table))
      .toList();

  // ── Helpers ──────────────────────────────────────────────────────────
  String _money(int paise) {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    return CurrencyFormatter.format(paise,
        sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? false);
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  String _day(DateTime d) => '${d.day.toString().padLeft(2, '0')} '
      '${_months[d.month - 1]} ${d.year}';
  String _time(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
  String _qty(double q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

  String get _rangeText =>
      _from == _to ? _day(_from) : '${_day(_from)} – ${_day(_to)}';

  // ── Share as CSV ─────────────────────────────────────────────────────
  void _shareCsv() {
    final rows = _orders;
    if (rows.isEmpty) return;
    String c(String v) => '"${v.replaceAll('"', '""')}"';
    final b = StringBuffer('Date,Time,KOT,Table,Waiter,Items,Value,Status\n');
    for (final o in rows) {
      b.writeln([
        c(_day(o.when)),
        c(_time(o.when)),
        c(o.kotNo),
        c(o.tableNo),
        c(o.waiterLabel),
        _qty(o.items),
        (o.total / 100).toStringAsFixed(2), // rupees, no symbol
        c(o.status),
      ].join(','));
    }
    // [kept from before] Share.share(b.toString(), subject: 'Staff orders $_rangeText');
    _downloadCsv(rows);
  }

  // 2026-12-22: download the order list as a CSV file (same columns)
  Future<void> _downloadCsv(List<StaffOrder> rows) async {
    try {
      final where = await CsvExportService.exportAndShare(
          fileName: 'Staff_orders_$_rangeText.csv'
              .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_'),
          rows: [
            ['Date', 'Time', 'KOT', 'Table', 'Waiter', 'Items', 'Value', 'Status'],
            for (final o in rows)
              [
                _day(o.when),
                _time(o.when),
                o.kotNo,
                o.tableNo,
                o.waiterLabel,
                _qty(o.items),
                (o.total / 100).toStringAsFixed(2), // rupees, no symbol
                o.status,
              ]
          ]);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(where)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not download the CSV: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // ↓↓ [kept from before] old check: owner/admin only
    // // Owner/admin only (D-28) – staff assessment data
    // final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;
    // if (!isFullAccessRole(role)) {
    //   return Scaffold(
    //     appBar: CustomAppBar(title: 'Staff orders report'),
    //     // AppBar(title: const Text('Staff orders report')),
    //     body:
    //         Center(child: Text('Only the owner or admin can see this report.')),
    //   );
    // }
    // ↑↑ [kept from before] end
    // Permission Settings → STAFF ORDERS REPORT → View (owner/admin always)
    if (!ref.watch(reportAccessProvider(AppScreenKeys.reportsStaff))) {
      return Scaffold(
        appBar: CustomAppBar(title: 'Staff orders report'),
        body: const Center(
            child: Text('No access to this report.\n'
                'Ask the owner or admin to allow it in Permission Settings.',
                textAlign: TextAlign.center)),
      );
    }

    final all = _data?.orders ?? const <StaffOrder>[];
    // Dropdown choices come from the loaded data
    final waiters = <String, String>{
      for (final o in all) o.waiterKey: o.waiterLabel
    };
    final tables = {for (final o in all) o.tableNo}.toList()..sort();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: CustomAppBar(
            title: 'Staff orders report',
            actions: [
              IconButton(
                  // [kept from before] tooltip: 'Share as CSV',
                  // [kept from before] icon: const Icon(Icons.share_outlined),
                  tooltip: 'Download CSV',
                  icon: const Icon(Icons.download_outlined),
                  onPressed: _orders.isEmpty ? null : _shareCsv),
              IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: _loading ? null : _load),
            ],
            bottom: const TabBar(isScrollable: true, tabs: [
              Tab(text: 'By staff'),
              Tab(text: 'By table'),
              Tab(text: 'By day'),
              Tab(text: 'Orders'),
            ])),
        // AppBar(
        //   title: const Text('Staff orders report'),
        //   actions: [
        //     IconButton(
        //         tooltip: 'Share as CSV',
        //         icon: const Icon(Icons.share_outlined),
        //         onPressed: _orders.isEmpty ? null : _shareCsv),
        //     IconButton(
        //         tooltip: 'Refresh',
        //         icon: const Icon(Icons.refresh),
        //         onPressed: _loading ? null : _load),
        //   ],
        //   bottom: const TabBar(isScrollable: true, tabs: [
        //     Tab(text: 'By staff'),
        //     Tab(text: 'By table'),
        //     Tab(text: 'By day'),
        //     Tab(text: 'Orders'),
        //   ]),
        // ),
        body: Column(children: [
          // Period chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              for (final p in const [
                ('today', 'Today'),
                ('yesterday', 'Yesterday'),
                ('7days', 'Last 7 days'),
                ('month', 'This month'),
                ('custom', 'Pick dates'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(p.$2),
                    selected: _period == p.$1,
                    onSelected: (_) => _setPeriod(p.$1),
                  ),
                ),
            ]),
          ),
          // Waiter + table filters
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: waiters.containsKey(_waiter) ? _waiter : '',
                  decoration: const InputDecoration(
                      labelText: 'Waiter / steward',
                      isDense: true,
                      border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('All')),
                    for (final w in waiters.entries)
                      DropdownMenuItem(
                          value: w.key,
                          child:
                              Text(w.value, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _waiter = v ?? ''),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: tables.contains(_table) ? _table : '',
                  decoration: const InputDecoration(
                      labelText: 'Table',
                      isDense: true,
                      border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('All')),
                    for (final t in tables)
                      DropdownMenuItem(value: t, child: Text(t)),
                  ],
                  onChanged: (v) => setState(() => _table = v ?? ''),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Row(children: [
              Text(_rangeText,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (_loading)
                const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Could not load: $_error',
                  style: const TextStyle(color: Colors.red)),
            ),
          _summary(),
          _scopeNote(),
          Expanded(
            child: TabBarView(children: [
              _byStaff(),
              _byTable(),
              _byDay(),
              _orderList(),
            ]),
          ),
        ]),
      ),
    );
  }

  // ── Summary row ──────────────────────────────────────────────────────
  Widget _summary() {
    final o = _orders;
    final live = o.where((x) => !x.isCancelled);
    final value = live.fold<int>(0, (s, x) => s + x.total);
    final items = live.fold<double>(0, (s, x) => s + x.items);
    final tips = _bills.fold<int>(0, (s, b) => s + b.tip);
    Widget card(String label, String v) => Expanded(
          child: Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            decoration: BoxDecoration(
                color: Colors.blueGrey.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(8)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(label,
                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 0),
      child: Row(children: [
        card('Orders (KOTs)', '${live.length}'),
        card('Items', _qty(items)),
        card('Order value', _money(value)),
        card('Tips', _money(tips)),
      ]),
    );
  }

  // Scope limits (reports must show them)
  Widget _scopeNote() => const Padding(
        padding: EdgeInsets.fromLTRB(12, 6, 12, 4),
        child: Text(
          'Counts KOTs by the time they were made. Order value includes GST, '
          'without tip. Cancelled KOTs are counted separately and not in value. '
          'Tips come from bills; a bill\'s tip goes to the waiter of its first KOT. '
          'Bills made without a table are not included.',
          style: TextStyle(fontSize: 11, color: Colors.grey),
        ),
      );

  Widget _empty() => const Center(child: Text('No orders in this period'));

  // ── By staff ─────────────────────────────────────────────────────────
  Widget _byStaff() {
    final o = _orders;
    if (o.isEmpty) return _empty();
    final groups = <String, List<StaffOrder>>{};
    for (final x in o) {
      groups.putIfAbsent(x.waiterKey, () => []).add(x);
    }
    final bills = _bills;
    final rows = groups.entries.map((g) {
      final live = g.value.where((x) => !x.isCancelled).toList();
      final myBills = bills.where((b) => b.waiterKey == g.key).toList();
      return (
        label: g.value.first.waiterLabel,
        kots: live.length,
        cancelled: g.value.length - live.length,
        tables: {for (final x in live) x.tableNo}.length,
        items: live.fold<double>(0, (s, x) => s + x.items),
        value: live.fold<int>(0, (s, x) => s + x.total),
        bills: myBills.length,
        tips: myBills.fold<int>(0, (s, b) => s + b.tip),
      );
    }).toList()
      ..sort((a, b) => b.value.compareTo(a.value)); // best first

    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final r in rows)
        Card(
          child: ListTile(
            title: Text(r.label,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              '${r.kots} KOTs · ${r.tables} tables · ${_qty(r.items)} items'
              '${r.cancelled > 0 ? ' · ${r.cancelled} cancelled' : ''}\n'
              'Avg per KOT ${_money(r.kots == 0 ? 0 : r.value ~/ r.kots)}'
              ' · ${r.bills} bills · Tips ${_money(r.tips)}',
              style: const TextStyle(fontSize: 12),
            ),
            isThreeLine: true,
            trailing: Text(_money(r.value),
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
    ]);
  }

  // ── By table ─────────────────────────────────────────────────────────
  Widget _byTable() {
    final o = _orders.where((x) => !x.isCancelled).toList();
    if (o.isEmpty) return _empty();
    final groups = <String, List<StaffOrder>>{};
    for (final x in o) {
      groups.putIfAbsent(x.tableNo, () => []).add(x);
    }
    final keys = groups.keys.toList()..sort();
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final t in keys)
        Builder(builder: (_) {
          final list = groups[t]!;
          final value = list.fold<int>(0, (s, x) => s + x.total);
          final staff = {for (final x in list) x.waiterLabel}.toList();
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                  child: Text(t, style: const TextStyle(fontSize: 12))),
              title: Text('${list.length} KOTs'),
              subtitle: Text('Served by: ${staff.join(', ')}',
                  style: const TextStyle(fontSize: 12)),
              trailing: Text(_money(value),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          );
        }),
    ]);
  }

  // ── By day ───────────────────────────────────────────────────────────
  Widget _byDay() {
    final o = _orders.where((x) => !x.isCancelled).toList();
    if (o.isEmpty) return _empty();
    final groups = <DateTime, List<StaffOrder>>{};
    for (final x in o) {
      final d = DateTime(x.when.year, x.when.month, x.when.day);
      groups.putIfAbsent(d, () => []).add(x);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final d in days)
        Builder(builder: (_) {
          final list = groups[d]!;
          final value = list.fold<int>(0, (s, x) => s + x.total);
          final staff = {for (final x in list) x.waiterKey}.length;
          final tables = {for (final x in list) x.tableNo}.length;
          return Card(
            child: ListTile(
              title: Text(_day(d)),
              subtitle: Text(
                  '${list.length} KOTs · $tables tables · $staff staff',
                  style: const TextStyle(fontSize: 12)),
              trailing: Text(_money(value),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          );
        }),
    ]);
  }

  // ── Orders (every KOT) ───────────────────────────────────────────────
  Widget _orderList() {
    final o = _orders.reversed.toList(); // newest first
    if (o.isEmpty) return _empty();
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: o.length,
      itemBuilder: (_, i) {
        final x = o[i];
        final color = switch (x.status) {
          'cancelled' => Colors.red,
          'open' => Colors.orange,
          _ => Colors.green, // converted = billed
        };
        final statusText = switch (x.status) {
          'cancelled' => 'Cancelled',
          'open' => 'Open',
          'converted' => 'Billed',
          _ => x.status,
        };
        return Card(
          child: ListTile(
            dense: true,
            title: Text('KOT ${x.kotNo} · Table ${x.tableNo}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
                '${_day(x.when)} ${_time(x.when)} · ${x.waiterLabel} · '
                '${_qty(x.items)} items',
                style: const TextStyle(fontSize: 12)),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_money(x.total),
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        decoration:
                            x.isCancelled ? TextDecoration.lineThrough : null)),
                Text(statusText, style: TextStyle(fontSize: 11, color: color)),
              ],
            ),
          ),
        );
      },
    );
  }
}
