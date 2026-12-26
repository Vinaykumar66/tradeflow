// PURCHASE ORDER screen (SAP ME21N style)
// Tabs: Header · Items · Costs · Summary · History
// Draft  : edit everything → Save / Release & share / Delete
// Open   : Receive goods / Create bill / Share PDF / Back to draft / Close / Cancel
// Route  : AppRoutes.purchaseOrderEdit, extra = PO id (null = new PO)

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/product.dart';
import '../../../shared/models/vendor.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../../../shared/utils/helper.dart';
import '../../admin/application/permission_providers.dart';
import '../../business/application/business_providers.dart';
import '../../invoices/presentation/widgets/product_picker_sheet.dart';
import '../../master_codes/presentation/master_code_field.dart';
import '../../purchases/presentation/purchase_bill_detail_screen.dart';
import '../../vendors/application/vendor_providers.dart';
import '../application/purchase_order_providers.dart';
import '../data/po_pdf.dart';
import '../data/purchase_order_repository.dart';
import '../domain/purchase_order_models.dart';
import 'flip_to_bill_screen.dart';
import 'goods_receipt_sheet.dart';
import 'po_line_sheets.dart';
import 'po_pdf_preview_screen.dart';
import 'so_lines_picker.dart';
import '../../admin/application/tax_code_providers.dart';
import '../../../shared/models/tax_code.dart';
import '../../../shared/widgets/responsive_fields.dart';
import 'purchase_orders_screen.dart' show PoStatusChip, poStatusColor;
import '../../catalog/data/bundle_repository.dart'; // D-62: bundles on POs
import '../../../core/constants/indian_states.dart'; // state from GSTIN

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
String _d(DateTime? d) => d == null ? 'Not set' : '${d.day}/${d.month}/${d.year}';

class PurchaseOrderScreen extends ConsumerStatefulWidget {
  final String? poId; // null = new PO
  // Phase B: new PO opened from a sales order → its lines are offered at once
  final String? fromSalesOrderId;
  const PurchaseOrderScreen({super.key, this.poId, this.fromSalesOrderId});
  @override
  ConsumerState<PurchaseOrderScreen> createState() =>
      _PurchaseOrderScreenState();
}

class _PurchaseOrderScreenState extends ConsumerState<PurchaseOrderScreen> {
  final _repo = PurchaseOrderRepository();
  PurchaseOrder? _po;
  bool _loading = true;
  bool _busy = false;
  bool _dirty = false; // unsaved changes on a draft

  // History tab
  List<GoodsReceipt> _receipts = [];
  List<PoBillRef> _bills = [];
  Set<String> _billedCostIds = {};

  // D-62: items inside the bundle lines; switch on the Items tab shows them
  Map<String, List<PoBundleItem>> _bundleItems = {};
  bool _showBundleItems = true;

  Future<void> _loadBundleItems() async {
    final ids = {
      for (final l in _po?.lines ?? const <PoLine>[])
        if (l.productId != null) l.productId!
    }.toList();
    try {
      final m = await _repo.bundleItems(ids);
      if (mounted) setState(() => _bundleItems = m);
    } catch (_) {
      // only a display aid – the PO works without it
    }
  }

  // Header text fields
  final _reference = TextEditingController();
  final _paymentTerms = TextEditingController();
  final _shipTo = TextEditingController();
  final _notes = TextEditingController();
  final _terms = TextEditingController();
  final _headerText = TextEditingController(); // text for the vendor

  @override
  void initState() {
    super.initState();
    // [kept from before] _load(widget.poId);
    _load(widget.poId).then((_) {
      final soId = widget.fromSalesOrderId;
      if (soId != null && mounted && _po != null) _addFromSalesOrder(soId);
    });
  }

