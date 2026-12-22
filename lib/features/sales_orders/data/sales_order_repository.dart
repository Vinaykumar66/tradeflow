// Sales Orders (Phase B, D-47): a sales order is an `invoices` row with
// document_type = 'sales_order', created and edited with the normal invoice
// screen. Quantities are tracked per line:
//   • invoiced_qty  – kept by the database (trigger ii_so_invoiced_sync)
//   • ordered qty   – PO lines pointing at the SO line (so_item_id),
//                     cancelled POs not counted (worked out here)
// No stock moves for a sales order (stock triggers only act on invoices).

import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/invoice.dart';

// kDocTypeSalesOrder lives in shared/models/invoice.dart
// SO status values (same text the database trigger writes)
const kSoPartInvoiced = 'partial'; // part invoiced
// fully invoiced = kStatusConverted, cancelled = kStatusCancelled

String soStatusLabel(String s) => switch (s) {
      kSoPartInvoiced => 'Part invoiced',
      kStatusConverted => 'Invoiced',
      kStatusCancelled => 'Cancelled',
      _ => 'Open',
    };

double _dbl(dynamic v) => (v as num?)?.toDouble() ?? 0;
int _int(dynamic v) => (v as num?)?.round() ?? 0;

/// One sales order line with its progress
class SoLine {
  final String id;
  final String? productId;
  final String name;
  final String? description;
  final String unit;
  final String? hsnSacCode;
  final String? commodityCode;
  final double quantity;
  final int unitPrice;
  final int mrp;
  final double discountPct;
  final double taxRate;
  final bool taxInclusive;
  final int lineTotal;
  final String? bundleProductId; // set on the items of a bundle
  final String? bundleName;
  final int sortOrder;
  final double invoicedQty;
  double orderedQty = 0; // on POs (filled by the repository)
  bool isBundleHeader = false; // the bundle line itself (never ordered)

  SoLine.fromMap(Map<String, dynamic> r)
      : id = r['id'] as String,
        productId = r['product_id'] as String?,
        name = r['name'] as String? ?? '',
        description = r['description'] as String?,
        unit = r['unit'] as String? ?? 'pcs',
        hsnSacCode = r['hsn_sac_code'] as String?,
        commodityCode = r['commodity_code'] as String?,
        quantity = _dbl(r['quantity']),
        unitPrice = _int(r['unit_price']),
        mrp = _int(r['mrp']),
        discountPct = _dbl(r['discount_pct']),
        taxRate = _dbl(r['tax_rate']),
        taxInclusive = r['tax_inclusive'] as bool? ?? false,
        lineTotal = _int(r['line_total']),
        bundleProductId = r['bundle_product_id'] as String?,
        bundleName = r['bundle_name'] as String?,
        sortOrder = _int(r['sort_order']),
        invoicedQty = _dbl(r['invoiced_qty']);

  double get openToInvoice =>
      quantity - invoicedQty < 0 ? 0 : quantity - invoicedQty;
  double get openToOrder =>
      isBundleHeader || productId == null || quantity - orderedQty < 0
          ? 0
          : quantity - orderedQty;

  /// Invoice line for [qty] of this SO line (keeps price, discount, GST
  /// rate and bundle marks; links back with soItemId)
  InvoiceItem toInvoiceItem(String businessId, double qty) => InvoiceItem(
        id: '',
        invoiceId: '',
        businessId: businessId,
        productId: productId,
        name: name,
        description: description,
        quantity: qty,
        unit: unit,
        unitPrice: unitPrice,
        mrp: mrp,
        discountPct: discountPct,
        taxRate: taxRate,
        taxInclusive: taxInclusive,
        sortOrder: sortOrder,
        hsnSacCode: hsnSacCode,
        commodityCode: commodityCode,
        bundleProductId: bundleProductId,
        bundleName: bundleName,
        soItemId: id,
      );
}

class SalesOrderView {
  final Invoice so;
  final List<SoLine> lines;
  const SalesOrderView(this.so, this.lines);

  bool get isCancelled => so.status == kStatusCancelled;
  bool get hasLinks =>
      lines.any((l) => l.invoicedQty > 0 || l.orderedQty > 0);
  bool get canInvoice =>
      !isCancelled && lines.any((l) => l.openToInvoice > 0);
  bool get canOrder => !isCancelled && lines.any((l) => l.openToOrder > 0);
}

class SalesOrderRepository {
  // ↓↓ [kept from before] deleted SOs were listed too
  // Future<List<Invoice>> list(String businessId) async {
  //   final rows = await supabase
  //       .from('invoices')
  //       .select()
  //       .eq('business_id', businessId)
  //       .eq('document_type', kDocTypeSalesOrder)
  //       .order('issue_date', ascending: false);
  //   return [for (final r in rows) Invoice.fromJson(r)];
  // }
  // ↑↑ [kept from before] end

  /// All SOs of a business, newest first.
  /// R-43: [deleted] = false → active SOs, true → the Deleted section.
  Future<List<Invoice>> list(String businessId, {bool deleted = false}) async {
    var q = supabase
        .from('invoices')
        .select()
        .eq('business_id', businessId)
        .eq('document_type', kDocTypeSalesOrder);
    q = deleted ? q.not('deleted_at', 'is', null) : q.isFilter('deleted_at', null);
    final rows = await q.order('issue_date', ascending: false);
    return [for (final r in rows) Invoice.fromJson(r)];
  }

