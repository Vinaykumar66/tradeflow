// Purchase Orders (Phase A, D-42 … D-48)
// Plain Dart classes (no Freezed / build_runner), like MasterNumberRange.
// All money is integer paise (R-01).

import '../../../shared/models/purchase_bill.dart';

// ── Status values (same text as the database check constraints) ──────────
const kPoDraft = 'draft';
const kPoReleased = 'released';
const kPoPartReceived = 'partially_received';
const kPoReceived = 'received';
const kPoClosed = 'closed';
const kPoCancelled = 'cancelled';

const kBillNone = 'not_billed';
const kBillPart = 'partially_billed';
const kBillFull = 'billed';

// Account assignment of a PO line (D-44)
const kAcctStock = 'stock'; // goes to inventory at goods receipt
const kAcctGl = 'gl'; // expense / asset GL account, no stock
const kAcctSalesOrder = 'sales_order'; // Phase B: bought for a customer order

String accountLabel(String a) => switch (a) {
      kAcctGl => 'GL expense',
      kAcctSalesOrder => 'For sales order',
      _ => 'Stock',
    };

String poStatusLabel(String s) => switch (s) {
      kPoDraft => 'Draft',
      kPoReleased => 'Released',
      kPoPartReceived => 'Part received',
      kPoReceived => 'Received',
      kPoClosed => 'Closed',
      kPoCancelled => 'Cancelled',
      _ => s,
    };

String billStatusLabel(String s) => switch (s) {
      kBillPart => 'Part billed',
      kBillFull => 'Billed',
      _ => 'Not billed',
    };

// Cost types (database check: poc_type_chk)
const kCostTypes = <String, String>{
  'freight': 'Freight',
  'packing': 'Packing',
  'insurance': 'Insurance',
  'loading': 'Loading / unloading',
  'customs': 'Customs duty',
  'other': 'Other',
};

// GL account types (database check: gl_accounts_type_chk)
const kGlTypes = <String, String>{
  'expense': 'Expense',
  'asset': 'Asset',
  'income': 'Income',
  'liability': 'Liability',
  'equity': 'Equity',
};

// Small helpers for reading Supabase rows
int _int(dynamic v) => (v as num?)?.round() ?? 0;
double _dbl(dynamic v) => (v as num?)?.toDouble() ?? 0;
DateTime? _date(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString());
String? _dateOnly(DateTime? d) =>
    d == null ? null : d.toIso8601String().split('T').first;
String? _blankToNull(String? s) =>
    (s == null || s.trim().isEmpty) ? null : s.trim();

/// GST for one amount, using the same calculator as purchase bills
/// (PurchaseBillItem.recalculate), so the split and the odd paisa follow
/// the app's normal rules (§8).
class GstResult {
  final int cgst, sgst, igst, ugst, lineTotal;
  const GstResult(this.cgst, this.sgst, this.igst, this.ugst, this.lineTotal);
}

GstResult gstFor({
  required int unitPrice, // paise, excl. tax, after discount
  required double quantity,
  required double taxRate,
  String? sellerState,
  String? buyerState,
}) {
  final calc = PurchaseBillItem(
          id: '',
          purchaseBillId: '',
          businessId: '',
          productId: null,
          name: '',
          unitPrice: unitPrice,
          taxRate: taxRate,
          quantity: quantity)
      .recalculate(sellerState: sellerState, buyerState: buyerState);
  return GstResult(calc.cgstAmount, calc.sgstAmount, calc.igstAmount,
      calc.ugstAmount, calc.lineTotal);
}

// ── GL account ──────────────────────────────────────────────────────────
class GlAccount {
  final String id;
  final String businessId;
  final String code;
  final String name;
  final String accountType;
  final bool isActive;

  const GlAccount({
    required this.id,
    required this.businessId,
    required this.code,
    required this.name,
    this.accountType = 'expense',
    this.isActive = true,
  });

  String get label => '$code · $name';

  factory GlAccount.fromMap(Map<String, dynamic> r) => GlAccount(
        id: r['id'] as String,
        businessId: r['business_id'] as String,
        code: r['code'] as String? ?? '',
        name: r['name'] as String? ?? '',
        accountType: r['account_type'] as String? ?? 'expense',
        isActive: r['is_active'] as bool? ?? true,
      );

  Map<String, dynamic> toInsertMap() => {
        'business_id': businessId,
        'code': code,
        'name': name,
        'account_type': accountType,
        'is_active': isActive,
      };
}

