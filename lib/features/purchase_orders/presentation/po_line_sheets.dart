// Bottom sheets to edit one PO line or one PO cost.
// They return an edited COPY (or null when cancelled), so the PO screen
// only changes when the user taps Done.

import 'package:flutter/material.dart';
import '../domain/purchase_order_models.dart';
import '../../../shared/models/tax_code.dart';
import '../../../shared/widgets/responsive_fields.dart';

/// The app theme makes ElevatedButtons full width (minimum width = infinity).
/// Inside a Row, Wrap or dialog that has no width limit, so layout fails and
/// the sheet never shows. Buttons in the PO module use this compact size.
final ButtonStyle kPoButtonStyle =
    ElevatedButton.styleFrom(minimumSize: const Size(64, 40));

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
String _p(int paise) => paise == 0 ? '' : (paise / 100).toStringAsFixed(2);
int _paise(String t) => ((double.tryParse(t.trim()) ?? 0) * 100).round();
double _d(String t) => double.tryParse(t.trim()) ?? 0;
String _date(DateTime? d) => d == null ? 'Not set' : '${d.day}/${d.month}/${d.year}';

/// Dropdown of active GL accounts (D-44)
class GlAccountDropdown extends StatelessWidget {
  final List<GlAccount> accounts;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  const GlAccountDropdown({
    super.key,
    required this.accounts,
    required this.value,
    required this.onChanged,
    this.label = 'GL account *',
  });

  @override
  Widget build(BuildContext context) {
    final active = accounts.where((a) => a.isActive || a.id == value).toList();
    if (active.isEmpty) {
      return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
              'No GL accounts yet. Add them in Settings → GL accounts.',
              style: TextStyle(color: Colors.orange)));
    }
    return DropdownButtonFormField<String>(
      // a deleted / unknown id must not crash the dropdown
      value: active.any((a) => a.id == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final a in active)
          DropdownMenuItem(
              value: a.id,
              child: Text(a.label, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: onChanged,
    );
  }
}

