import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/features/purchases/presentation/purchase_bill_guards.dart';
import 'package:tradeflow/shared/utils/helper.dart';
import '../../../core/di/repository_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/models/product.dart';
import '../../../shared/models/purchase_bill.dart';
import '../../../shared/models/vendor.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../invoices/presentation/widgets/product_picker_sheet.dart';
import '../../vendors/application/vendor_providers.dart';
import 'package:tradeflow/features/master_codes/presentation/master_code_field.dart';
import '../data/purchase_bill_repository.dart';

class CreatePurchaseBillScreen extends ConsumerStatefulWidget {
  final String? billId; // null = new bill, set = edit that bill
  const CreatePurchaseBillScreen({super.key, this.billId});
  @override
  ConsumerState<CreatePurchaseBillScreen> createState() =>
      _CreatePurchaseBillScreenState();
}

class _CreatePurchaseBillScreenState
    extends ConsumerState<CreatePurchaseBillScreen> {
  Vendor? _vendor;
  List<PurchaseBillItem> _items = [];
  final _billNumberCtrl = TextEditingController();
  DateTime _billDate = DateTime.now();
  bool _saving = false;
  PurchaseBill? _original;
  bool _loading = false;
  bool get _isEdit => widget.billId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _loadExisting();
  }

  Future<void> _loadExisting() async {
    setState(() => _loading = true);
    try {
      final bill =
          await PurchaseBillRepository().fetchWithItems(widget.billId!);
      if (bill == null) throw Exception('This bill no longer exists.');
      Vendor? vendor;
      if (bill.vendorId != null) {
        vendor = await ref
            .read(vendorRepositoryProvider)
            .getVendor(bill.businessId, bill.vendorId!);
      }
      if (!mounted) return;
      setState(() {
        _original = bill;
        _vendor = vendor;
        _billDate = bill.billDate;
        _billNumberCtrl.text = bill.billNumber;
        _items = [...bill.items];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _toast('Could not load the bill: $e', error: true);
      context.pop();
    }
  }

  @override
  void dispose() {
    _billNumberCtrl.dispose();
    super.dispose();
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(m),
          backgroundColor: error ? Colors.red : null,
          duration: const Duration(seconds: 2)));
  }

  // The vendor is the seller. With no vendor chosen, assume a same-state purchase.
  PurchaseBillItem _recalc(PurchaseBillItem it) {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    return it.recalculate(
        sellerState: _vendor?.state ?? biz?.state, buyerState: biz?.state);
  }

  int get _subtotal =>
      _items.fold(0, (s, i) => s + (i.unitPrice * i.quantity).round());
  int get _cgst => _items.fold(0, (s, i) => s + i.cgstAmount);
  int get _sgst => _items.fold(0, (s, i) => s + i.sgstAmount);
  int get _igst => _items.fold(0, (s, i) => s + i.igstAmount);
  int get _ugst => _items.fold(0, (s, i) => s + i.ugstAmount);
  int get _grand => _items.fold(0, (s, i) => s + i.lineTotal);

  // ── lines ──
  void _addOrIncrement(Product p) {
    final i = _items.indexWhere((x) => x.productId == p.id);
    if (i >= 0) {
      _updateLine(i, qty: _items[i].quantity + 1);
      return;
    }
    final item = _recalc(PurchaseBillItem(
        id: '',
        purchaseBillId: '',
        businessId: p.businessId,
        productId: p.id,
        name: p.name,
        unitPrice:
            p.costPrice, // may be 0: the field below asks for the real price
        taxRate: p.taxRate,
        quantity: 1));
    setState(() => _items = [..._items, item]);
  }

  void _updateLine(int i, {double? qty, int? price, double? tax}) {
    final it = _items[i];
    final upd = _recalc(it.copyWith(
        quantity: qty ?? it.quantity,
        unitPrice: price ?? it.unitPrice,
        taxRate: tax ?? it.taxRate));
    setState(() => _items = [..._items]..[i] = upd);
  }

  void _removeLine(int i) => setState(() => _items = [..._items]..removeAt(i));

  // Choosing the vendor changes the CGST/SGST/IGST split of every line
  void _setVendor(Vendor v) => setState(() {
        _vendor = v;
        _items = [for (final i in _items) _recalc(i)];
      });

  // ── scanning: keeps reopening the scanner until it is closed ──
  Future<void> _scanLoop() async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (biz == null) return;
    while (mounted) {
      final code = await context.push<String?>(AppRoutes.barcodeScanner);
      if (code == null || code.isEmpty || !mounted) break; // user closed it
      final p = await ref
          .read(productRepositoryProvider)
          .getProductByBarcode(biz.id, code); // match your signature
      if (!mounted) return;
      if (p == null) {
        _toast('No product with barcode $code', error: true);
      } else {
        _addOrIncrement(p);
        _toast('Added ${p.name}');
      }
      await Future.delayed(
          const Duration(milliseconds: 300)); // let the camera release
    }
  }

  // ── save ──
  Future<void> _save() async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (biz == null) return;
    String? problem;
    if (_billNumberCtrl.text.trim().isEmpty) {
      problem = "Enter the vendor's bill number.";
    } else if (_items.isEmpty) {
      problem = 'Add at least one product.';
    } else if (_items.any((i) => i.quantity <= 0 || i.unitPrice <= 0)) {
      problem = 'Every line needs a quantity and a price.';
    }
    if (problem != null) {
      _toast(problem, error: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = PurchaseBillRepository();
      final bill = PurchaseBill(
          id: _original?.id ?? '',
          businessId: biz.id,
          vendorId: _vendor?.id,
          billNumber: _billNumberCtrl.text.trim(),
          billDate: _billDate,
          subtotal: _subtotal,
          cgstTotal: _cgst,
          sgstTotal: _sgst,
          igstTotal: _igst,
          ugstTotal: _ugst,
          total: _grand,
          notes: _original?.notes);

      if (_isEdit) {
        final negative = await repo
            .productsGoingNegative(stockDelta(_original!.items, _items));
        if (!mounted) return;
        final earlier = _original!.billDate.isBefore(_billDate)
            ? _original!.billDate
            : _billDate;
        if (!await confirmBillChange(context,
            verb: 'edit', negative: negative, billDate: earlier)) {
          return; // the finally block resets the saving flag
        }
        await repo.update(bill, _items);
      } else {
        await repo.create(bill, _items);
      }
      if (mounted) context.pop();
    } catch (e) {
      _toast('Failed to save: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // void _pickVendor(List<Vendor> vendors) {
  //   showModalBottomSheet(
  //       context: context,
  //       builder: (ctx) => SafeArea(
  //               child: ListView(shrinkWrap: true, children: [
  //             const Padding(
  //                 padding: EdgeInsets.all(16),
  //                 child: Text('Select Vendor',
  //                     style: TextStyle(fontWeight: FontWeight.bold))),
  //             for (final v in vendors)
  //               ListTile(
  //                   title: Text(v.name),
  //                   subtitle: v.phone != null ? Text(v.phone!) : null,
  //                   onTap: () {
  //                     _setVendor(v);
  //                     Navigator.pop(ctx);
  //                   }),
  //             if (vendors.isEmpty)
  //               Padding(
  //                   padding: const EdgeInsets.all(16),
  //                   child: Column(children: [
  //                     const Text(
  //                         'No vendors yet. Add one from the Vendors screen first.',
  //                         style: TextStyle(color: Colors.grey)),
  //                     OutlinedButton(
  //                         onPressed: () => context.push(AppRoutes.vendors),
  //                         child: const Text('Add Vendor')),
  //                   ])),
  //           ])));
  // }

  void _pickVendor(List<Vendor> vendors) {
    String query = ''; // search text inside the sheet

    showModalBottomSheet(
        context: context,
        isScrollControlled: true, // lets the sheet move above the keyboard
        builder: (ctx) => StatefulBuilder(builder: (ctx, setSheetState) {
              final q = query.toLowerCase();
              final shown = q.isEmpty
                  ? vendors
                  : vendors
                      .where((v) =>
                          v.name.toLowerCase().contains(q) ||
                          (v.code?.toLowerCase().contains(q) ?? false) ||
                          (v.phone?.contains(query) ?? false))
                      .toList();

              return SafeArea(
                  child: Padding(
                      padding: EdgeInsets.only(
                          bottom: MediaQuery.of(ctx).viewInsets.bottom),
                      child: ListView(shrinkWrap: true, children: [
                        const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('Select Vendor',
                                style: TextStyle(fontWeight: FontWeight.bold))),
                        if (vendors.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: TextField(
                                  decoration: const InputDecoration(
                                      hintText: 'Search code, name or phone...',
                                      prefixIcon: Icon(Icons.search)),
                                  onChanged: (v) =>
                                      setSheetState(() => query = v))),
                        for (final v in shown)
                          ListTile(
                              title: Row(children: [
                                Flexible(
                                    child: Text(v.name,
                                        overflow: TextOverflow.ellipsis)),
                                if (v.code != null) ...[
                                  const SizedBox(width: 8),
                                  MasterCodeChip(v.code!),
                                ],
                              ]),
                              subtitle: v.phone != null ? Text(v.phone!) : null,
                              onTap: () {
                                _setVendor(v);
                                Navigator.pop(ctx);
                              }),
                        if (vendors.isNotEmpty && shown.isEmpty)
                          Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text('No vendor matches "$query"',
                                  style: const TextStyle(color: Colors.grey))),
                        if (vendors.isEmpty)
                          Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(children: [
                                const Text(
                                    'No vendors yet. Add one from the Vendors screen first.',
                                    style: TextStyle(color: Colors.grey)),
                                OutlinedButton(
                                    onPressed: () =>
                                        context.push(AppRoutes.vendors),
                                    child: const Text('Add Vendor')),
                              ])),
                      ])));
            }));
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
        context: context,
        initialDate: _billDate,
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(const Duration(days: 1)));
    if (d != null) setState(() => _billDate = d);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final vendors = ref.watch(vendorListProvider).asData?.value ?? [];
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();
    Widget row(String l, int v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Text(l,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          const Spacer(),
          Text(money(v),
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        ]));

    return Scaffold(
      appBar: CustomAppBar(
        title: _isEdit ? 'Edit Purchase Bill' : 'New Purchase Bill',
        actions: [
          TextButton(
              onPressed: _saving ? null : _save,
              child: const Text('SAVE',
                  style: TextStyle(fontWeight: FontWeight.bold))),
        ],
        onBackPressed: () async {
          final shouldLeave = await onWillPop(
              context, 'Discard Changes?', 'Are you sure you want to leave?');
          if (shouldLeave) {
            if (mounted) context.pop();
          }
        },
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
            controller: _billNumberCtrl,
            decoration: const InputDecoration(
                labelText: "Vendor's Bill Number *",
                hintText: 'e.g. INV-4521 as printed on their bill')),
        const SizedBox(height: 12),
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Bill date'),
            subtitle:
                Text('${_billDate.day}/${_billDate.month}/${_billDate.year}'),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: _pickDate),
        const SizedBox(height: 8),
        Text('Vendor', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        InkWell(
            onTap: () => _pickVendor(vendors),
            child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(8)),
                child: Row(children: [
                  const Icon(Icons.local_shipping_outlined, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(
                          _vendor?.name ?? 'Select vendor (recommended)',
                          style: TextStyle(
                              color: _vendor == null
                                  ? Colors.grey
                                  : Colors.black87))),
                  const Icon(Icons.chevron_right, color: Colors.grey),
                ]))),
        if (_vendor == null && _items.isNotEmpty)
          const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                  'Select the vendor so GST is split correctly (CGST+SGST or IGST).',
                  style: TextStyle(fontSize: 11, color: Colors.orange))),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
              child: OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add Product'),
                  onPressed: () => ProductPickerSheet.show(
                      context: context,
                      bizId: biz?.id ?? '',
                      onSelect: _addOrIncrement))),
          const SizedBox(width: 12),
          Expanded(
              child: OutlinedButton.icon(
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan'),
                  onPressed: _scanLoop)),
        ]),
        const SizedBox(height: 8),
        for (var i = 0; i < _items.length; i++)
          _PurchaseLineTile(
              key: ValueKey(_items[i].productId ?? _items[i].name),
              item: _items[i],
              money: money,
              onChanged: ({qty, price, tax}) =>
                  _updateLine(i, qty: qty, price: price, tax: tax),
              onDelete: () => _removeLine(i)),
        if (_items.isEmpty)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                  child: Text('No items yet. Add a product or scan a barcode.',
                      style: TextStyle(color: Colors.grey)))),
        const Divider(height: 32),
        row('Subtotal', _subtotal),
        if (_cgst > 0) row('CGST', _cgst),
        if (_sgst > 0) row('SGST', _sgst),
        if (_ugst > 0) row('UGST', _ugst),
        if (_igst > 0) row('IGST', _igst),
        const Divider(),
        row('Total', _grand, bold: true),
        const SizedBox(height: 24),
      ]),
    );
  }
}