// ── PO line ─────────────────────────────────────────────────────────────
// Mutable on purpose: the PO screen edits the draft lines in place.
class PoLine {
  String id; // '' until saved
  String? productId;
  String name;
  String? description; // item text (multi-line)
  bool printItemText; // print the item text on the PO PDF
  String? hsnSacCode;
  String unit;
  double quantity;
  int unitPrice; // paise, before discount, excl. tax
  double discountPct;
  double taxRate;
  String? taxCodeId; // tax code picked on the line (rate comes from it)
  String accountType;
  String? glAccountId;
  String? soItemId; // Phase B
  bool itcEligible; // D-46
  DateTime? deliveryDate;

  // worked out by recalc()
  int cgst = 0, sgst = 0, igst = 0, ugst = 0, lineTotal = 0;

  // kept by the database triggers (read only in the app)
  double receivedQty;
  double billedQty;

  PoLine({
    this.id = '',
    this.productId,
    required this.name,
    this.description,
    this.printItemText = true,
    this.hsnSacCode,
    this.unit = 'pcs',
    this.quantity = 1,
    this.unitPrice = 0,
    this.discountPct = 0,
    this.taxRate = 0,
    this.taxCodeId,
    this.accountType = kAcctStock,
    this.glAccountId,
    this.soItemId,
    this.itcEligible = true,
    this.deliveryDate,
    this.receivedQty = 0,
    this.billedQty = 0,
  });

  /// Price after the line discount, still excl. tax
  int get netUnitPrice => (unitPrice * (1 - discountPct / 100)).round();
  int get tax => cgst + sgst + igst + ugst;
  int get taxable => lineTotal - tax;
  int get blockedTax => itcEligible ? 0 : tax; // non-deductible (D-46)

  double get openToReceive =>
      (quantity - receivedQty) < 0 ? 0 : quantity - receivedQty;
  // A line is billed only after it is received (goods receipt first)
  double get openToBill =>
      (receivedQty - billedQty) < 0 ? 0 : receivedQty - billedQty;

  void recalc({String? sellerState, String? buyerState}) {
    final g = gstFor(
        unitPrice: netUnitPrice,
        quantity: quantity,
        taxRate: taxRate,
        sellerState: sellerState,
        buyerState: buyerState);
    cgst = g.cgst;
    sgst = g.sgst;
    igst = g.igst;
    ugst = g.ugst;
    lineTotal = g.lineTotal;
  }

  PoLine copy() => PoLine(
        id: id,
        productId: productId,
        name: name,
        description: description,
        printItemText: printItemText,
        hsnSacCode: hsnSacCode,
        unit: unit,
        quantity: quantity,
        unitPrice: unitPrice,
        discountPct: discountPct,
        taxRate: taxRate,
        taxCodeId: taxCodeId,
        accountType: accountType,
        glAccountId: glAccountId,
        soItemId: soItemId,
        itcEligible: itcEligible,
        deliveryDate: deliveryDate,
        receivedQty: receivedQty,
        billedQty: billedQty,
      )
        ..cgst = cgst
        ..sgst = sgst
        ..igst = igst
        ..ugst = ugst
        ..lineTotal = lineTotal;

  factory PoLine.fromMap(Map<String, dynamic> r) => PoLine(
        id: r['id'] as String,
        productId: r['product_id'] as String?,
        name: r['name'] as String? ?? '',
        description: r['description'] as String?,
        printItemText: r['print_item_text'] as bool? ?? true,
        hsnSacCode: r['hsn_sac_code'] as String?,
        unit: r['unit'] as String? ?? 'pcs',
        quantity: _dbl(r['quantity']),
        unitPrice: _int(r['unit_price']),
        discountPct: _dbl(r['discount_pct']),
        taxRate: _dbl(r['tax_rate']),
        taxCodeId: r['tax_code_id'] as String?,
        accountType: r['account_type'] as String? ?? kAcctStock,
        glAccountId: r['gl_account_id'] as String?,
        soItemId: r['so_item_id'] as String?,
        itcEligible: r['itc_eligible'] as bool? ?? true,
        deliveryDate: _date(r['delivery_date']),
        receivedQty: _dbl(r['received_qty']),
        billedQty: _dbl(r['billed_qty']),
      )
        ..cgst = _int(r['cgst_amount'])
        ..sgst = _int(r['sgst_amount'])
        ..igst = _int(r['igst_amount'])
        ..ugst = _int(r['ugst_amount'])
        ..lineTotal = _int(r['line_total']);

