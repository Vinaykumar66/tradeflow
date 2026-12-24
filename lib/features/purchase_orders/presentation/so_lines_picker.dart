// "Add from sales order" (Phase B, request 4): pick a sales order, then the
// lines and quantities to buy. Each PO line keeps a link to its SO line
// (soItemId), account "Sales order": stock goes up at goods receipt and the
// SO's invoice takes it out again (D-43). Bundle lines are never ordered –
// their items are (request 10: buy the parts, sell the bundle).

import 'package:flutter/material.dart';
import '../../../shared/models/invoice.dart';
import '../../../shared/models/tax_code.dart';
import '../../sales_orders/data/sales_order_repository.dart';
import '../domain/purchase_order_models.dart';
import 'po_line_sheets.dart' show kPoButtonStyle, taxCodeIdForRate;

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

typedef SoPick = ({String soId, String soNumber, List<PoLine> lines});

Future<SoPick?> pickFromSalesOrder(
  BuildContext context, {
  required String businessId,
  String? soId, // null = let the user choose the SO first
  required List<TaxCode> taxCodes,
  required bool itcEligible,
  Map<String, double> alreadyInDraft = const {}, // soItemId → qty on this PO
}) async {
  final repo = SalesOrderRepository();
  var id = soId;
  if (id == null) {
    final list = await repo.openForOrdering(businessId);
    if (!context.mounted) return null;
    final chosen = await showModalBottomSheet<Invoice>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _SoChooser(list: list));
    if (chosen == null) return null;
    id = chosen.id;
  }
  final view = await repo.fetch(id);
  if (view == null || !context.mounted) return null;
  return showModalBottomSheet<SoPick>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SoLinesSheet(
          view: view,
          repo: repo,
          taxCodes: taxCodes,
          itcEligible: itcEligible,
          alreadyInDraft: alreadyInDraft));
}

// ── step 1: choose the sales order ──
class _SoChooser extends StatefulWidget {
  final List<Invoice> list;
  const _SoChooser({required this.list});
  @override
  State<_SoChooser> createState() => _SoChooserState();
}

class _SoChooserState extends State<_SoChooser> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final shown = widget.list
        .where((s) =>
            q.isEmpty ||
            s.invoiceNumber.toLowerCase().contains(q) ||
            (s.customerName ?? '').toLowerCase().contains(q))
        .toList();
    return SafeArea(
        child: Padding(
            padding:
                EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: ListView(shrinkWrap: true, children: [
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Choose a sales order',
                      style: TextStyle(fontWeight: FontWeight.bold))),
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                      decoration: const InputDecoration(
                          hintText: 'Search SO number or customer...',
                          prefixIcon: Icon(Icons.search)),
                      onChanged: (v) => setState(() => _q = v))),
              for (final s in shown)
                ListTile(
                    title: Text(s.invoiceNumber),
                    subtitle: Text(
                        '${s.customerName ?? 'Walk-in'} · ${s.issueDate.day}/${s.issueDate.month}/${s.issueDate.year} · ${soStatusLabel(s.status)}'),
                    onTap: () => Navigator.pop(context, s)),
              if (shown.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No open sales orders.',
                        style: TextStyle(color: Colors.grey))),
            ])));
  }
}

// ── step 2: lines and quantities ──
class _SoLinesSheet extends StatefulWidget {
  final SalesOrderView view;
  final SalesOrderRepository repo;
  final List<TaxCode> taxCodes;
  final bool itcEligible;
  final Map<String, double> alreadyInDraft;
  const _SoLinesSheet({
    required this.view,
    required this.repo,
    required this.taxCodes,
    required this.itcEligible,
    required this.alreadyInDraft,
  });
  @override
  State<_SoLinesSheet> createState() => _SoLinesSheetState();
}

class _SoLinesSheetState extends State<_SoLinesSheet> {
  // open = SO qty − already on POs − already on this (unsaved) PO
  double _open(SoLine l) {
    final v = l.openToOrder - (widget.alreadyInDraft[l.id] ?? 0);
    return v < 0 ? 0 : v;
  }

