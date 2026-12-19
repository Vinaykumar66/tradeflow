// FLIP PO → PURCHASE BILL (vendor invoice, like SAP MIRO).
// • only received, not-yet-billed quantity can be billed (goods receipt first)
// • costs not yet on a bill can be added
// • saving creates a normal purchase bill: vendor outstanding goes up,
//   stock does NOT change again (D-43), non-deductible ITC is recorded (D-46)
// Returns the new bill id (or null).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../business/application/business_providers.dart';
import '../data/purchase_order_repository.dart';
import '../domain/purchase_order_models.dart';

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

class FlipToBillScreen extends ConsumerStatefulWidget {
  final PurchaseOrder po;
  final Set<String> billedCostIds;
  const FlipToBillScreen(
      {super.key, required this.po, required this.billedCostIds});
  @override
  ConsumerState<FlipToBillScreen> createState() => _FlipToBillScreenState();
}

class _FlipToBillScreenState extends ConsumerState<FlipToBillScreen> {
  late final List<PoLine> _lines =
      widget.po.lines.where((l) => l.openToBill > 0).toList();
  late final List<PoCost> _openCosts = widget.po.costs
      .where((c) => !widget.billedCostIds.contains(c.id))
      .toList();
  late final Map<String, TextEditingController> _qty = {
    for (final l in _lines) l.id: TextEditingController(text: _n(l.openToBill))
  };
  late final Set<String> _costOn = {for (final c in _openCosts) c.id};
  final _billNo = TextEditingController();
  DateTime _billDate = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    _billNo.dispose();
    super.dispose();
  }

  double _q(PoLine l) => double.tryParse(_qty[l.id]!.text.trim()) ?? 0;

  // Totals shown at the bottom (same GST calculator as the bill)
  ({int taxable, int tax, int total, int blocked}) _totals(String? buyerState) {
    var taxable = 0, tax = 0, total = 0, blocked = 0;
    final seller = widget.po.vendorState ?? buyerState;
    for (final l in _lines) {
      final q = _q(l);
      if (q <= 0) continue;
      final g = gstFor(
          unitPrice: l.netUnitPrice,
          quantity: q,
          taxRate: l.taxRate,
          sellerState: seller,
          buyerState: buyerState);
      final t = g.cgst + g.sgst + g.igst + g.ugst;
      taxable += g.lineTotal - t;
      tax += t;
      total += g.lineTotal;
      if (!l.itcEligible) blocked += t;
    }
    for (final c in _openCosts.where((c) => _costOn.contains(c.id))) {
      final g = gstFor(
          unitPrice: c.amount,
          quantity: 1,
          taxRate: c.taxRate,
          sellerState: seller,
          buyerState: buyerState);
      final t = g.cgst + g.sgst + g.igst + g.ugst;
      taxable += c.amount;
      tax += t;
      total += g.lineTotal;
      if (!c.itcEligible) blocked += t;
    }
    return (taxable: taxable, tax: tax, total: total, blocked: blocked);
  }

  void _toast(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m), backgroundColor: error ? Colors.red : null));

  Future<void> _save() async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (_billNo.text.trim().isEmpty) {
      _toast("Enter the vendor's bill number.", error: true);
      return;
    }
    final qty = <String, double>{};
    for (final l in _lines) {
      final q = _q(l);
      if (q < 0 || q > l.openToBill) {
        _toast('${l.name}: you can bill up to ${_n(l.openToBill)}.',
            error: true);
        return;
      }
      if (q > 0) qty[l.id] = q;
    }
    final costs =
        _openCosts.where((c) => _costOn.contains(c.id)).toList();
    if (qty.isEmpty && costs.isEmpty) {
      _toast('Nothing selected to bill.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await PurchaseOrderRepository().flipToBill(
          po: widget.po,
          qty: qty,
          costs: costs,
          billNumber: _billNo.text.trim(),
          billDate: _billDate,
          buyerState: biz?.state);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _toast('Could not create the bill: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();
    final t = _totals(biz?.state);
    const kb = TextInputType.numberWithOptions(decimal: true);

    return Scaffold(
      appBar: CustomAppBar(
        title: 'Bill from ${widget.po.poNumber}',
        actions: [
          TextButton(
              onPressed: _saving ? null : _save,
              child: const Text('CREATE BILL',
                  style: TextStyle(fontWeight: FontWeight.bold))),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Vendor: ${widget.po.vendorName ?? '-'}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
            controller: _billNo,
            decoration: const InputDecoration(
                labelText: "Vendor's bill number *",
                hintText: 'as printed on their invoice')),
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Bill date'),
            subtitle:
                Text('${_billDate.day}/${_billDate.month}/${_billDate.year}'),
            onTap: () async {
              final d = await showDatePicker(
                  context: context,
                  initialDate: _billDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)));
              if (d != null) setState(() => _billDate = d);
            }),
        const Divider(),
        Text('Received and not yet billed',
            style: Theme.of(context).textTheme.titleSmall),
        if (_lines.isEmpty)
          const Padding(
              padding: EdgeInsets.all(12),
              child: Text('No received quantity is waiting for a bill.',
                  style: TextStyle(color: Colors.grey))),
        for (final l in _lines)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(l.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              '${money(l.netUnitPrice)} / ${l.unit} · GST ${_n(l.taxRate)}%'
                              '${l.itcEligible ? '' : ' · non-deductible'}',
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.grey)),
                          Text('Open to bill: ${_n(l.openToBill)}',
                              style: const TextStyle(fontSize: 11)),
                        ])),
                    SizedBox(
                        width: 90,
                        child: TextField(
                            controller: _qty[l.id],
                            keyboardType: kb,
                            textAlign: TextAlign.right,
                            decoration: const InputDecoration(
                                labelText: 'Bill qty', isDense: true),
                            onChanged: (_) => setState(() {}))),
                  ]))),
        if (_openCosts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Charges on this PO',
              style: Theme.of(context).textTheme.titleSmall),
          for (final c in _openCosts)
            CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _costOn.contains(c.id),
                title: Text(c.name),
                subtitle: Text(
                    '${money(c.amount)} + GST ${_n(c.taxRate)}%'
                    '${c.itcEligible ? '' : ' · non-deductible'}'),
                onChanged: (v) => setState(() =>
                    v == true ? _costOn.add(c.id) : _costOn.remove(c.id))),
        ],
        const Divider(height: 32),
        _row('Taxable value', money(t.taxable)),
        _row('GST', money(t.tax)),
        if (t.blocked > 0)
          _row('  of which non-deductible', money(t.blocked)),
        _row('Bill total', money(t.total), bold: true),
        const SizedBox(height: 8),
        const Text(
            'Stock does not change here – it went up at goods receipt. '
            'The vendor balance goes up by the bill total.',
            style: TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }

  Widget _row(String l, String v, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Text(l,
            style:
                TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        const Spacer(),
        Text(v,
            style:
                TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
      ]));
}
