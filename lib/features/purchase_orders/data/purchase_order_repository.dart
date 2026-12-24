// Purchase Orders – database access (Phase A)
// Tables: purchase_orders, purchase_order_items, purchase_order_costs,
//         goods_receipts, goods_receipt_items, purchase_bills (+ items)
// Stock, received/billed quantities and PO status are kept by triggers
// (supabase/migrations/20261219_purchase_orders.sql).

import '../../../core/supabase/supabase_client.dart';
import '../domain/purchase_order_models.dart';
import '../../../core/utils/document_numbering.dart';

// ── Numbering (R-19: the period is decided in Dart, the DB only counts) ──
// ASSUMPTION: fiscal year starts in April (India). Change [fyStartMonth]
// when the business FY setting is wired in (G-10).
const fyStartMonth = 4;

/// '26-27' for any date from Apr 2026 to Mar 2027
String fyLabel(DateTime d, {int startMonth = fyStartMonth}) {
  final startYear = d.month >= startMonth ? d.year : d.year - 1;
  String two(int y) => (y % 100).toString().padLeft(2, '0');
  return '${two(startYear)}-${two(startYear + 1)}';
}

/// D-62: one item inside a bundle (for "Show bundle items" on the PO)
class PoBundleItem {
  final String name;
  final double qty; // per ONE bundle
  final String unit;
  final bool isFree;
  const PoBundleItem(this.name, this.qty, this.unit, this.isFree);
}

class PurchaseOrderRepository {
  // ── list ──
  Stream<List<PurchaseOrder>> streamList(String businessId) => supabase
      .from('purchase_orders')
      .stream(primaryKey: ['id'])
      .eq('business_id', businessId)
      .order('po_date', ascending: false)
      .map((rows) => rows.map(PurchaseOrder.fromMap).toList());

  // ── one PO with its lines and costs ──
  Future<PurchaseOrder?> fetchFull(String poId) async {
    final row = await supabase
        .from('purchase_orders')
        .select()
        .eq('id', poId)
        .maybeSingle();
    if (row == null) return null;
    final items = await supabase
        .from('purchase_order_items')
        .select()
        .eq('po_id', poId)
        .order('line_no');
    final costs = await supabase
        .from('purchase_order_costs')
        .select()
        .eq('po_id', poId);
    final po = PurchaseOrder.fromMap(row);
    po.lines = [for (final r in items) PoLine.fromMap(r)];
    po.costs = [for (final r in costs) PoCost.fromMap(r)];
    return po;
  }

  /// Next number for PO / GRN, e.g. PO/26-27/0001
  // ↓↓ [kept from before] fixed format PREFIX/26-27/0001, April fiscal year
  // Future<({String number, String periodKey})> nextNumber(
  //     String businessId, String docType, String prefix, DateTime date) async {
  //   final period = fyLabel(date);
  //   final seq = await supabase.rpc('next_document_number', params: {
  //     'p_business_id': businessId,
  //     'p_document_type': docType,
  //     'p_period_key': period,
  //     'p_prefix': prefix,
  //   });
  //   final n = (seq as num).toInt().toString().padLeft(4, '0');
  //   return (number: '$prefix/$period/$n', periodKey: period);
  // }
  // ↑↑ [kept from before] end
  /// R-40: number from Admin → Number Ranges, using the business's own
  /// fiscal year ([prefix] is only the default when no range is saved)
  Future<({String number, String periodKey})> nextNumber(
      String businessId, String docType, String prefix, DateTime date) {
    final t = DocNumberType.fromKey(docType) ?? DocNumberType.purchaseOrder;
    return DocumentNumbering.next(businessId: businessId, type: t, date: date);
  }