/// Tax code of a line / charge (change 1). Picking a code sets the GST %.
/// "Manual rate" (null) lets the user type the % as before.
class TaxCodeDropdown extends StatelessWidget {
  final List<TaxCode> codes;
  final String? value;
  final ValueChanged<TaxCode?>? onChanged; // null = read only
  const TaxCodeDropdown(
      {super.key, required this.codes, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final active = codes.where((c) => c.isActive || c.id == value).toList();
    return DropdownButtonFormField<String?>(
      value: active.any((c) => c.id == value) ? value : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Tax code', isDense: true),
      items: [
        const DropdownMenuItem<String?>(
            value: null, child: Text('Manual rate (type GST %)')),
        for (final c in active)
          DropdownMenuItem<String?>(
              value: c.id,
              child: Text(c.displayLabel, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: onChanged == null
          ? null
          : (id) => onChanged!(
              id == null ? null : active.firstWhere((c) => c.id == id)),
    );
  }
}

/// First active tax code with this rate (to pre-select one for a product)
String? taxCodeIdForRate(List<TaxCode> codes, double rate) {
  for (final c in codes) {
    if (c.isActive && c.rate == rate) return c.id;
  }
  return null;
}

// ─────────────────────────────────────────────────────────────────────────
// PO LINE
// ─────────────────────────────────────────────────────────────────────────
Future<PoLine?> showPoLineSheet(
  BuildContext context, {
  required PoLine line,
  required List<GlAccount> accounts,
  required bool readOnly,
  required bool businessItcEligible,
  List<TaxCode> taxCodes = const [],
}) =>
    showModalBottomSheet<PoLine>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _PoLineSheet(
            line: line.copy(),
            accounts: accounts,
            readOnly: readOnly,
            businessItcEligible: businessItcEligible,
            taxCodes: taxCodes));

class _PoLineSheet extends StatefulWidget {
  final PoLine line;
  final List<GlAccount> accounts;
  final bool readOnly;
  final bool businessItcEligible;
  final List<TaxCode> taxCodes;
  const _PoLineSheet({
    required this.line,
    required this.accounts,
    required this.readOnly,
    required this.businessItcEligible,
    this.taxCodes = const [],
  });
  @override
  State<_PoLineSheet> createState() => _PoLineSheetState();
}

class _PoLineSheetState extends State<_PoLineSheet> {
  late final PoLine l = widget.line;
  late final _name = TextEditingController(text: l.name);
  late final _desc = TextEditingController(text: l.description ?? '');
  late final _hsn = TextEditingController(text: l.hsnSacCode ?? '');
  late final _unit = TextEditingController(text: l.unit);
  late final _qty = TextEditingController(text: _n(l.quantity));
  late final _price = TextEditingController(text: _p(l.unitPrice));
  late final _disc = TextEditingController(text: _n(l.discountPct));
  late final _tax = TextEditingController(text: _n(l.taxRate));
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _desc, _hsn, _unit, _qty, _price, _disc, _tax]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    // copy the fields back into the line
    l.name = _name.text.trim();
    l.description = _desc.text.trim();
    l.hsnSacCode = _hsn.text.trim();
    l.unit = _unit.text.trim().isEmpty ? 'pcs' : _unit.text.trim();
    l.quantity = _d(_qty.text);
    l.unitPrice = _paise(_price.text);
    l.discountPct = _d(_disc.text);
    l.taxRate = _d(_tax.text);

    String? problem;
    if (l.name.isEmpty) {
      problem = 'Enter the item name.';
    } else if (l.quantity <= 0) {
      problem = 'Quantity must be more than 0.';
    } else if (l.unitPrice <= 0) {
      problem = 'Enter the price.';
    } else if (l.discountPct < 0 || l.discountPct > 100) {
      problem = 'Discount must be between 0 and 100 %.';
    } else if (l.accountType == kAcctGl && l.glAccountId == null) {
      problem = 'Pick the GL account for this line.';
    } else if (l.accountType == kAcctStock && l.productId == null) {
      problem = 'Only catalog products can go to stock. Use "GL expense".';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.pop(context, l);
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
        context: context,
        initialDate: l.deliveryDate ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 730)));
    if (d != null) setState(() => l.deliveryDate = d);
  }

  @override
  Widget build(BuildContext context) {
    final ro = widget.readOnly;
    const kb = TextInputType.numberWithOptions(decimal: true);
    Widget field(TextEditingController c, String label,
            {TextInputType? type, int flex = 1}) =>
        Expanded(
            flex: flex,
            child: TextField(
                controller: c,
                readOnly: ro,
                keyboardType: type,
                decoration: InputDecoration(labelText: label, isDense: true)));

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
                  Text(ro ? 'Line (locked)' : 'Edit line',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  // [kept from before] Item field moved into ResponsiveFields below
                  // TextField(
                  //     controller: _name,
                  //     readOnly: ro || l.productId != null,
                  //     decoration: const InputDecoration(
                  //         labelText: 'Item *', isDense: true)),
                  // Wide screen: two fields per row; phone: one per row
                  ResponsiveFields(children: [
                    FullWidthField(
                        child: TextField(
                            controller: _name,
                            readOnly: ro || l.productId != null,
                            decoration: const InputDecoration(
                                labelText: 'Item *', isDense: true))),
                    TextField(
                        controller: _qty,
                        readOnly: ro,
                        keyboardType: kb,
                        decoration: const InputDecoration(
                            labelText: 'Qty *', isDense: true)),
                    TextField(
                        controller: _unit,
                        readOnly: ro,
                        decoration: const InputDecoration(
                            labelText: 'Unit', isDense: true)),
                    TextField(
                        controller: _price,
                        readOnly: ro,
                        keyboardType: kb,
                        decoration: const InputDecoration(
                            labelText: 'Rate (excl. tax) *', isDense: true)),
                    TextField(
                        controller: _disc,
                        readOnly: ro,
                        keyboardType: kb,
                        decoration: const InputDecoration(
                            labelText: 'Discount %', isDense: true)),
                    // change 1: tax code decides the GST %
                    TaxCodeDropdown(
                        codes: widget.taxCodes,
                        value: l.taxCodeId,
                        onChanged: ro
                            ? null
                            : (c) => setState(() {
                                  l.taxCodeId = c?.id;
                                  if (c != null) _tax.text = _n(c.rate);
                                })),
                    TextField(
                        controller: _tax,
                        // set by the tax code; typed only for "Manual rate"
                        readOnly: ro || l.taxCodeId != null,
                        keyboardType: kb,
                        decoration: InputDecoration(
                            labelText: 'GST %',
                            helperText:
                                l.taxCodeId != null ? 'From the tax code' : null,
                            isDense: true)),
                    TextField(
                        controller: _hsn,
                        readOnly: ro,
                        decoration: const InputDecoration(
                            labelText: 'HSN/SAC', isDense: true)),
                  ]),
                  // Item text: free text for this line (spec, brand, size …)
                  TextField(
                      controller: _desc,
                      readOnly: ro,
                      minLines: 2,
                      maxLines: 6,
                      keyboardType: TextInputType.multiline,
                      decoration: const InputDecoration(
                          // [kept from before] labelText: 'Description / specification',
                          labelText: 'Item text (specification, brand, size …)',
                          isDense: true)),
                  CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Print item text on the PO'),
                      value: l.printItemText,
                      onChanged: ro
                          ? null
                          : (v) => setState(() => l.printItemText = v ?? true)),
                  // ↓↓ [kept from before] fixed rows, replaced by ResponsiveFields above
                  // Row(children: [
                  //   field(_qty, 'Qty *', type: kb),
                  //   const SizedBox(width: 8),
                  //   field(_unit, 'Unit'),
                  //   const SizedBox(width: 8),
                  //   field(_hsn, 'HSN/SAC', flex: 2),
                  // ]),
                  // Row(children: [
                  //   field(_price, 'Rate (excl. tax) *', type: kb, flex: 2),
                  //   const SizedBox(width: 8),
                  //   field(_disc, 'Disc %', type: kb),
                  //   const SizedBox(width: 8),
                  //   field(_tax, 'GST %', type: kb),
                  // ]),
                  // ↑↑ [kept from before] end
                  const SizedBox(height: 12),
                  // ── account assignment (D-44) ──
                  const Text('Account assignment',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  SegmentedButton<String>(
                    segments: [
                      const ButtonSegment(
                          value: kAcctStock,
                          label: Text('Stock'),
                          icon: Icon(Icons.inventory_2_outlined)),
                      const ButtonSegment(
                          value: kAcctGl,
                          label: Text('GL expense'),
                          icon: Icon(Icons.account_balance_outlined)),
                      // Phase B: only a line taken from a sales order
                      if (l.soItemId != null)
                        const ButtonSegment(
                            value: kAcctSalesOrder,
                            label: Text('Sales order'),
                            icon: Icon(Icons.shopping_bag_outlined)),
                    ],
                    // [kept from before] selected: { l.accountType == kAcctGl ? kAcctGl : kAcctStock },
                    selected: {
                      l.accountType == kAcctSalesOrder && l.soItemId == null
                          ? kAcctStock
                          : l.accountType
                    },
                    onSelectionChanged: ro
                        ? null
                        : (s) => setState(() => l.accountType = s.first),
                  ),
                  if (l.accountType == kAcctGl) ...[
                    const SizedBox(height: 8),
                    GlAccountDropdown(
                        accounts: widget.accounts,
                        value: l.glAccountId,
                        onChanged: ro
                            ? (_) {}
                            : (v) => setState(() => l.glAccountId = v)),
                  ],
                  const SizedBox(height: 8),
                  // ── ITC (D-46) ──
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('GST is deductible (claim ITC)'),
                    subtitle: Text(l.itcEligible
                        ? 'Tax goes to input tax credit'
                        : 'Non-deductible: tax is added to the item cost'
                            '${widget.businessItcEligible ? '' : ' (ITC is OFF for this business)'}'),
                    value: l.itcEligible,
                    onChanged:
                        ro ? null : (v) => setState(() => l.itcEligible = v),
                  ),
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_outlined),
                      title: const Text('Delivery date for this line'),
                      subtitle: Text(_date(l.deliveryDate)),
                      onTap: ro ? null : _pickDate,
                      trailing: ro || l.deliveryDate == null
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () =>
                                  setState(() => l.deliveryDate = null))),
                  if (l.receivedQty > 0 || l.billedQty > 0)
                    Text(
                        'Received ${_n(l.receivedQty)}  ·  Billed ${_n(l.billedQty)}  ·  '
                        'Open to receive ${_n(l.openToReceive)}',
                        style: const TextStyle(color: Colors.grey)),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(_error!,
                            style: const TextStyle(color: Colors.red))),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(ro ? 'Close' : 'Cancel')),
                    if (!ro) ...[
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: kPoButtonStyle,
                          onPressed: _done, child: const Text('Done')),
                    ],
                  ]),
                ]))));
  }
}

