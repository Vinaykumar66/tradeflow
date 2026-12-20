// BILL AGAINST PO (Purchases → app bar). For the person who posts vendor
// invoices: needs Purchases → Create only, NOT access to Purchase Orders.
// Lists POs with received, not-yet-billed quantity; tapping one opens the
// same "flip to bill" screen the PO uses (D-43: no stock change, vendor
// balance goes up, non-deductible ITC recorded).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../business/application/business_providers.dart';
import '../data/purchase_order_repository.dart';
import '../domain/purchase_order_models.dart';
import 'flip_to_bill_screen.dart';

String _d(DateTime d) => '${d.day}/${d.month}/${d.year}';

class BillAgainstPoScreen extends ConsumerStatefulWidget {
  const BillAgainstPoScreen({super.key});
  @override
  ConsumerState<BillAgainstPoScreen> createState() =>
      _BillAgainstPoScreenState();
}

class _BillAgainstPoScreenState extends ConsumerState<BillAgainstPoScreen> {
  final _repo = PurchaseOrderRepository();
  Future<List<PurchaseOrder>>? _future;
  String? _bizId;
  String _q = '';

  void _reload() {
    // [kept from before] if (_bizId != null) setState(() => _future = _repo.billable(_bizId!));
    // (an arrow here returns the Future from setState → Flutter assert)
    if (_bizId == null) return;
    final future = _repo.billable(_bizId!);
    setState(() {
      _future = future;
    });
  }

  Future<void> _open(PurchaseOrder po) async {
    final billed =
        await _repo.billedCostIds(po.id, [for (final c in po.costs) c.id]);
    if (!mounted) return;
    final id = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => FlipToBillScreen(po: po, billedCostIds: billed)));
    if (id != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Purchase bill created – vendor balance updated')));
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    if (biz != null && biz.id != _bizId) {
      _bizId = biz.id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
    }
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();

    return Scaffold(
      appBar: CustomAppBar(title: 'Bill against PO'),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
                decoration: InputDecoration(
                    hintText: 'Search PO number or vendor...',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10))),
                onChanged: (v) => setState(() => _q = v.toLowerCase()))),
        Expanded(
            child: FutureBuilder<List<PurchaseOrder>>(
                future: _future,
                builder: (_, snap) {
                  if (snap.hasError) {
                    return Center(child: Text('Could not load: ${snap.error}'));
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final list = snap.data!
                      .where((p) =>
                          _q.isEmpty ||
                          p.poNumber.toLowerCase().contains(_q) ||
                          (p.vendorName ?? '').toLowerCase().contains(_q))
                      .toList();
                  if (list.isEmpty) {
                    return const Center(
                        child: Text('No received goods waiting for a bill',
                            style: TextStyle(color: Colors.grey)));
                  }
                  return ListView(children: [
                    for (final p in list)
                      Card(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          child: ListTile(
                              title: Text('${p.poNumber} · ${p.vendorName ?? ''}'),
                              subtitle: Text(
                                  '${_d(p.poDate)} · ${p.lines.where((l) => l.openToBill > 0).length} line(s) to bill'),
                              trailing: Text(
                                  money(p.lines.fold<int>(
                                      0,
                                      (s, l) =>
                                          s +
                                          (l.netUnitPrice * l.openToBill)
                                              .round())),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              onTap: () => _open(p))),
                  ]);
                })),
      ]),
    );
  }
}