  Map<String, dynamic> toInsertMap(String poId, String businessId, int lineNo) =>
      {
        'po_id': poId,
        'business_id': businessId,
        'line_no': lineNo,
        'product_id': _blankToNull(productId), // R-32
        'name': name,
        'description': _blankToNull(description),
        'print_item_text': printItemText,
        'hsn_sac_code': _blankToNull(hsnSacCode),
        'unit': unit,
        'quantity': quantity,
        'unit_price': unitPrice,
        'discount_pct': discountPct,
        'tax_rate': taxRate,
        'tax_code_id': _blankToNull(taxCodeId),
        'cgst_amount': cgst,
        'sgst_amount': sgst,
        'igst_amount': igst,
        'ugst_amount': ugst,
        'line_total': lineTotal,
        'account_type': accountType,
        'gl_account_id':
            accountType == kAcctGl ? _blankToNull(glAccountId) : null,
        'so_item_id': _blankToNull(soItemId),
        'itc_eligible': itcEligible,
        'delivery_date': _dateOnly(deliveryDate),
      };
}

// ── PO cost (freight, packing …) ────────────────────────────────────────
class PoCost {
  String id;
  String costType;
  String name;
  int amount; // paise, excl. tax
  double taxRate;
  String? taxCodeId;
  String? glAccountId;
  bool allocateToItems; // true = part of the items' landed cost
  bool itcEligible;
  int cgst = 0, sgst = 0, igst = 0, ugst = 0, lineTotal = 0;

  PoCost({
    this.id = '',
    this.costType = 'freight',
    required this.name,
    this.amount = 0,
    this.taxRate = 0,
    this.taxCodeId,
    this.glAccountId,
    this.allocateToItems = false,
    this.itcEligible = true,
  });

  int get tax => cgst + sgst + igst + ugst;
  int get blockedTax => itcEligible ? 0 : tax;

  void recalc({String? sellerState, String? buyerState}) {
    final g = gstFor(
        unitPrice: amount,
        quantity: 1,
        taxRate: taxRate,
        sellerState: sellerState,
        buyerState: buyerState);
    cgst = g.cgst;
    sgst = g.sgst;
    igst = g.igst;
    ugst = g.ugst;
    lineTotal = g.lineTotal;
  }

  PoCost copy() => PoCost(
        id: id,
        costType: costType,
        name: name,
        amount: amount,
        taxRate: taxRate,
        taxCodeId: taxCodeId,
        glAccountId: glAccountId,
        allocateToItems: allocateToItems,
        itcEligible: itcEligible,
      )
        ..cgst = cgst
        ..sgst = sgst
        ..igst = igst
        ..ugst = ugst
        ..lineTotal = lineTotal;

  factory PoCost.fromMap(Map<String, dynamic> r) => PoCost(
        id: r['id'] as String,
        costType: r['cost_type'] as String? ?? 'other',
        name: r['name'] as String? ?? '',
        amount: _int(r['amount']),
        taxRate: _dbl(r['tax_rate']),
        taxCodeId: r['tax_code_id'] as String?,
        glAccountId: r['gl_account_id'] as String?,
        allocateToItems: r['allocate_to_items'] as bool? ?? false,
        itcEligible: r['itc_eligible'] as bool? ?? true,
      )
        ..cgst = _int(r['cgst_amount'])
        ..sgst = _int(r['sgst_amount'])
        ..igst = _int(r['igst_amount'])
        ..ugst = _int(r['ugst_amount'])
        ..lineTotal = _int(r['line_total']);

  Map<String, dynamic> toInsertMap(String poId, String businessId) => {
        'po_id': poId,
        'business_id': businessId,
        'cost_type': costType,
        'name': name,
        'amount': amount,
        'tax_rate': taxRate,
        'tax_code_id': _blankToNull(taxCodeId),
        'cgst_amount': cgst,
        'sgst_amount': sgst,
        'igst_amount': igst,
        'ugst_amount': ugst,
        'line_total': lineTotal,
        // a cost spread over the items needs no GL account
        'gl_account_id': allocateToItems ? null : _blankToNull(glAccountId),
        'allocate_to_items': allocateToItems,
        'itc_eligible': itcEligible,
      };
}

// ── PO header ───────────────────────────────────────────────────────────
class PurchaseOrder {
  String id; // '' until first save
  String businessId;
  String poNumber; // '' until first save
  String? periodKey;
  String? vendorId;
  String? vendorName;
  String? vendorState;
  String? soId; // Phase B
  String status;
  String billingStatus;
  DateTime poDate;
  DateTime? deliveryDate;
  String? shipTo;
  String? paymentTerms;
  String? reference;
  String? notes; // internal notes – never printed
  String? terms;
  String? headerText; // text for the vendor
  bool printHeaderText; // print the header text on the PO PDF
  DateTime? releasedAt;
  DateTime? deletedAt; // request 3: marked deleted, never removed
  DateTime? createdAt;