// ─────────────────────────────────────────────────────────────────────────
// PO COST (freight, packing …)
// ─────────────────────────────────────────────────────────────────────────
Future<PoCost?> showPoCostSheet(
  BuildContext context, {
  required PoCost cost,
  required List<GlAccount> accounts,
  required bool readOnly,
  List<TaxCode> taxCodes = const [],
}) =>
    showModalBottomSheet<PoCost>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _PoCostSheet(
            cost: cost.copy(),
            accounts: accounts,
            readOnly: readOnly,
            taxCodes: taxCodes));

class _PoCostSheet extends StatefulWidget {
  final PoCost cost;
  final List<GlAccount> accounts;
  final bool readOnly;
  final List<TaxCode> taxCodes;
  const _PoCostSheet(
      {required this.cost,
      required this.accounts,
      required this.readOnly,
      this.taxCodes = const []});
  @override
  State<_PoCostSheet> createState() => _PoCostSheetState();
}

class _PoCostSheetState extends State<_PoCostSheet> {
  late final PoCost c = widget.cost;
  late final _name = TextEditingController(text: c.name);
  late final _amount = TextEditingController(text: _p(c.amount));
  late final _tax = TextEditingController(text: _n(c.taxRate));
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _tax.dispose();
    super.dispose();
  }

  void _done() {
    c.name = _name.text.trim().isEmpty
        ? (kCostTypes[c.costType] ?? 'Charge')
        : _name.text.trim();
    c.amount = _paise(_amount.text);
    c.taxRate = _d(_tax.text);
    String? problem;
    if (c.amount <= 0) {
      problem = 'Enter the amount.';
    } else if (!c.allocateToItems && c.glAccountId == null) {
      problem = 'Pick a GL account, or spread the cost over the items.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) {
    final ro = widget.readOnly;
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
                  Text(ro ? 'Cost (locked)' : 'Cost / charge',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: c.costType,
                    decoration:
                        const InputDecoration(labelText: 'Type', isDense: true),
                    items: [
                      for (final e in kCostTypes.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: ro
                        ? null
                        : (v) => setState(() {
                              final oldLabel = kCostTypes[c.costType];
                              c.costType = v ?? 'other';
                              // keep a typed name, replace the default one
                              if (_name.text.trim().isEmpty ||
                                  _name.text.trim() == oldLabel) {
                                _name.text = kCostTypes[c.costType] ?? '';
                              }
                            }),
                  ),
                  TextField(
                      controller: _name,
                      readOnly: ro,
                      decoration: const InputDecoration(
                          labelText: 'Name on the PO', isDense: true)),
                  // ↓↓ [kept from before] fixed row, replaced by ResponsiveFields
                  // Row(children: [
                  //   Expanded(flex: 2, child: TextField(controller: _amount, …'Amount (excl. tax) *')),
                  //   const SizedBox(width: 8),
                  //   Expanded(child: TextField(controller: _tax, …'GST %')),
                  // ]),
                  // ↑↑ [kept from before] end
                  ResponsiveFields(children: [
                    FullWidthField(
                        child: TextField(
                            controller: _amount,
                            readOnly: ro,
                            keyboardType: kb,
                            decoration: const InputDecoration(
                                labelText: 'Amount (excl. tax) *',
                                isDense: true))),
                    TaxCodeDropdown(
                        codes: widget.taxCodes,
                        value: c.taxCodeId,
                        onChanged: ro
                            ? null
                            : (t) => setState(() {
                                  c.taxCodeId = t?.id;
                                  if (t != null) _tax.text = _n(t.rate);
                                })),
                    TextField(
                        controller: _tax,
                        readOnly: ro || c.taxCodeId != null,
                        keyboardType: kb,
                        decoration: InputDecoration(
                            labelText: 'GST %',
                            helperText:
                                c.taxCodeId != null ? 'From the tax code' : null,
                            isDense: true)),
                  ]),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    // [kept from before] title: const Text('Spread over the items (landed cost)'),
                    title: const Text('Add to the cost of the items (landed cost)'),
                    // [kept from before] subtitle: const Text('Off = post this cost to a GL account'),
                    subtitle: const Text(
                        'On: shared over the items by value, so their real cost '
                        'includes it.  Off: booked to a GL account as an expense.'),
                    value: c.allocateToItems,
                    onChanged: ro
                        ? null
                        : (v) => setState(() => c.allocateToItems = v),
                  ),
                  if (!c.allocateToItems)
                    GlAccountDropdown(
                        accounts: widget.accounts,
                        value: c.glAccountId,
                        onChanged: ro
                            ? (_) {}
                            : (v) => setState(() => c.glAccountId = v)),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('GST is deductible (claim ITC)'),
                    value: c.itcEligible,
                    onChanged:
                        ro ? null : (v) => setState(() => c.itcEligible = v),
                  ),
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 12),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(ro ? 'Close' : 'Cancel')),
                    if (!ro) ...[
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: kPoButtonStyle,
                          onPressed: _done, child: const Text('Done')),
                    ],
                  ]),
                ]))));
  }
}