  @override
  void dispose() {
    for (final c in [
      _reference,
      _paymentTerms,
      _shipTo,
      _notes,
      _terms,
      _headerText
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ── loading ──────────────────────────────────────────────────────────
  Future<void> _load(String? id) async {
    if (!_loading) setState(() => _loading = true);
    try {
      final biz = await ref.read(activeBusinessProvider.future);
      if (biz == null) throw Exception('No active business.');
      PurchaseOrder po;
      if (id == null) {
        po = PurchaseOrder(businessId: biz.id);
      } else {
        final found = await _repo.fetchFull(id);
        if (found == null) throw Exception('This PO no longer exists.');
        po = found;
        _receipts = await _repo.receipts(id);
        _bills = await _repo.bills(id);
        _billedCostIds =
            await _repo.billedCostIds(id, [for (final c in po.costs) c.id]);
      }
      _reference.text = po.reference ?? '';
      _paymentTerms.text = po.paymentTerms ?? '';
      _shipTo.text = po.shipTo ?? '';
      _notes.text = po.notes ?? '';
      _terms.text = po.terms ?? '';
      _headerText.text = po.headerText ?? '';
      if (!mounted) return;
      setState(() {
        _po = po;
        _loading = false;
        _dirty = false;
      });
      _loadBundleItems(); // D-62
    } catch (e) {
      if (!mounted) return;
      _toast('Could not load the PO: $e', error: true);
      context.pop();
    }
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(m), backgroundColor: error ? Colors.red : null));
  }

  // Seller = vendor; buyer = this business (same rule as purchase bills)
  void _recalcAll() {
    final po = _po!;
    final biz = ref.read(activeBusinessProvider).asData?.value;
    final seller = po.vendorState ?? biz?.state;
    for (final l in po.lines) {
      l.recalc(sellerState: seller, buyerState: biz?.state);
    }
    for (final c in po.costs) {
      c.recalc(sellerState: seller, buyerState: biz?.state);
    }
    po.recalcTotals();
  }

  void _changed(VoidCallback f) => setState(() {
        f();
        _recalcAll();
        _dirty = true;
      });

  void _copyHeaderFields() {
    final po = _po!;
    po.reference = _reference.text;
    po.paymentTerms = _paymentTerms.text;
    po.shipTo = _shipTo.text;
    po.notes = _notes.text;
    po.terms = _terms.text;
    po.headerText = _headerText.text;
  }

  // ── actions ──────────────────────────────────────────────────────────
  String? _draftProblem() {
    final po = _po!;
    if (po.vendorId == null) return 'Select the vendor (Header tab).';
    if (po.lines.isEmpty) return 'Add at least one item (Items tab).';
    if (po.lines.any((l) => l.unitPrice <= 0 || l.quantity <= 0)) {
      return 'Every item needs a quantity and a rate.';
    }
    if (po.lines.any((l) => l.accountType == kAcctGl && l.glAccountId == null)) {
      return 'A GL line has no GL account.';
    }
    return null;
  }

  Future<bool> _save({bool quiet = false}) async {
    final p = _draftProblem();
    if (p != null) {
      _toast(p, error: true);
      return false;
    }
    setState(() => _busy = true);
    try {
      _copyHeaderFields();
      _recalcAll();
      final id = await _repo.saveDraft(_po!);
      if (!quiet) _toast('Saved ${_po!.poNumber}');
      await _load(id);
      return true;
    } catch (e) {
      _toast('Could not save: $e', error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _release() async {
    if (!await _save(quiet: true)) return;
    if (!mounted) return;
    final ok = await _confirm('Release ${_po!.poNumber}?',
        'The lines are locked after release. You can receive goods and bill it. '
        'To change lines later, set it back to draft (only before anything is received).');
    if (!ok) return;
    await _run(() => _repo.setStatus(_po!.id, kPoReleased), 'Released');
    if (mounted && _po!.status != kPoDraft) await _sharePdf();
  }

  Future<void> _sharePdf() async {
    final po = _po!;
    if (po.isNew) return;
    setState(() => _busy = true);
    try {
      final biz = ref.read(activeBusinessProvider).asData?.value;
      final bizRow = await _repo.rowMap('businesses', po.businessId);
      final venRow = po.vendorId == null
          ? null
          : await _repo.rowMap('vendors', po.vendorId!);
      final bytes = await PoPdf.build(
          po: po,
          business: bizRow,
          vendor: venRow,
          lakh: biz?.useLakhFormat ?? true,
          // D-62: bundle items printed when "Show bundle items" is on
          bundleItems: _bundleItems,
          showBundleItems: _showBundleItems);
      // ↓↓ [kept from before] shared straight away (on web: a download)
      // await PoPdf.share(bytes, po.poNumber);
      // ↑↑ [kept from before] end
      // Preview first; Print and Share buttons are on the preview screen
      if (mounted) await PoPdfPreviewScreen.open(context, bytes, po.poNumber);
    } catch (e) {
      _toast('Could not make the PDF: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _receive() async {
    if (await showGoodsReceiptSheet(context, _po!)) {
      _toast('Goods received – stock updated');
      await _load(_po!.id);
    }
  }

  Future<void> _bill() async {
    final id = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                FlipToBillScreen(po: _po!, billedCostIds: _billedCostIds)));
    if (id != null) {
      _toast('Purchase bill created – vendor balance updated');
      await _load(_po!.id);
    }
  }

  Future<void> _reverseReceipt(GoodsReceipt g) async {
    // a received quantity that is already billed cannot be taken back
    for (final gl in g.lines) {
      final line = _po!.lines.where((l) => l.id == gl.poItemId).firstOrNull;
      if (line != null && line.billedQty > line.receivedQty - gl.quantity) {
        _toast(
            '${line.name} from this receipt is already billed. Delete the bill first.',
            error: true);
        return;
      }
    }
    final ok = await _confirm('Reverse ${g.grnNumber}?',
        'The stock this receipt added is taken out again. This cannot be undone.');
    if (!ok) return;
    await _run(() => _repo.reverseReceipt(g.id), 'Receipt reversed');
  }

  Future<void> _delete() async {
    // D-60: a draft is removed for good; a released / cancelled PO only
    // moves to Deleted (refused when goods were received or billed)
    final isDraft = _po!.status == kPoDraft;
    // [kept from before] 'The purchase order is removed. This cannot be undone.'
    // [kept from before] final ok = await _confirm('Delete ${_po!.poNumber}?',
    // [kept from before]     'The purchase order moves to the Deleted section of the list. '
    // [kept from before]     'You can restore it from there.');
    final ok = await _confirm(
        isDraft ? 'Delete draft ${_po!.poNumber}?' : 'Delete ${_po!.poNumber}?',
        isDraft
            ? 'The draft purchase order is removed for good. This cannot be undone.'
            : 'The purchase order moves to the Deleted section of the list. '
                'You can restore it from there.');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      // [kept from before] await _repo.delete(_po!.id);
      if (isDraft) {
        await _repo.deleteDraft(_po!.id);
      } else {
        await _repo.delete(_po!.id);
      }
      if (mounted) context.pop();
    } catch (e) {
      _toast('Could not delete: $e', error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() =>
      _run(() => _repo.restore(_po!.id), 'PO restored');

  /// Run a database action, then reload the PO
  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      _toast(done);
      await _load(_po!.id);
    } catch (e) {
      _toast('$e'.replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body) async {
    final r = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(title),
                content: Text(body),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  ElevatedButton(
                        style: kPoButtonStyle,
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Yes')),
                ]));
    return r == true;
  }

  // ── vendor / product / line editing ─────────────────────────────────
  void _pickVendor(List<Vendor> vendors) {
    String query = '';
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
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
                        Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: TextField(
                                decoration: const InputDecoration(
                                    hintText: 'Search code, name or phone...',
                                    prefixIcon: Icon(Icons.search)),
                                onChanged: (v) => setSheet(() => query = v))),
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
                              subtitle: Text(v.state ?? ''),
                              onTap: () {
                                _changed(() {
                                  _po!.vendorId = v.id;
                                  _po!.vendorName = v.name;
                                  // [kept from before] _po!.vendorState = v.state;
                                  // no state saved → read it from the GSTIN
                                  _po!.vendorState = (v.state ?? '').trim().isNotEmpty
                                      ? v.state
                                      : stateFromGstin(v.gstin);
                                });
                                Navigator.pop(ctx);
                              }),
                        if (vendors.isEmpty)
                          const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                  'No vendors yet. Add one from the Vendors screen first.',
                                  style: TextStyle(color: Colors.grey))),
                      ])));
            }));
  }

  // Tax codes of the business (change 1)
  List<TaxCode> get _taxCodes =>
      ref.read(taxCodeListProvider).asData?.value ?? const <TaxCode>[];

  // Phase B: "Add from sales order" (soId null = choose the SO first)
  Future<void> _addFromSalesOrder(String? soId) async {
    final po = _po!;
    final biz = ref.read(activeBusinessProvider).asData?.value;
    // quantities already on this (unsaved) PO per SO line
    final inDraft = <String, double>{};
    for (final l in po.lines) {
      if (l.soItemId != null) {
        inDraft[l.soItemId!] = (inDraft[l.soItemId!] ?? 0) + l.quantity;
      }
    }
    try {
      final pick = await pickFromSalesOrder(context,
          businessId: po.businessId,
          soId: soId,
          taxCodes: _taxCodes,
          itcEligible: biz?.itcEligible ?? true,
          alreadyInDraft: inDraft);
      if (pick == null || pick.lines.isEmpty) return;
      _changed(() {
        po.soId ??= pick.soId;
        po.lines.addAll(pick.lines);
        if ((po.reference ?? '').isEmpty) {
          po.reference = 'Against ${pick.soNumber}';
          _reference.text = po.reference!;
        }
      });
      _toast('Added ${pick.lines.length} line(s) from ${pick.soNumber}. '
          'Check the vendor rates.');
    } catch (e) {
      _toast('Could not load the sales order: $e', error: true);
    }
  }

  // D-62: a bundle is ordered as ONE line: price = the bundle's cost price
  // (sum of its items' costs, no discount – the discount is for customers),
  // GST rate + HSN from the bundle's GST method (D-41). On receipt the stock
  // goes to its items (database, 20261224_bundle_receipts.sql).
  Future<void> _addBundle(Product p) async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    try {
      final comps = await BundleRepository().getComponents(p.id);
      if (comps.isEmpty) {
        _toast('"${p.name}" has no items yet. Catalog → ${p.name} → Bundle items.',
            error: true);
        return;
      }
      final tax = (await BundleRepository().getSettings(p.id)).resolve(p, comps);
      if (!mounted) return;
      _changed(() => _po!.lines.add(PoLine(
            productId: p.id,
            name: p.name,
            hsnSacCode: tax.hsn,
            unit: p.unit ?? 'pcs',
            quantity: 1,
            unitPrice: p.costPrice, // bundle cost (items' costs, no discount)
            taxRate: tax.rate,
            taxCodeId: taxCodeIdForRate(_taxCodes, tax.rate),
            accountType: kAcctStock,
            itcEligible: biz?.itcEligible ?? true,
          )));
      setState(() => _bundleItems = {
            ..._bundleItems,
            p.id: [
              for (final c in comps)
                PoBundleItem(c.product.name, c.qty, c.product.unit ?? 'pcs',
                    c.isFree)
            ],
          });
    } catch (e) {
      _toast('Could not add the bundle: $e', error: true);
    }
  }

  void _addProduct(Product p) {
    if (p.isBundle) {
      _addBundle(p); // D-62
      return;
    }
    final biz = ref.read(activeBusinessProvider).asData?.value;
    _changed(() => _po!.lines.add(PoLine(
          productId: p.id,
          name: p.name,
          hsnSacCode: p.hsnSacCode,
          unit: p.unit ?? 'pcs',
          quantity: 1,
          unitPrice: p.costPrice, // last cost; type the vendor's rate
          taxRate: p.taxRate,
          // change 1: pre-select the tax code with the product's rate
          taxCodeId: taxCodeIdForRate(_taxCodes, p.taxRate),
          accountType: kAcctStock,
          itcEligible: biz?.itcEligible ?? true,
        )));
  }

  Future<void> _addGlLine(List<GlAccount> accounts) async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    final line = await showPoLineSheet(context,
        line: PoLine(
            name: '',
            accountType: kAcctGl,
            itcEligible: biz?.itcEligible ?? true),
        accounts: accounts,
        readOnly: false,
        businessItcEligible: biz?.itcEligible ?? true,
        taxCodes: _taxCodes);
    if (line != null) _changed(() => _po!.lines.add(line));
  }

  Future<void> _editLine(int i, List<GlAccount> accounts, bool readOnly) async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    final line = await showPoLineSheet(context,
        line: _po!.lines[i],
        accounts: accounts,
        readOnly: readOnly,
        businessItcEligible: biz?.itcEligible ?? true,
        taxCodes: _taxCodes);
    if (line != null && !readOnly) _changed(() => _po!.lines[i] = line);
  }

  Future<void> _editCost(int? i, List<GlAccount> accounts, bool readOnly) async {
    final cost = await showPoCostSheet(context,
        cost: i == null ? PoCost(name: 'Freight') : _po!.costs[i],
        accounts: accounts,
        readOnly: readOnly,
        taxCodes: _taxCodes);
    if (cost == null || readOnly) return;
    _changed(() {
      if (i == null) {
        _po!.costs.add(cost);
      } else {
        _po!.costs[i] = cost;
      }
    });
  }

  Future<void> _pickDate(DateTime? current, ValueChanged<DateTime> set,
      {bool future = true}) async {
    final d = await showDatePicker(
        context: context,
        initialDate: current ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime.now().add(Duration(days: future ? 730 : 1)));
    if (d != null) _changed(() => set(d));
  }

  // ── build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_loading || _po == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final po = _po!;
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final accounts = ref.watch(glAccountsProvider).asData?.value ?? const [];
    // keep the tax code list loaded for the line / charge sheets (change 1)
    ref.watch(taxCodeListProvider);
    final canCreate = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchaseOrders, PermissionAction.create));
    final canEdit = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchaseOrders, PermissionAction.edit));
    final canDelete = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchaseOrders, PermissionAction.delete));
    // a new PO needs Create; an existing draft needs Edit
    final editable = po.isDraft && (po.isNew ? canCreate : canEdit);
    String money(int p) => CurrencyFormatter.format(p,
            sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true)
        .trim();

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: CustomAppBar(
          title: po.isNew ? 'New Purchase Order' : po.poNumber,
          actions: [
            // Preview / share PDF (moved here from the bottom bar)
            if (!po.isNew)
              IconButton(
                  tooltip: po.isDraft
                      ? 'Preview / share draft PDF'
                      : 'Preview / share PDF',
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  onPressed: _busy ? null : _sharePdf),
            // Delete (moved here from the bottom menu)
            // [kept from before] … && (po.status == kPoDraft || po.status == kPoCancelled))
            // D-60: any PO; the database refuses one with receipts or bills
            if (!po.isNew && canDelete && !po.isDeleted)
              IconButton(
                  // [kept from before] tooltip: 'Delete PO (moves to Deleted)',
                  tooltip: po.status == kPoDraft
                      ? 'Delete draft PO'
                      : 'Delete PO (moves to Deleted)',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : _delete),
            // request 3: bring a deleted PO back
            if (po.isDeleted && canDelete)
              TextButton.icon(
                  icon: const Icon(Icons.restore_from_trash_outlined),
                  label: const Text('Restore'),
                  onPressed: _busy ? null : _restore),
            if (editable)
              TextButton(
                  onPressed: _busy ? null : _save,
                  child: const Text('SAVE',
                      style: TextStyle(fontWeight: FontWeight.bold))),
          ],
          onBackPressed: () async {
            if (_dirty && editable) {
              final leave = await onWillPop(context, 'Discard changes?',
                  'Your changes to this PO are not saved.');
              if (leave != true) return;
            }
            if (mounted) context.pop();
          },
        ),
        body: Column(children: [
          // ── status strip ──
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (po.isDeleted)
                      const PoStatusChip('Deleted', Colors.red),
                    PoStatusChip(
                        poStatusLabel(po.status), poStatusColor(po.status)),
                    if (!po.isDraft)
                      PoStatusChip(billStatusLabel(po.billingStatus),
                          Colors.purple),
                    Text(po.vendorName ?? 'No vendor yet',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('Total ${money(po.total)}'),
                  ])),
          const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Header'),
            Tab(text: 'Items'),
            Tab(text: 'Costs'),
            Tab(text: 'Summary'),
            Tab(text: 'History'),
          ]),
          Expanded(
              child: TabBarView(children: [
            _headerTab(po, editable),
            _itemsTab(po, editable, accounts, money),
            _costsTab(po, editable, accounts, money),
            _summaryTab(po, accounts, money),
            _historyTab(po, canEdit, money),
          ])),
          _actionBar(po, editable, canEdit, canDelete),
        ]),
      ),
    );
  }

  // ── HEADER ──
  Widget _headerTab(PurchaseOrder po, bool editable) {
    final vendors = ref.watch(vendorListProvider).asData?.value ?? [];
    Widget text(TextEditingController c, String label, {int lines = 1}) =>
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
                controller: c,
                readOnly: !editable,
                maxLines: lines,
                decoration: InputDecoration(labelText: label, isDense: true),
                onChanged: (_) => _dirty = true));
    return ListView(padding: const EdgeInsets.all(16), children: [
      InkWell(
          onTap: editable && !po.hasMovement ? () => _pickVendor(vendors) : null,
          child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Vendor *'),
              child: Row(children: [
                Expanded(
                    child: Text(po.vendorName ?? 'Select vendor',
                        style: TextStyle(
                            color: po.vendorId == null
                                ? Colors.grey
                                : Colors.black87))),
                if (editable) const Icon(Icons.chevron_right),
              ]))),
      if ((po.vendorState ?? '').isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Vendor state: ${po.vendorState}',
                style: const TextStyle(fontSize: 12, color: Colors.grey))),
      // vendor without state or GSTIN: GST is worked out as same-state
      if (po.vendorId != null && (po.vendorState ?? '').isEmpty)
        const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
                'Vendor state unknown – GST is charged as CGST + SGST (same '
                'state). If the vendor is in another state, add their State '
                'or GSTIN in Vendors and pick the vendor again (IGST).',
                style: TextStyle(fontSize: 12, color: Colors.orange))),
      const SizedBox(height: 8),
      Wrap(spacing: 16, children: [
        _dateTile('PO date', po.poDate,
            editable ? () => _pickDate(po.poDate, (d) => po.poDate = d, future: false) : null),
        _dateTile('Delivery date', po.deliveryDate,
            editable ? () => _pickDate(po.deliveryDate, (d) => po.deliveryDate = d) : null),
      ]),
      // [kept from before] text(_reference, …); text(_paymentTerms, …) one under the other
      // Wide screen: side by side; phone: one per row
      ResponsiveFields(children: [
        text(_reference, 'Reference (vendor quotation no.)'),
        text(_paymentTerms, 'Payment terms (e.g. 30 days)'),
      ]),
      text(_shipTo, 'Ship to (blank = your business address)', lines: 2),
      // Header text for the vendor + switch to print it on the PO
      text(_headerText, 'Header text (for the vendor)', lines: 4),
      SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Print header text on the PO'),
          value: po.printHeaderText,
          onChanged: editable
              ? (v) => setState(() {
                    po.printHeaderText = v;
                    _dirty = true;
                  })
              : null),
      // [kept from before] text(_terms, 'Terms and conditions', lines: 3),
      text(_terms, 'Terms and conditions (always printed)', lines: 3),
      // [kept from before] text(_notes, 'Notes', lines: 2),
      text(_notes, 'Internal notes (not printed)', lines: 2),
      if (po.releasedAt != null)
        Text('Released on ${_d(po.releasedAt!.toLocal())}',
            style: const TextStyle(color: Colors.grey)),
    ]);
  }

  Widget _dateTile(String label, DateTime? d, VoidCallback? onTap) => SizedBox(
      width: 200,
      child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text(label),
          subtitle: Text(_d(d)),
          onTap: onTap));

  // ── ITEMS ──
  Widget _itemsTab(PurchaseOrder po, bool editable, List<GlAccount> accounts,
      String Function(int) money) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    String glName(String? id) =>
        accounts.where((a) => a.id == id).firstOrNull?.label ?? 'GL account?';
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (editable)
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add product'),
              onPressed: () => ProductPickerSheet.show(
                  context: context,
                  bizId: biz?.id ?? '',
                  onSelect: _addProduct)),
          OutlinedButton.icon(
              icon: const Icon(Icons.account_balance_outlined),
              label: const Text('Add GL expense line'),
              onPressed: () => _addGlLine(accounts)),
          // Phase B: lines from a customer's sales order (reselling / bundles)
          OutlinedButton.icon(
              icon: const Icon(Icons.shopping_bag_outlined),
              label: const Text('Add from sales order'),
              onPressed: () => _addFromSalesOrder(null)),
        ]),
      // D-62: show / hide the items inside bundle lines
      if (po.lines.any((l) => _bundleItems.containsKey(l.productId)))
        SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Show bundle items'),
            subtitle: const Text(
                'On: each bundle with the items it contains. Off: the bundle line only.'),
            value: _showBundleItems,
            onChanged: (v) => setState(() => _showBundleItems = v)),
      const SizedBox(height: 8),
      if (po.lines.isEmpty)
        const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
                child: Text('No items yet.',
                    style: TextStyle(color: Colors.grey)))),
      for (var i = 0; i < po.lines.length; i++)
        Card(
            child: ListTile(
                onTap: () => _editLine(i, accounts, !editable),
                title: Text('${i + 1}. ${po.lines[i].name}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${_n(po.lines[i].quantity)} ${po.lines[i].unit} × ${money(po.lines[i].unitPrice)}'
                          '${po.lines[i].discountPct > 0 ? ' − ${_n(po.lines[i].discountPct)}%' : ''}'
                          ' · GST ${_n(po.lines[i].taxRate)}%'),
                      // item text (first 2 lines) + printer icon when printed
                      if ((po.lines[i].description ?? '').isNotEmpty)
                        Row(children: [
                          Icon(
                              po.lines[i].printItemText
                                  ? Icons.print_outlined
                                  : Icons.print_disabled_outlined,
                              size: 14,
                              color: Colors.grey),
                          const SizedBox(width: 4),
                          Expanded(
                              child: Text(po.lines[i].description!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic))),
                        ]),
                      // D-62: bundle marker + its items (when switched on)
                      if (_bundleItems[po.lines[i].productId] != null) ...[
                        const Row(children: [
                          Icon(Icons.inventory_2_outlined, size: 14),
                          SizedBox(width: 4),
                          Text('Bundle – stock goes to its items',
                              style: TextStyle(fontSize: 11)),
                        ]),
                        if (_showBundleItems)
                          for (final b in _bundleItems[po.lines[i].productId]!)
                            Padding(
                                padding: const EdgeInsets.only(left: 18),
                                child: Text(
                                    '• ${b.name}  ${_n(b.qty * po.lines[i].quantity)} ${b.unit}'
                                    '${b.isFree ? '  (free)' : ''}',
                                    style: const TextStyle(fontSize: 12))),
                      ],
                      Text(
                          [
                            // [kept from before] gl ? 'GL: …' : 'Stock',
                            po.lines[i].accountType == kAcctGl
                                ? 'GL: ${glName(po.lines[i].glAccountId)}'
                                : accountLabel(po.lines[i].accountType),
                            po.lines[i].itcEligible
                                ? 'ITC'
                                : 'Non-deductible GST',
                            if (!po.isDraft)
                              'Rcvd ${_n(po.lines[i].receivedQty)} · Billed ${_n(po.lines[i].billedQty)}',
                          ].join('  ·  '),
                          style: const TextStyle(fontSize: 11)),
                    ]),
                trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(money(po.lines[i].lineTotal),
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      if (editable)
                        InkWell(
                            onTap: () =>
                                _changed(() => po.lines.removeAt(i)),
                            child: const Icon(Icons.delete_outline, size: 20)),
                    ]))),
    ]);
  }

  // ── COSTS ──
  Widget _costsTab(PurchaseOrder po, bool editable, List<GlAccount> accounts,
      String Function(int) money) {
    String glName(String? id) =>
        accounts.where((a) => a.id == id).firstOrNull?.label ?? 'GL account?';
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Text(
          'Freight, packing, insurance … Each charge goes to a GL account or is spread over the items (landed cost).',
          style: TextStyle(fontSize: 12, color: Colors.grey)),
      const SizedBox(height: 8),
      if (editable)
        Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add charge'),
                onPressed: () => _editCost(null, accounts, false))),
      for (var i = 0; i < po.costs.length; i++)
        Card(
            child: ListTile(
                onTap: () => _editCost(i, accounts, !editable),
                title: Text(po.costs[i].name),
                subtitle: Text([
                  '${money(po.costs[i].amount)} + GST ${_n(po.costs[i].taxRate)}%',
                  po.costs[i].allocateToItems
                      ? 'Spread over items'
                      : 'GL: ${glName(po.costs[i].glAccountId)}',
                  if (!po.costs[i].itcEligible) 'Non-deductible GST',
                  if (_billedCostIds.contains(po.costs[i].id)) 'Billed',
                ].join('  ·  ')),
                trailing: editable
                    ? IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _changed(() => po.costs.removeAt(i)))
                    : Text(money(po.costs[i].lineTotal)))),
      if (po.costs.isEmpty)
        const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
                child: Text('No charges.',
                    style: TextStyle(color: Colors.grey)))),
    ]);
  }

  // ── SUMMARY (tax + costing) ──
  Widget _summaryTab(
      PurchaseOrder po, List<GlAccount> accounts, String Function(int) money) {
    final itc = po.cgstTotal + po.sgstTotal + po.igstTotal + po.ugstTotal -
        po.itcBlockedTax;
    final landed = po.landedCost();
    Widget row(String l, int v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(l,
                  style: TextStyle(
                      fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
          Text(money(v),
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        ]));

    // amount per GL account (lines + costs posted to GL)
    final perGl = <String, int>{};
    for (final l in po.lines.where((l) => l.accountType == kAcctGl)) {
      final k = l.glAccountId ?? '?';
      perGl[k] = (perGl[k] ?? 0) + l.taxable + l.blockedTax;
    }
    for (final c in po.costs.where((c) => !c.allocateToItems)) {
      final k = c.glAccountId ?? '?';
      perGl[k] = (perGl[k] ?? 0) + c.amount + c.blockedTax;
    }
    String glName(String id) =>
        accounts.where((a) => a.id == id).firstOrNull?.label ?? 'GL account?';

    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Tax', style: Theme.of(context).textTheme.titleSmall),
      row('Items (taxable)', po.subtotal),
      row('Charges (taxable)', po.costsTotal),
      if (po.cgstTotal != 0) row('CGST', po.cgstTotal),
      if (po.sgstTotal != 0) row('SGST', po.sgstTotal),
      if (po.ugstTotal != 0) row('UGST', po.ugstTotal),
      if (po.igstTotal != 0) row('IGST', po.igstTotal),
      const Divider(),
      row('PO total', po.total, bold: true),
      const SizedBox(height: 12),
      Text('Input tax credit', style: Theme.of(context).textTheme.titleSmall),
      row('Deductible GST (ITC)', itc),
      row('Non-deductible GST (added to cost)', po.itcBlockedTax),
      const SizedBox(height: 12),
      Text('Landed cost per item',
          style: Theme.of(context).textTheme.titleSmall),
      const Text(
          'Taxable value + non-deductible GST + share of charges marked "spread over items".',
          style: TextStyle(fontSize: 11, color: Colors.grey)),
      for (final l in po.lines)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text(l.name, overflow: TextOverflow.ellipsis)),
              Text(
                  '${money(landed[l] ?? 0)}'
                  '${l.quantity > 0 ? '  (${money(((landed[l] ?? 0) / l.quantity).round())} / ${l.unit})' : ''}'),
            ])),
      if (perGl.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('Posted to GL accounts',
            style: Theme.of(context).textTheme.titleSmall),
        for (final e in perGl.entries) row(glName(e.key), e.value),
      ],
      const SizedBox(height: 12),
      const Text(
          'Note: TradeFlow has no ledger postings yet. These figures show where '
          'the costs belong; the purchase bill carries the GL account per line.',
          style: TextStyle(fontSize: 11, color: Colors.grey)),
    ]);
  }

  // ── HISTORY ──
  Widget _historyTab(
      PurchaseOrder po, bool canEdit, String Function(int) money) {
    if (po.isNew) {
      return const Center(
          child: Text('Save the PO first.', style: TextStyle(color: Colors.grey)));
    }
    final canReverse =
        canEdit && po.status != kPoClosed && po.status != kPoCancelled;
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text('Goods receipts', style: Theme.of(context).textTheme.titleSmall),
      if (_receipts.isEmpty)
        const Padding(
            padding: EdgeInsets.all(8),
            child: Text('None yet.', style: TextStyle(color: Colors.grey))),
      for (final g in _receipts)
        Card(
            child: ListTile(
                title: Text('${g.grnNumber} · ${_d(g.receiptDate)}'),
                subtitle: Text([
                  for (final l in g.lines) '${l.name}: ${_n(l.quantity)}',
                  if ((g.deliveryNote ?? '').isNotEmpty)
                    'Challan ${g.deliveryNote}',
                  if ((g.notes ?? '').isNotEmpty) g.notes!,
                ].join('\n')),
                trailing: canReverse
                    ? IconButton(
                        tooltip: 'Reverse receipt',
                        icon: const Icon(Icons.undo),
                        onPressed: _busy ? null : () => _reverseReceipt(g))
                    : null)),
      const SizedBox(height: 12),
      Text('Purchase bills', style: Theme.of(context).textTheme.titleSmall),
      if (_bills.isEmpty)
        const Padding(
            padding: EdgeInsets.all(8),
            child: Text('None yet.', style: TextStyle(color: Colors.grey))),
      for (final b in _bills)
        Card(
            child: ListTile(
                title: Text('${b.billNumber} · ${_d(b.billDate)}'),
                trailing: Text(money(b.total)),
                onTap: () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              PurchaseBillDetailScreen(billId: b.id)));
                  // the bill may have been edited or deleted
                  await _load(po.id);
                })),
      const SizedBox(height: 12),
      if (po.createdAt != null)
        Text('Created ${_d(po.createdAt!.toLocal())}',
            style: const TextStyle(color: Colors.grey)),
    ]);
  }

  // ── bottom action bar (wraps on narrow screens, R-30) ──
  Widget _actionBar(
      PurchaseOrder po, bool editable, bool canEdit, bool canDelete) {
    final hasOpenCosts =
        po.costs.any((c) => !_billedCostIds.contains(c.id));
    // received or billed (lines or charges) → can no longer go back to draft
    final moved = po.hasMovement || _billedCostIds.isNotEmpty;
    // Receiving and bill posting have their own permissions (request 2, 3):
    //   Goods Receipt → Create  /  Purchases (bills) → Create
    final canReceive = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.goodsReceipts, PermissionAction.create));
    final canPostBill = ref.watch(hasScreenPermissionProvider(
        AppScreenKeys.purchases, PermissionAction.create));
    final buttons = <Widget>[
      if (editable)
        ElevatedButton.icon(
                        style: kPoButtonStyle,
            icon: const Icon(Icons.send_outlined),
            label: const Text('Release & share'),
            onPressed: _busy ? null : _release),
      // [kept from before] if (po.canReceive && canEdit)
      if (po.canReceive && canReceive)
        ElevatedButton.icon(
                        style: kPoButtonStyle,
            icon: const Icon(Icons.move_to_inbox_outlined),
            label: const Text('Receive goods'),
            onPressed: _busy ? null : _receive),
      // a closed PO can still bill what was received
      if ((po.isOpen || po.status == kPoClosed) &&
          // [kept from before] canEdit &&
          canPostBill &&
          (po.canBill || hasOpenCosts))
        ElevatedButton.icon(
                        style: kPoButtonStyle,
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Create bill'),
            onPressed: _busy ? null : _bill),
      // ↓↓ [kept from before] moved to the top bar (PDF icon)
      // if (!po.isNew && !po.isDraft)
      //   OutlinedButton.icon(
      //       icon: const Icon(Icons.share_outlined),
      //       label: const Text('Share PDF'),
      //       onPressed: _busy ? null : _sharePdf),
      // ↑↑ [kept from before] end
    ];
    final menu = <PopupMenuEntry<String>>[
      // [kept from before] moved to the top bar (PDF icon)
      // if (!po.isNew && po.isDraft)
      //   const PopupMenuItem(value: 'pdf', child: Text('Preview / share draft PDF')),
      if (po.isOpen && canEdit && !moved)
        const PopupMenuItem(value: 'draft', child: Text('Back to draft')),
      if (po.isOpen && canEdit)
        const PopupMenuItem(value: 'close', child: Text('Close PO (no more receipts)')),
      if (po.isOpen && canEdit && !moved)
        const PopupMenuItem(value: 'cancel', child: Text('Cancel PO')),
      // ↓↓ [kept from before] moved to the top bar (delete icon)
      // if (!po.isNew &&
      //     canDelete &&
      //     (po.status == kPoDraft || po.status == kPoCancelled))
      //   const PopupMenuItem(value: 'delete', child: Text('Delete PO')),
      // ↑↑ [kept from before] end
    ];
    if (buttons.isEmpty && menu.isEmpty) return const SizedBox.shrink();
    if (po.isDeleted) return const SizedBox.shrink(); // read only

    return SafeArea(
        top: false,
        child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(top: BorderSide(color: Colors.grey.shade300))),
            child: Row(children: [
              Expanded(
                  child: Wrap(spacing: 8, runSpacing: 8, children: buttons)),
              if (menu.isNotEmpty)
                PopupMenuButton<String>(
                    enabled: !_busy,
                    itemBuilder: (_) => menu,
                    onSelected: (v) async {
                      switch (v) {
                        case 'pdf':
                          await _sharePdf();
                        case 'draft':
                          await _run(() => _repo.setStatus(po.id, kPoDraft),
                              'Back to draft – lines can be changed');
                        case 'close':
                          if (await _confirm('Close ${po.poNumber}?',
                              'No more goods can be received on it. Received goods can still be billed.')) {
                            await _run(() => _repo.setStatus(po.id, kPoClosed),
                                'PO closed');
                          }
                        case 'cancel':
                          if (await _confirm('Cancel ${po.poNumber}?',
                              'Tell the vendor the order is cancelled.')) {
                            await _run(
                                () => _repo.setStatus(po.id, kPoCancelled),
                                'PO cancelled');
                          }
                        case 'delete':
                          await _delete();
                      }
                    }),
            ])));
  }
}