  // totals as saved (the screen works them out from the lines)
  int subtotal, costsTotal, cgstTotal, sgstTotal, igstTotal, ugstTotal;
  int itcBlockedTax, total;

  List<PoLine> lines;
  List<PoCost> costs;

  PurchaseOrder({
    this.id = '',
    required this.businessId,
    this.poNumber = '',
    this.periodKey,
    this.vendorId,
    this.vendorName,
    this.vendorState,
    this.soId,
    this.status = kPoDraft,
    this.billingStatus = kBillNone,
    DateTime? poDate,
    this.deliveryDate,
    this.shipTo,
    this.paymentTerms,
    this.reference,
    this.notes,
    this.terms,
    this.headerText,
    this.printHeaderText = true,
    this.releasedAt,
    this.deletedAt,
    this.createdAt,
    this.subtotal = 0,
    this.costsTotal = 0,
    this.cgstTotal = 0,
    this.sgstTotal = 0,
    this.igstTotal = 0,
    this.ugstTotal = 0,
    this.itcBlockedTax = 0,
    this.total = 0,
    List<PoLine>? lines,
    List<PoCost>? costs,
  })  : poDate = poDate ?? DateTime.now(),
        lines = lines ?? [],
        costs = costs ?? [];

  bool get isNew => id.isEmpty;
  bool get isDeleted => deletedAt != null;
  // [kept from before] bool get isDraft => status == kPoDraft;
  bool get isDraft => status == kPoDraft && deletedAt == null;
  bool get isOpen =>
      status == kPoReleased ||
      status == kPoPartReceived ||
      status == kPoReceived;
  bool get canReceive => (status == kPoReleased || status == kPoPartReceived) &&
      lines.any((l) => l.openToReceive > 0);
  // a closed PO can still bill what was received
  bool get canBill =>
      (isOpen || status == kPoClosed) && lines.any((l) => l.openToBill > 0);
  bool get hasMovement =>
      lines.any((l) => l.receivedQty > 0 || l.billedQty > 0);

  /// Work out the header totals from the lines and costs
  void recalcTotals() {
    subtotal = lines.fold(0, (s, l) => s + l.taxable);
    costsTotal = costs.fold(0, (s, c) => s + c.amount);
    cgstTotal = lines.fold<int>(0, (s, l) => s + l.cgst) +
        costs.fold<int>(0, (s, c) => s + c.cgst);
    sgstTotal = lines.fold<int>(0, (s, l) => s + l.sgst) +
        costs.fold<int>(0, (s, c) => s + c.sgst);
    igstTotal = lines.fold<int>(0, (s, l) => s + l.igst) +
        costs.fold<int>(0, (s, c) => s + c.igst);
    ugstTotal = lines.fold<int>(0, (s, l) => s + l.ugst) +
        costs.fold<int>(0, (s, c) => s + c.ugst);
    itcBlockedTax = lines.fold<int>(0, (s, l) => s + l.blockedTax) +
        costs.fold<int>(0, (s, c) => s + c.blockedTax);
    total = lines.fold<int>(0, (s, l) => s + l.lineTotal) +
        costs.fold<int>(0, (s, c) => s + c.lineTotal);
  }