  late final List<SoLine> _lines =
      widget.view.lines.where((l) => _open(l) > 0).toList();
  late final Map<String, TextEditingController> _qty = {
    for (final l in _lines) l.id: TextEditingController(text: _n(_open(l)))
  };
  late final Set<String> _on = {for (final l in _lines) l.id};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final picked = <SoLine, double>{};
    for (final l in _lines.where((l) => _on.contains(l.id))) {
      final q = double.tryParse(_qty[l.id]!.text.trim()) ?? 0;
      if (q <= 0) continue;
      if (q > _open(l)) {
        setState(() => _error = '${l.name}: only ${_n(_open(l))} is open.');
        return;
      }
      picked[l] = q;
    }
    if (picked.isEmpty) {
      setState(() => _error = 'Tick at least one line with a quantity.');
      return;
    }
    setState(() => _busy = true);
    // purchase price + purchase GST rate from the catalog
    final costs = await widget.repo
        .productCosts([for (final l in picked.keys) l.productId!]);
    final lines = [
      for (final e in picked.entries)
        PoLine(
          productId: e.key.productId,
          name: e.key.name,
          description: e.key.bundleName == null
              ? null
              : 'Part of ${e.key.bundleName}',
          hsnSacCode: e.key.hsnSacCode,
          unit: e.key.unit,
          quantity: e.value,
          unitPrice: costs[e.key.productId]?.cost ?? 0, // vendor rate: check
          // [kept from before] taxRate: costs[e.key.productId]?.rate ?? e.key.taxRate,
          // D-62: a bundle line keeps the GST of its bundle method (as on the SO)
          taxRate: e.key.isBundleHeader
              ? e.key.taxRate
              : (costs[e.key.productId]?.rate ?? e.key.taxRate),
          taxCodeId: taxCodeIdForRate(
              widget.taxCodes,
              e.key.isBundleHeader
                  ? e.key.taxRate
                  : (costs[e.key.productId]?.rate ?? e.key.taxRate)),
          accountType: kAcctSalesOrder,
          soItemId: e.key.id,
          itcEligible: widget.itcEligible,
        )
    ];
    if (!mounted) return;
    Navigator.pop<SoPick>(context, (
      soId: widget.view.so.id,
      soNumber: widget.view.so.invoiceNumber,
      lines: lines
    ));
  }

  @override
  Widget build(BuildContext context) {
    const kb = TextInputType.numberWithOptions(decimal: true);
    final so = widget.view.so;
    return SafeArea(
        child: Padding(
            padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 16),
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Text('${so.invoiceNumber} · ${so.customerName ?? 'Walk-in'}',
                      style: Theme.of(context).textTheme.titleMedium),
                  const Text(
                      'Lines still to be ordered. Bundles are ordered as their items. '
                      'Rates come from the catalog cost price – check them on the PO.',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 8),
                  if (_lines.isEmpty)
                    const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Everything on this sales order is already on a PO.')),
                  for (final l in _lines)
                    Row(children: [
                      Checkbox(
                          value: _on.contains(l.id),
                          onChanged: (v) => setState(() =>
                              v == true ? _on.add(l.id) : _on.remove(l.id))),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(l.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            Text(
                                'SO ${_n(l.quantity)} ${l.unit} · on POs ${_n(l.orderedQty)}'
                                '${l.bundleName == null ? '' : ' · part of ${l.bundleName}'}',
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.grey)),
                          ])),
                      const SizedBox(width: 8),
                      SizedBox(
                          width: 90,
                          child: TextField(
                              controller: _qty[l.id],
                              keyboardType: kb,
                              textAlign: TextAlign.right,
                              decoration: const InputDecoration(
                                  labelText: 'Order qty', isDense: true))),
                    ]),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(_error!,
                            style: const TextStyle(color: Colors.red))),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(
                        onPressed: _busy ? null : () => Navigator.pop(context),
                        child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    ElevatedButton(
                        style: kPoButtonStyle,
                        onPressed: _busy || _lines.isEmpty ? null : _add,
                        child: const Text('Add to PO')),
                  ]),
                ]))));
  }
}