// One editable purchase line. Keeps its own controllers so typing is never overwritten.
class _PurchaseLineTile extends StatefulWidget {
  final PurchaseBillItem item;
  final String Function(int) money;
  final void Function({double? qty, int? price, double? tax}) onChanged;
  final VoidCallback onDelete;
  const _PurchaseLineTile(
      {super.key,
      required this.item,
      required this.money,
      required this.onChanged,
      required this.onDelete});
  @override
  State<_PurchaseLineTile> createState() => _PurchaseLineTileState();
}

class _PurchaseLineTileState extends State<_PurchaseLineTile> {
  late final TextEditingController _qty, _price, _tax;

  static String _n(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  static String _p(int paise) =>
      paise == 0 ? '' : (paise / 100).toStringAsFixed(2);
  static int _paise(String t) => ((double.tryParse(t) ?? 0) * 100).round();

  @override
  void initState() {
    super.initState();
    _qty = TextEditingController(text: _n(widget.item.quantity));
    _price = TextEditingController(text: _p(widget.item.unitPrice));
    _tax = TextEditingController(text: _n(widget.item.taxRate));
  }

  @override
  void didUpdateWidget(covariant _PurchaseLineTile old) {
    // e.g. a scan added 1 to the quantity
    super.didUpdateWidget(old);
    if ((double.tryParse(_qty.text) ?? 0) != widget.item.quantity)
      _qty.text = _n(widget.item.quantity);
    if (_paise(_price.text) != widget.item.unitPrice)
      _price.text = _p(widget.item.unitPrice);
    if ((double.tryParse(_tax.text) ?? 0) != widget.item.taxRate)
      _tax.text = _n(widget.item.taxRate);
  }

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _tax.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    const kb = TextInputType.numberWithOptions(decimal: true);
    final split = [
      if (it.cgstAmount > 0) 'CGST ${widget.money(it.cgstAmount)}',
      if (it.sgstAmount > 0) 'SGST ${widget.money(it.sgstAmount)}',
      if (it.ugstAmount > 0) 'UGST ${widget.money(it.ugstAmount)}',
      if (it.igstAmount > 0) 'IGST ${widget.money(it.igstAmount)}',
    ].join('   ');
    return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(it.name,
                        style: const TextStyle(fontWeight: FontWeight.w600))),
                IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: widget.onDelete),
              ]),
              Row(children: [
                Expanded(
                    flex: 2,
                    child: TextField(
                        controller: _qty,
                        keyboardType: kb,
                        decoration: const InputDecoration(
                            labelText: 'Qty', isDense: true),
                        onChanged: (t) =>
                            widget.onChanged(qty: double.tryParse(t) ?? 0))),
                const SizedBox(width: 8),
                Expanded(
                    flex: 3,
                    child: TextField(
                        controller: _price,
                        keyboardType: kb,
                        decoration: InputDecoration(
                            labelText: 'Price (excl. tax)',
                            isDense: true,
                            errorText:
                                it.unitPrice <= 0 ? 'Enter price' : null),
                        onChanged: (t) => widget.onChanged(price: _paise(t)))),
                const SizedBox(width: 8),
                Expanded(
                    flex: 2,
                    child: TextField(
                        controller: _tax,
                        keyboardType: kb,
                        decoration: const InputDecoration(
                            labelText: 'Tax %', isDense: true),
                        onChanged: (t) =>
                            widget.onChanged(tax: double.tryParse(t) ?? 0))),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: Text(split,
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey))),
                Text('Line total  ${widget.money(it.lineTotal)}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
            ])));
  }
}

