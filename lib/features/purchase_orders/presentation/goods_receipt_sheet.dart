// Goods receipt (D-43): quantities received now, per open PO line.
// Saving adds stock for Stock lines (database trigger grn_item_sync).
// Returns true when a receipt was saved.

import 'package:flutter/material.dart';
import '../data/purchase_order_repository.dart';
import '../domain/purchase_order_models.dart';
import 'po_line_sheets.dart' show kPoButtonStyle;

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

Future<bool> showGoodsReceiptSheet(
    BuildContext context, PurchaseOrder po) async {
  final r = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _GoodsReceiptSheet(po: po));
  return r == true;
}

class _GoodsReceiptSheet extends StatefulWidget {
  final PurchaseOrder po;
  const _GoodsReceiptSheet({required this.po});
  @override
  State<_GoodsReceiptSheet> createState() => _GoodsReceiptSheetState();
}

class _GoodsReceiptSheetState extends State<_GoodsReceiptSheet> {
  late final List<PoLine> _open =
      widget.po.lines.where((l) => l.openToReceive > 0).toList();
  // one quantity box per open line, filled with the full open quantity
  late final Map<String, TextEditingController> _qty = {
    for (final l in _open)
      l.id: TextEditingController(text: _n(l.openToReceive))
  };
  final _note = TextEditingController();
  final _remarks = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _qty.values) {
      c.dispose();
    }
    _note.dispose();
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final qty = <String, double>{};
    for (final l in _open) {
      final q = double.tryParse(_qty[l.id]!.text.trim()) ?? 0;
      if (q < 0) {
        setState(() => _error = 'Quantity cannot be negative (${l.name}).');
        return;
      }
      if (q > l.openToReceive) {
        setState(() => _error =
            '${l.name}: only ${_n(l.openToReceive)} is still open on this PO.');
        return;
      }
      if (q > 0) qty[l.id] = q;
    }
    if (qty.isEmpty) {
      setState(() => _error = 'Enter at least one received quantity.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await PurchaseOrderRepository().receive(
          po: widget.po,
          qty: qty,
          receiptDate: _date,
          deliveryNote: _note.text,
          notes: _remarks.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = 'Could not save the receipt: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const kb = TextInputType.numberWithOptions(decimal: true);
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
                  // [kept from before] Text('Receive goods – ${widget.po.poNumber}',
                  Text('Goods / service receipt – ${widget.po.poNumber}',
                      style: Theme.of(context).textTheme.titleMedium),
                  const Text(
                      'Stock goes up now for Stock lines. GL lines are only confirmed.',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_outlined),
                      title: const Text('Receipt date'),
                      subtitle:
                          Text('${_date.day}/${_date.month}/${_date.year}'),
                      onTap: () async {
                        final d = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(2020),
                            lastDate:
                                DateTime.now().add(const Duration(days: 1)));
                        if (d != null) setState(() => _date = d);
                      }),
                  TextField(
                      controller: _note,
                      decoration: const InputDecoration(
                          labelText: "Vendor's delivery challan no.",
                          isDense: true)),
                  const SizedBox(height: 8),
                  for (final l in _open)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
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
                                    'Ordered ${_n(l.quantity)} · received ${_n(l.receivedQty)}'
                                    // [kept from before] '${l.accountType == kAcctGl ? ' · GL' : ''}',
                                    '${l.accountType == kAcctGl ? ' · service / expense' : ''}',
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey)),
                              ])),
                          const SizedBox(width: 8),
                          SizedBox(
                              width: 150,
                              child: TextField(
                                  // intrinsicWidth: true,
                                  controller: _qty[l.id],
                                  keyboardType: kb,
                                  textAlign: TextAlign.right,
                                  decoration: InputDecoration(
                                      labelText: 'Receive (${l.unit})',
                                      isDense: true))),
                        ])),
                  TextField(
                      controller: _remarks,
                      decoration: const InputDecoration(
                          labelText: 'Remarks (damage, short supply …)',
                          isDense: true)),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(_error!,
                            style: const TextStyle(color: Colors.red))),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(
                        onPressed:
                            _saving ? null : () => Navigator.pop(context),
                        child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                        style: kPoButtonStyle,
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.move_to_inbox_outlined),
                        label: const Text('Save receipt'),
                        onPressed: _saving ? null : _save),
                  ]),
                ]))));
  }
}