  /// Save a DRAFT: header, then replace all lines and costs.
  /// Returns the PO id.
  Future<String> saveDraft(PurchaseOrder po) async {
    po.recalcTotals();
    String id = po.id;
    if (po.isNew) {
      final next = await nextNumber(
          po.businessId, 'purchase_order', 'PO', po.poDate);
      final row = await supabase
          .from('purchase_orders')
          .insert({
            ...po.toHeaderMap(),
            'po_number': next.number,
            'period_key': next.periodKey,
            'status': kPoDraft,
          })
          .select('id, po_number')
          .single();
      id = row['id'] as String;
      po.id = id;
      po.poNumber = row['po_number'] as String;
    } else {
      await supabase
          .from('purchase_orders')
          .update(po.toHeaderMap())
          .eq('id', id);
      // a draft has no receipts or bills, so lines can be replaced
      await supabase.from('purchase_order_items').delete().eq('po_id', id);
      await supabase.from('purchase_order_costs').delete().eq('po_id', id);
    }
    if (po.lines.isNotEmpty) {
      await supabase.from('purchase_order_items').insert([
        for (var i = 0; i < po.lines.length; i++)
          po.lines[i].toInsertMap(id, po.businessId, i + 1)
      ]);
    }
    if (po.costs.isNotEmpty) {
      await supabase.from('purchase_order_costs').insert(
          [for (final c in po.costs) c.toInsertMap(id, po.businessId)]);
    }
    return id;
  }