// import 'package:flutter/material.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:go_router/go_router.dart';
// import '../../../core/router/app_router.dart';
// import '../../../features/business/application/business_providers.dart';
// import '../../../shared/models/product.dart';
// import '../../../shared/models/purchase_bill.dart';
// import '../../../shared/models/vendor.dart';
// import '../../../shared/utils/appbar_helper.dart';
// import '../../invoices/presentation/widgets/product_picker_sheet.dart';
// import '../data/purchase_bill_repository.dart';
// import '../../vendors/application/vendor_providers.dart';

// class CreatePurchaseBillScreen extends ConsumerStatefulWidget {
//   const CreatePurchaseBillScreen({super.key});

//   @override
//   ConsumerState<CreatePurchaseBillScreen> createState() =>
//       _CreatePurchaseBillScreenState();
// }

// class _CreatePurchaseBillScreenState
//     extends ConsumerState<CreatePurchaseBillScreen> {
//   Vendor? _vendor;
//   List<PurchaseBillItem> _items = [];
//   final _billNumberCtrl = TextEditingController();
//   DateTime _billDate = DateTime.now();
//   bool _saving = false;

//   int get _subtotal => _items.fold(
//       0,
//       (s, i) =>
//           s +
//           i.lineTotal -
//           i.cgstAmount -
//           i.sgstAmount -
//           i.igstAmount -
//           i.ugstAmount);