  /// Landed cost of every line (paise, whole line):
  ///   taxable value + non-deductible tax + its share of the costs marked
  ///   "spread over items" (shared by taxable value; their non-deductible
  ///   tax is spread the same way).
  Map<PoLine, int> landedCost() {
    final spread = costs
        .where((c) => c.allocateToItems)
        .fold<int>(0, (s, c) => s + c.amount + c.blockedTax);
    final base = lines.fold<int>(0, (s, l) => s + l.taxable);
    final out = <PoLine, int>{};
    var given = 0;
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      int share;
      if (i == lines.length - 1) {
        share = spread - given; // last line takes the rounding paise
      } else {
        share = base == 0 ? 0 : (spread * l.taxable / base).round();
      }
      given += share;
      out[l] = l.taxable + l.blockedTax + share;
    }
    return out;
  }

  factory PurchaseOrder.fromMap(Map<String, dynamic> r) => PurchaseOrder(
        id: r['id'] as String,
        businessId: r['business_id'] as String,
        poNumber: r['po_number'] as String? ?? '',
        periodKey: r['period_key'] as String?,
        vendorId: r['vendor_id'] as String?,
        vendorName: r['vendor_name'] as String?,
        vendorState: r['vendor_state'] as String?,
        soId: r['so_id'] as String?,
        status: r['status'] as String? ?? kPoDraft,
        billingStatus: r['billing_status'] as String? ?? kBillNone,
        poDate: _date(r['po_date']) ?? DateTime.now(),
        deliveryDate: _date(r['delivery_date']),
        shipTo: r['ship_to'] as String?,
        paymentTerms: r['payment_terms'] as String?,
        reference: r['reference'] as String?,
        notes: r['notes'] as String?,
        terms: r['terms'] as String?,
        headerText: r['header_text'] as String?,
        printHeaderText: r['print_header_text'] as bool? ?? true,
        releasedAt: _date(r['released_at']),
        deletedAt: _date(r['deleted_at']),
        createdAt: _date(r['created_at']),
        subtotal: _int(r['subtotal']),
        costsTotal: _int(r['costs_total']),
        cgstTotal: _int(r['cgst_total']),
        sgstTotal: _int(r['sgst_total']),
        igstTotal: _int(r['igst_total']),
        ugstTotal: _int(r['ugst_total']),
        itcBlockedTax: _int(r['itc_blocked_tax']),
        total: _int(r['total']),
      );

  /// Header columns written by the app (status changes go through
  /// PurchaseOrderRepository.setStatus)
  Map<String, dynamic> toHeaderMap() => {
        'business_id': businessId,
        'vendor_id': vendorId,
        'vendor_name': vendorName,
        'vendor_state': vendorState,
        'so_id': _blankToNull(soId),
        'po_date': _dateOnly(poDate),
        'delivery_date': _dateOnly(deliveryDate),
        'ship_to': _blankToNull(shipTo),
        'payment_terms': _blankToNull(paymentTerms),
        'reference': _blankToNull(reference),
        'notes': _blankToNull(notes),
        'terms': _blankToNull(terms),
        'header_text': _blankToNull(headerText),
        'print_header_text': printHeaderText,
        'subtotal': subtotal,
        'costs_total': costsTotal,
        'cgst_total': cgstTotal,
        'sgst_total': sgstTotal,
        'igst_total': igstTotal,
        'ugst_total': ugstTotal,
        'itc_blocked_tax': itcBlockedTax,
        'total': total,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

// ── Goods receipt (read side, for the History tab) ──────────────────────
class GoodsReceiptLine {
  final String poItemId;
  final String name;
  final double quantity;
  const GoodsReceiptLine(this.poItemId, this.name, this.quantity);
}

class GoodsReceipt {
  final String id;
  final String grnNumber;
  final DateTime receiptDate;
  final String? deliveryNote;
  final String? notes;
  final List<GoodsReceiptLine> lines;
  const GoodsReceipt({
    required this.id,
    required this.grnNumber,
    required this.receiptDate,
    this.deliveryNote,
    this.notes,
    this.lines = const [],
  });

  factory GoodsReceipt.fromMap(Map<String, dynamic> r) => GoodsReceipt(
        id: r['id'] as String,
        grnNumber: r['grn_number'] as String? ?? '',
        receiptDate: _date(r['receipt_date']) ?? DateTime.now(),
        deliveryNote: r['delivery_note'] as String?,
        notes: r['notes'] as String?,
        lines: [
          for (final i in (r['goods_receipt_items'] as List? ?? const []))
            GoodsReceiptLine(
                (i as Map)['po_item_id'] as String? ?? '',
                i['name'] as String? ?? '',
                _dbl(i['quantity'])),
        ],
      );
}

/// A purchase bill made from this PO (History tab)
class PoBillRef {
  final String id;
  final String billNumber;
  final DateTime billDate;
  final int total;
  const PoBillRef(this.id, this.billNumber, this.billDate, this.total);

  factory PoBillRef.fromMap(Map<String, dynamic> r) => PoBillRef(
      r['id'] as String,
      r['bill_number'] as String? ?? '',
      _date(r['bill_date']) ?? DateTime.now(),
      _int(r['total']));
}

/// Non-deductible input tax for a GST period (D-46), from purchase_bills
class ItcBlocked {
  final int cgst, sgst, igst, ugst;
  const ItcBlocked(this.cgst, this.sgst, this.igst, this.ugst);
  static const zero = ItcBlocked(0, 0, 0, 0);
  int get total => cgst + sgst + igst + ugst;
}