  /// Header-only update (notes, terms … on a released PO)
  Future<void> updateHeaderText(PurchaseOrder po) async {
    await supabase.from('purchase_orders').update({
      'notes': po.notes,
      'terms': po.terms,
      'ship_to': po.shipTo,
      'payment_terms': po.paymentTerms,
      'reference': po.reference,
      'delivery_date': po.deliveryDate?.toIso8601String().split('T').first,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', po.id);
  }

  /// draft → released (locks the lines, D-48), released → draft,
  /// → closed, → cancelled. The database refuses moves that are not allowed.
  Future<void> setStatus(String poId, String status) async {
    final map = <String, dynamic>{
      'status': status,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (status == kPoReleased) {
      map['released_at'] = DateTime.now().toUtc().toIso8601String();
      map['released_by'] = supabase.auth.currentUser?.id;
    }
    if (status == kPoDraft) {
      map['released_at'] = null;
      map['released_by'] = null;
    }
    await supabase.from('purchase_orders').update(map).eq('id', poId);
    if (status == kPoReleased) {
      // works out released / part received / received from the lines
      await supabase.rpc('refresh_po_status', params: {'p_po': poId});
    }
  }

  // ↓↓ [kept from before] removed the row for good
  // Future<void> delete(String poId) async {
  //   final r =
  //       await supabase.from('purchase_orders').delete().eq('id', poId).select();
  //   if (r.isEmpty) {
  //     throw Exception('The PO was not deleted. You may not have permission.');
  //   }
  // }
  // ↑↑ [kept from before] end

  /// Request 3: "Delete" only MARKS the PO (draft / cancelled ones);
  /// it moves to the Deleted section and can be restored.
  Future<void> delete(String poId) async {
    final r = await supabase
        .from('purchase_orders')
        .update({
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
          'deleted_by': supabase.auth.currentUser?.id,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', poId)
        .select('id');
    if (r.isEmpty) {
      throw Exception('The PO was not deleted. You may not have permission.');
    }
  }

  /// D-60: remove a DRAFT PO for good (the screen asks first).
  /// Lines and costs go first; the database refuses anything but a draft.
  Future<void> deleteDraft(String poId) async {
    await supabase.from('purchase_order_items').delete().eq('po_id', poId);
    await supabase.from('purchase_order_costs').delete().eq('po_id', poId);
    final r = await supabase
        .from('purchase_orders')
        .delete()
        .eq('id', poId)
        .select('id');
    if (r.isEmpty) {
      throw Exception('The PO was not deleted. You may not have permission.');
    }
  }

  /// Back from the Deleted section (keeps its draft / cancelled status)
  Future<void> restore(String poId) async {
    await supabase.from('purchase_orders').update({
      'deleted_at': null,
      'deleted_by': null,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', poId);
  }

  // ── goods receipt (D-43): stock goes up here ──
  /// [qty] = PO line id → quantity received now
  Future<void> receive({
    required PurchaseOrder po,
    required Map<String, double> qty,
    required DateTime receiptDate,
    String? deliveryNote,
    String? notes,
  }) async {
    final lines = po.lines.where((l) => (qty[l.id] ?? 0) > 0).toList();
    if (lines.isEmpty) throw Exception('Enter a received quantity.');
    final next =
        await nextNumber(po.businessId, 'goods_receipt', 'GRN', receiptDate);
    final grn = await supabase
        .from('goods_receipts')
        .insert({
          'business_id': po.businessId,
          'po_id': po.id,
          'grn_number': next.number,
          'period_key': next.periodKey,
          'receipt_date': receiptDate.toIso8601String().split('T').first,
          'vendor_id': po.vendorId,
          'delivery_note': (deliveryNote ?? '').trim().isEmpty
              ? null
              : deliveryNote!.trim(),
          'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
        })
        .select('id')
        .single();
    final grnId = grn['id'] as String;
    try {
      await supabase.from('goods_receipt_items').insert([
        for (final l in lines)
          {
            'business_id': po.businessId,
            'grn_id': grnId,
            'po_item_id': l.id,
            'product_id': l.productId,
            'name': l.name,
            'quantity': qty[l.id],
          }
      ]);
    } catch (_) {
      // e.g. more than ordered: remove the empty receipt again
      await supabase.from('goods_receipts').delete().eq('id', grnId);
      rethrow;
    }
  }

  Future<List<GoodsReceipt>> receipts(String poId) async {
    final rows = await supabase
        .from('goods_receipts')
        .select('*, goods_receipt_items(po_item_id, name, quantity)')
        .eq('po_id', poId)
        .order('receipt_date');
    return [for (final r in rows) GoodsReceipt.fromMap(r)];
  }

  /// Reverse a receipt: the trigger takes the stock back out
  Future<void> reverseReceipt(String grnId) async {
    final r = await supabase
        .from('goods_receipts')
        .delete()
        .eq('id', grnId)
        .select();
    if (r.isEmpty) {
      throw Exception('The receipt was not reversed. You may not have permission.');
    }
  }

  // ── bills made from this PO ──
  Future<List<PoBillRef>> bills(String poId) async {
    final rows = await supabase
        .from('purchase_bills')
        .select('id, bill_number, bill_date, total')
        .eq('purchase_order_id', poId)
        .isFilter('deleted_at', null) // NEW (R-43): deleted bills left out
        .order('bill_date');
    return [for (final r in rows) PoBillRef.fromMap(r)];
  }

  /// Costs of this PO that are already on a bill
  Future<Set<String>> billedCostIds(String poId, List<String> costIds) async {
    if (costIds.isEmpty) return {};
    final rows = await supabase
        .from('purchase_bill_items')
        // [kept from before] .select('po_cost_id')
        // R-43: a cost on a deleted bill is free to bill again
        .select('po_cost_id, purchase_bills!inner(deleted_at)')
        .inFilter('po_cost_id', costIds)
        .isFilter('purchase_bills.deleted_at', null);
    return {for (final r in rows) r['po_cost_id'] as String};
  }

  /// FLIP TO BILL: creates a normal purchase bill linked to the PO.
  ///  • lines are marked stock_already_received by the database (D-43)
  ///  • vendor outstanding goes up (existing trigger)
  ///  • billed_qty on the PO goes up (trigger)
  /// [qty] = PO line id → quantity to bill now
  Future<String> flipToBill({
    required PurchaseOrder po,
    required Map<String, double> qty,
    required List<PoCost> costs,
    required String billNumber,
    required DateTime billDate,
    String? buyerState,
    String? notes,
  }) async {
    final items = <Map<String, dynamic>>[];
    var subtotal = 0, cgst = 0, sgst = 0, igst = 0, ugst = 0, total = 0;

    for (final l in po.lines) {
      final q = qty[l.id] ?? 0;
      if (q <= 0) continue;
      final g = gstFor(
          unitPrice: l.netUnitPrice,
          quantity: q,
          taxRate: l.taxRate,
          sellerState: po.vendorState ?? buyerState,
          buyerState: buyerState);
      final tax = g.cgst + g.sgst + g.igst + g.ugst;
      subtotal += g.lineTotal - tax;
      cgst += g.cgst;
      sgst += g.sgst;
      igst += g.igst;
      ugst += g.ugst;
      total += g.lineTotal;
      items.add({
        'business_id': po.businessId,
        'product_id': l.productId,
        'name': l.name,
        'quantity': q,
        'unit_price': l.netUnitPrice, // discount already taken off
        'tax_rate': l.taxRate,
        'cgst_amount': g.cgst,
        'sgst_amount': g.sgst,
        'igst_amount': g.igst,
        'ugst_amount': g.ugst,
        'line_total': g.lineTotal,
        'po_item_id': l.id,
        'itc_eligible': l.itcEligible,
        'gl_account_id': l.accountType == kAcctGl ? l.glAccountId : null,
      });
    }
    for (final c in costs) {
      final g = gstFor(
          unitPrice: c.amount,
          quantity: 1,
          taxRate: c.taxRate,
          sellerState: po.vendorState ?? buyerState,
          buyerState: buyerState);
      final tax = g.cgst + g.sgst + g.igst + g.ugst;
      subtotal += g.lineTotal - tax;
      cgst += g.cgst;
      sgst += g.sgst;
      igst += g.igst;
      ugst += g.ugst;
      total += g.lineTotal;
      items.add({
        'business_id': po.businessId,
        'product_id': null, // costs never touch stock
        'name': c.name,
        'quantity': 1,
        'unit_price': c.amount,
        'tax_rate': c.taxRate,
        'cgst_amount': g.cgst,
        'sgst_amount': g.sgst,
        'igst_amount': g.igst,
        'ugst_amount': g.ugst,
        'line_total': g.lineTotal,
        'po_cost_id': c.id,
        'itc_eligible': c.itcEligible,
        'gl_account_id': c.glAccountId,
      });
    }
    if (items.isEmpty) throw Exception('Nothing to bill.');
    // R-40: our own purchase bill number (Admin → Number Ranges)
    final docNo = await DocumentNumbering.next(
        businessId: po.businessId,
        type: DocNumberType.purchaseBill,
        date: billDate);

    final bill = await supabase
        .from('purchase_bills')
        .insert({
          'business_id': po.businessId,
          'vendor_id': po.vendorId, // D-16: vendor required
          'bill_number': billNumber,
          'doc_number': docNo.number,
          'bill_date': billDate.toIso8601String(),
          'subtotal': subtotal,
          'cgst_total': cgst,
          'sgst_total': sgst,
          'igst_total': igst,
          'ugst_total': ugst,
          'total': total,
          'notes': (notes ?? '').trim().isEmpty
              ? 'From ${po.poNumber}'
              : notes!.trim(),
          'purchase_order_id': po.id,
        })
        .select('id')
        .single();
    final billId = bill['id'] as String;
    try {
      await supabase.from('purchase_bill_items').insert(
          [for (final m in items) {...m, 'purchase_bill_id': billId}]);
    } catch (_) {
      await supabase.from('purchase_bills').delete().eq('id', billId);
      rethrow;
    }
    return billId;
  }

  // ── Goods Receipt tab: released POs with open lines (no prices shown) ──
  Future<List<PurchaseOrder>> openForReceipt(String businessId) async {
    final rows = await supabase
        .from('purchase_orders')
        .select('*, purchase_order_items(*)')
        .eq('business_id', businessId)
        .inFilter('status', [kPoReleased, kPoPartReceived])
        .order('po_date');
    return [
      for (final r in rows)
        PurchaseOrder.fromMap(r)
          ..lines = [
            for (final i in (r['purchase_order_items'] as List? ?? const []))
              PoLine.fromMap(Map<String, dynamic>.from(i as Map))
          ]
    ];
  }

  /// Latest receipts of the business (Goods Receipt tab → Receipts)
  Future<List<({GoodsReceipt grn, String poId, String poNumber, String vendor})>>
      recentReceipts(String businessId, {int limit = 100}) async {
    final rows = await supabase
        .from('goods_receipts')
        .select('*, goods_receipt_items(po_item_id, name, quantity), '
            'purchase_orders(po_number, vendor_name)')
        .eq('business_id', businessId)
        .order('receipt_date', ascending: false)
        .limit(limit);
    return [
      for (final r in rows)
        (
          grn: GoodsReceipt.fromMap(r),
          poId: r['po_id'] as String,
          poNumber: (r['purchase_orders'] as Map?)?['po_number'] as String? ?? '',
          vendor: (r['purchase_orders'] as Map?)?['vendor_name'] as String? ?? '',
        )
    ];
  }

  // ── Bill against PO (Purchases): POs with received-not-billed lines or
  //    unbilled charges, for bill posters without PO access ──
  Future<List<PurchaseOrder>> billable(String businessId) async {
    final rows = await supabase
        .from('purchase_orders')
        .select('*, purchase_order_items(*), purchase_order_costs(*)')
        .eq('business_id', businessId)
        .inFilter('status', [kPoReleased, kPoPartReceived, kPoReceived, kPoClosed])
        .neq('billing_status', kBillFull)
        .order('po_date');
    final list = [
      for (final r in rows)
        PurchaseOrder.fromMap(r)
          ..lines = [
            for (final i in (r['purchase_order_items'] as List? ?? const []))
              PoLine.fromMap(Map<String, dynamic>.from(i as Map))
          ]
          ..costs = [
            for (final c in (r['purchase_order_costs'] as List? ?? const []))
              PoCost.fromMap(Map<String, dynamic>.from(c as Map))
          ]
    ];
    return list.where((p) => p.lines.any((l) => l.openToBill > 0)).toList();
  }

  // ── PO reports: POs with their lines, by PO date ──
  Future<List<PurchaseOrder>> forReport(
      String businessId, DateTime from, DateTime to) async {
    String d(DateTime x) => x.toIso8601String().split('T').first;
    final rows = await supabase
        .from('purchase_orders')
        .select('*, purchase_order_items(*)')
        .eq('business_id', businessId)
        .gte('po_date', d(from))
        .lte('po_date', d(to))
        .order('po_date');
    return [
      for (final r in rows)
        PurchaseOrder.fromMap(r)
          ..lines = [
            for (final i in (r['purchase_order_items'] as List? ?? const []))
              PoLine.fromMap(Map<String, dynamic>.from(i as Map))
          ]
    ];
  }

  /// D-62: the items of every bundle among [productIds] (one query).
  /// Products that are not bundles are simply not in the result.
  Future<Map<String, List<PoBundleItem>>> bundleItems(
      List<String> productIds) async {
    if (productIds.isEmpty) return {};
    final rows = await supabase
        .from('product_components')
        .select('bundle_product_id, qty, is_free, sort_order, '
            'component:products!component_product_id(name, unit)')
        .inFilter('bundle_product_id', productIds)
        .order('sort_order');
    final out = <String, List<PoBundleItem>>{};
    for (final r in rows) {
      final c = r['component'] as Map?;
      if (c == null) continue;
      (out[r['bundle_product_id'] as String] ??= []).add(PoBundleItem(
          c['name'] as String? ?? '',
          (r['qty'] as num?)?.toDouble() ?? 1,
          c['unit'] as String? ?? 'pcs',
          r['is_free'] as bool? ?? false));
    }
    return out;
  }

  // ── for the PO print-out ──
  Future<Map<String, dynamic>?> rowMap(String table, String id) =>
      supabase.from(table).select().eq('id', id).maybeSingle();

  // ── GST reports: non-deductible input tax for a period (D-46) ──
  Future<ItcBlocked> itcBlocked(
      String businessId, DateTime start, DateTime end) async {
    String d(DateTime x) => x.toIso8601String().split('T').first;
    final rows = await supabase
        .from('purchase_bills')
        .select('itc_blocked_cgst, itc_blocked_sgst, itc_blocked_igst, itc_blocked_ugst')
        .eq('business_id', businessId)
        .isFilter('deleted_at', null) // NEW (R-43): deleted bills left out
        .gte('bill_date', d(start))
        .lte('bill_date', d(end));
    var c = 0, s = 0, i = 0, u = 0;
    for (final r in rows) {
      c += (r['itc_blocked_cgst'] as num?)?.round() ?? 0;
      s += (r['itc_blocked_sgst'] as num?)?.round() ?? 0;
      i += (r['itc_blocked_igst'] as num?)?.round() ?? 0;
      u += (r['itc_blocked_ugst'] as num?)?.round() ?? 0;
    }
    return ItcBlocked(c, s, i, u);
  }
}