//   int get _cgstTotal => _items.fold(0, (s, i) => s + i.cgstAmount);
//   int get _sgstTotal => _items.fold(0, (s, i) => s + i.sgstAmount);
//   int get _igstTotal => _items.fold(0, (s, i) => s + i.igstAmount);
//   int get _ugstTotal => _items.fold(0, (s, i) => s + i.ugstAmount);
//   int get _grandTotal => _items.fold(0, (s, i) => s + i.lineTotal);

//   void _addProduct(Product p) {
//     final biz = ref.read(activeBusinessProvider).asData?.value;
//     final item = PurchaseBillItem(
//       id: '',
//       purchaseBillId: '',
//       businessId: p.businessId,
//       productId: p.id,
//       name: p.name,
//       unitPrice: p.costPrice,
//       taxRate: p.taxRate,
//       quantity: 1,
//     ).recalculate(sellerState: _vendor?.state, buyerState: biz?.state);
//     setState(() {
//       _items = [..._items, item];
//     });
//   }

//   Future<void> _save() async {
//     if (_items.isEmpty || _billNumberCtrl.text.trim().isEmpty) return;
//     final biz = ref.read(activeBusinessProvider).asData?.value;
//     if (biz == null) return;

//     setState(() {
//       _saving = true;
//     });
//     try {
//       final bill = PurchaseBill(
//           id: '',
//           businessId: biz.id,
//           vendorId: _vendor?.id,
//           billNumber: _billNumberCtrl.text.trim(),
//           billDate: _billDate,
//           subtotal: _subtotal,
//           cgstTotal: _cgstTotal,
//           sgstTotal: _sgstTotal,
//           igstTotal: _igstTotal,
//           ugstTotal: _ugstTotal,
//           total: _grandTotal);
//       await PurchaseBillRepository().create(bill, _items);
//       if (mounted) Navigator.pop(context);
//     } catch (e) {
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(SnackBar(
//             content: Text('Failed to save: $e'), backgroundColor: Colors.red));
//       }
//     } finally {
//       if (mounted)
//         setState(() {
//           _saving = false;
//         });
//     }
//   }

//   void _pickVendor(BuildContext context, List<Vendor> vendors) {
//     showModalBottomSheet(
//         context: context,
//         builder: (ctx) => SafeArea(
//                 child: ListView(shrinkWrap: true, children: [
//               const Padding(
//                   padding: EdgeInsets.all(16),
//                   child: Text('Select Vendor',
//                       style: TextStyle(fontWeight: FontWeight.bold))),
//               ...vendors.map((v) => ListTile(
//                   title: Text(v.name),
//                   subtitle: v.phone != null ? Text(v.phone!) : null,
//                   onTap: () {
//                     setState(() {
//                       _vendor = v;
//                     });
//                     Navigator.pop(ctx);
//                   })),
//               if (vendors.isEmpty)
//                 Padding(
//                     padding: const EdgeInsets.all(16),
//                     child: Column(
//                       children: [
//                         const Text(
//                             'No Vendors yet. Add one from the Vendors screen first.',
//                             style: TextStyle(color: Colors.grey)),
//                         OutlinedButton(
//                             onPressed: () => context.push(AppRoutes.vendors),
//                             child: const Text('Add Vendor',
//                                 style: TextStyle(color: Colors.grey))),
//                       ],
//                     )),
//             ])));
//   }

//   @override
//   Widget build(BuildContext context) {
//     final biz = ref.watch(activeBusinessProvider).asData?.value;

//     return Scaffold(
//       appBar: CustomAppBar(title: 'New Purchase Bill', actions: [
//         TextButton(
//             onPressed: _saving ? null : _save,
//             child: const Text('SAVE',
//                 style: TextStyle(fontWeight: FontWeight.bold))),
//       ]),

//       // AppBar(title: const Text('New Purchase Bill'), actions: [
//       //   TextButton(
//       //       onPressed: _saving ? null : _save,
//       //       child: const Text('SAVE',
//       //           style: TextStyle(
//       //               color: Colors.white, fontWeight: FontWeight.bold))),
//       // ]),
//       body: ListView(padding: const EdgeInsets.all(16), children: [
//         TextField(
//             controller: _billNumberCtrl,
//             decoration: const InputDecoration(
//                 labelText: "Vendor's Bill Number *",
//                 hintText: 'e.g. INV-4521 as printed on their bill')),
//         const SizedBox(height: 20),
//         Text('Vendor', style: Theme.of(context).textTheme.titleMedium),
//         const SizedBox(height: 8),
//         Consumer(
//           builder: ((context, ref, _) {
//             final vendorsAsync = ref.watch(vendorListProvider);
//             final vendors = vendorsAsync.asData?.value ?? [];
//             return InkWell(
//                 onTap: () => _pickVendor(context, vendors),
//                 child: Container(
//                     padding: const EdgeInsets.all(12),
//                     decoration: BoxDecoration(
//                         border: Border.all(color: Colors.grey.shade300),
//                         borderRadius: BorderRadius.circular(8)),
//                     child: Row(children: [
//                       const Icon(Icons.local_shipping_outlined,
//                           color: Colors.grey),
//                       const SizedBox(width: 8),
//                       Expanded(
//                           child: Text(
//                               _vendor?.name ?? 'Select Vendor(optional)',
//                               style: TextStyle(
//                                   color: _vendor == null
//                                       ? Colors.grey
//                                       : Colors.black87))),
//                       const Icon(Icons.chevron_right, color: Colors.grey),
//                     ])));
//           }),
//         ),
//         const SizedBox(height: 20),
//         TextButton.icon(
//             icon: const Icon(Icons.add),
//             label: const Text('Add Product'),
//             onPressed: () => ProductPickerSheet.show(
//                 context: context, bizId: biz?.id ?? '', onSelect: _addProduct)),
//         if (_items.isNotEmpty)
//           ..._items.map((i) => ListTile(
//               title: Text(i.name),
//               subtitle: Text('Qty ${i.quantity.toStringAsFixed(0)} - '
//                   'Rs.${(i.unitPrice / 100).toStringAsFixed(2)} each'),
//               trailing: Text('Rs.${(i.lineTotal / 100).toStringAsFixed(2)}'))),
//         const Divider(),
//         Text('Total: Rs.${(_grandTotal / 100).toStringAsFixed(2)}',
//             style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
//       ]),
//     );
//   }
// }