  /// R-43: move the SO to Deleted. The database refuses it when the SO is
  /// (part) invoiced or ordered on a PO (clear message).
  Future<void> softDelete(String soId) async {
    final r = await supabase
        .from('invoices')
        .update({
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
          'deleted_by': supabase.auth.currentUser?.id,
        })
        .eq('id', soId)
        .select('id');
    if (r.isEmpty) {
      throw Exception('Not deleted. You may not have permission.');
    }
  }

  /// R-43: back from Deleted
  Future<void> restore(String soId) async {
    await supabase.from('invoices').update({
      'deleted_at': null,
      'deleted_by': null,
    }).eq('id', soId);
  }

  /// One SO with its lines, invoiced and ordered quantities
  Future<SalesOrderView?> fetch(String soId) async {
    final row = await supabase
        .from('invoices')
        .select()
        .eq('id', soId)
        .maybeSingle();
    if (row == null) return null;
    final items = await supabase
        .from('invoice_items')
        .select()
        .eq('invoice_id', soId)
        .order('sort_order');
    final lines = [for (final r in items) SoLine.fromMap(r)];

    // the bundle line = a line whose product is the bundle of other lines
    final bundleIds = {
      for (final l in lines)
        if (l.bundleProductId != null) l.bundleProductId!
    };
    for (final l in lines) {
      l.isBundleHeader =
          l.bundleProductId == null && bundleIds.contains(l.productId);
    }

    // ordered on POs (cancelled POs do not count)
    if (lines.isNotEmpty) {
      final po = await supabase
          .from('purchase_order_items')
          // [kept from before] .select('so_item_id, quantity, purchase_orders(status)')
          .select('so_item_id, quantity, purchase_orders(status, deleted_at)')
          .inFilter('so_item_id', [for (final l in lines) l.id]);
      final ordered = <String, double>{};
      for (final r in po) {
        final status = (r['purchase_orders'] as Map?)?['status'];
        if (status == 'cancelled') continue;
        // a deleted (draft) PO does not count as ordered
        if ((r['purchase_orders'] as Map?)?['deleted_at'] != null) continue;
        final k = r['so_item_id'] as String;
        ordered[k] = (ordered[k] ?? 0) + _dbl(r['quantity']);
      }
      for (final l in lines) {
        l.orderedQty = ordered[l.id] ?? 0;
      }
    }
    return SalesOrderView(Invoice.fromJson(row), lines);
  }

  /// Invoices and POs made from this SO (History)
  Future<({List<Map<String, dynamic>> invoices, List<Map<String, dynamic>> pos})>
      linkedDocs(List<String> lineIds) async {
    if (lineIds.isEmpty) return (invoices: <Map<String, dynamic>>[], pos: <Map<String, dynamic>>[]);
    final inv = await supabase
        .from('invoice_items')
        .select('invoices(id, invoice_number, issue_date, total, status, document_type)')
        .inFilter('so_item_id', lineIds);
    final po = await supabase
        .from('purchase_order_items')
        .select('purchase_orders(id, po_number, po_date, status, vendor_name)')
        .inFilter('so_item_id', lineIds);
    // one entry per document
    final invById = <String, Map<String, dynamic>>{};
    for (final r in inv) {
      final m = r['invoices'] as Map?;
      if (m != null && m['document_type'] == kDocTypeInvoice) {
        invById[m['id'] as String] = Map<String, dynamic>.from(m);
      }
    }
    final poById = <String, Map<String, dynamic>>{};
    for (final r in po) {
      final m = r['purchase_orders'] as Map?;
      if (m != null) poById[m['id'] as String] = Map<String, dynamic>.from(m);
    }
    return (invoices: invById.values.toList(), pos: poById.values.toList());
  }

  /// One invoice row (to open a linked invoice)
  Future<Invoice?> invoiceRow(String id) async {
    final r =
        await supabase.from('invoices').select().eq('id', id).maybeSingle();
    return r == null ? null : Invoice.fromJson(r);
  }

  /// SOs that still have something to order (for "Add from sales order")
  Future<List<Invoice>> openForOrdering(String businessId) async {
    final all = await list(businessId);
    return all
        .where((s) =>
            s.status != kStatusCancelled && s.status != kStatusConverted)
        .toList();
  }

  /// Cancel: only when nothing is invoiced or ordered (checked by the screen)
  Future<void> cancel(String soId) async {
    await supabase
        .from('invoices')
        .update({'status': kStatusCancelled}).eq('id', soId);
  }

  /// Purchase price + GST rate of products (for PO lines made from a SO)
  Future<Map<String, ({int cost, double rate})>> productCosts(
      List<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await supabase
        .from('products')
        .select('id, cost_price, tax_rate')
        .inFilter('id', ids);
    return {
      for (final r in rows)
        r['id'] as String:
            (cost: _int(r['cost_price']), rate: _dbl(r['tax_rate']))
    };
  }
}
