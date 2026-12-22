import 'package:uuid/uuid.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/purchase_bill.dart';
import '../../../core/utils/document_numbering.dart';

/// NEW: one row of the Purchase Bills list – the bill plus two columns that
/// the PurchaseBill model does not have (so no model change / build_runner).
class PurchaseBillListRow {
  final PurchaseBill bill;
  final String? docNumber; // OUR number (Number Ranges), e.g. PB/26-27/0001
  final DateTime? deletedAt; // set = in the Deleted section (R-43)
  const PurchaseBillListRow(
      {required this.bill, this.docNumber, this.deletedAt});
  bool get isDeleted => deletedAt != null;
}

class PurchaseBillRepository {
  final _uuid = const Uuid();

  Future<PurchaseBill> create(
      PurchaseBill bill, List<PurchaseBillItem> items) async {
    final id = _uuid.v4();
    // R-40: our own number for the bill (Admin → Number Ranges);
    // bill_number stays the vendor's number
    final docNo = await DocumentNumbering.next(
        businessId: bill.businessId,
        type: DocNumberType.purchaseBill,
        date: bill.billDate);
    await supabase.from('purchase_bills').insert({
      'id': id,
      'business_id': bill.businessId,
      'vendor_id': bill.vendorId,
      'bill_number': bill.billNumber,
      'doc_number': docNo.number,
      'bill_date': bill.billDate.toIso8601String(),
      'subtotal': bill.subtotal,
      'cgst_total': bill.cgstTotal,
      'sgst_total': bill.sgstTotal,
      'igst_total': bill.igstTotal,
      'ugst_total': bill.ugstTotal,
      'total': bill.total,
      'notes': bill.notes,
    });
    if (items.isNotEmpty) {
      final itemMaps =
          items.map((i) => i.toInsertMap(id, bill.businessId)).toList();
      await supabase.from('purchase_bill_items').insert(itemMaps);
    }
    return bill.copyWith(id: id, items: items);
  }

  Stream<List<PurchaseBill>> streamForPeriod(
      String businessId, DateTime start, DateTime end) {
    return supabase
        .from('purchase_bills')
        .stream(primaryKey: ['id'])
        .eq('business_id', businessId)
        .order('bill_date', ascending: false)
        // [kept from before] deleted bills were included
        // .map((rows) => rows
        //     .map((r) => PurchaseBill.fromJson(r))
        //     .where(
        //         (b) => !b.billDate.isBefore(start) && !b.billDate.isAfter(end))
        //     .toList());
        // R-43: deleted bills never count (GST reports, ITC …)
        .map((rows) => rows
            .where((r) => r['deleted_at'] == null)
            .map((r) => PurchaseBill.fromJson(r))
            .where(
                (b) => !b.billDate.isBefore(start) && !b.billDate.isAfter(end))
            .toList());
  }

  /// NEW: for the Purchase Bills list – active AND deleted bills, with our
  /// doc number. The screen splits them into "Active" and "Deleted".
  Stream<List<PurchaseBillListRow>> streamListRows(
      String businessId, DateTime start, DateTime end) {
    return supabase
        .from('purchase_bills')
        .stream(primaryKey: ['id'])
        .eq('business_id', businessId)
        .order('bill_date', ascending: false)
        .map((rows) => [
              for (final r in rows)
                PurchaseBillListRow(
                  bill: PurchaseBill.fromJson(r),
                  docNumber: r['doc_number'] as String?,
                  deletedAt:
                      DateTime.tryParse(r['deleted_at']?.toString() ?? ''),
                )
            ]
                .where((x) =>
                    !x.bill.billDate.isBefore(start) &&
                    !x.bill.billDate.isAfter(end))
                .toList());
  }

  // ↓↓ [kept from before] planned RPCs – replaced by a plain update; the
  // database trigger (20261221_soft_delete_step2.sql) does the reversal
  // Future<void> softDelete(String billId) =>
  //     supabase.rpc('soft_delete_purchase_bill', params: {'p_bill_id': billId});
  // Future<void> restore(String billId) =>
  //     supabase.rpc('restore_purchase_bill', params: {'p_bill_id': billId});
  // ↑↑ [kept from before] end

  /// R-43: move the bill to Deleted. The database takes the stock back out,
  /// gives the PO its billed qty back and drops it from the vendor balance.
  Future<void> softDelete(String billId) async {
    final r = await supabase
        .from('purchase_bills')
        .update({
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
          'deleted_by': supabase.auth.currentUser?.id,
        })
        .eq('id', billId)
        .select('id');
    if (r.isEmpty) {
      throw Exception('The bill was not deleted. You may not have permission.');
    }
  }

  /// R-43: back from Deleted – stock, vendor balance and PO qty added again.
  Future<void> restore(String billId) async {
    await supabase.from('purchase_bills').update({
      'deleted_at': null,
      'deleted_by': null,
    }).eq('id', billId);
  }

  /// When the bill was deleted (null = active). For the detail screen.
  Future<DateTime?> deletedAt(String billId) async {
    final r = await supabase
        .from('purchase_bills')
        .select('deleted_at')
        .eq('id', billId)
        .maybeSingle();
    return DateTime.tryParse(r?['deleted_at']?.toString() ?? '');
  }

  Future<PurchaseBill?> fetchWithItems(String billId) async {
    final row = await supabase
        .from('purchase_bills')
        .select()
        .eq('id', billId)
        .maybeSingle();
    if (row == null) return null;
    final items = await supabase
        .from('purchase_bill_items')
        .select()
        .eq('purchase_bill_id', billId)
        .order('name');
    return PurchaseBill.fromJson(row).copyWith(
        items: items.map<PurchaseBillItem>(PurchaseBillItem.fromJson).toList());
  }

  Future<void> update(PurchaseBill b, List<PurchaseBillItem> items) async {
    await supabase.rpc('update_purchase_bill', params: {
      'p_bill_id': b.id,
      'p_header': {
        'vendor_id': b.vendorId,
        'bill_number': b.billNumber,
        'bill_date': b.billDate.toIso8601String().split('T').first,
        'subtotal': b.subtotal,
        'cgst_total': b.cgstTotal,
        'sgst_total': b.sgstTotal,
        'igst_total': b.igstTotal,
        'ugst_total': b.ugstTotal,
        'total': b.total,
        'notes': b.notes,
      },
      'p_items': [for (final i in items) i.toInsertMap(b.id, b.businessId)],
    });
  }

  // ↓↓ [kept from before] removed the bill for good (the database refuses
  // this now, R-43)
  // // Deleting the bill deletes its items, and the triggers reverse stock and the vendor balance
  // Future<void> delete(String billId) async {
  //   final r = await supabase
  //       .from('purchase_bills')
  //       .delete()
  //       .eq('id', billId)
  //       .select();
  //   if (r.isEmpty)
  //     throw Exception('The bill was not deleted. You may not have permission.');
  // }
  // ↑↑ [kept from before] end

  /// R-43: "Delete" moves the bill to Deleted (same as [softDelete])
  Future<void> delete(String billId) => softDelete(billId);

// Products whose stock would drop below zero after the change (delta = new qty minus old qty)
  Future<List<String>> productsGoingNegative(Map<String, double> delta) async {
    final ids =
        delta.entries.where((e) => e.value < 0).map((e) => e.key).toList();
    if (ids.isEmpty) return [];
    final rows = await supabase
        .from('products')
        .select('id, name, stock_qty')
        .inFilter('id', ids);
    return [
      for (final r in rows)
        if (((r['stock_qty'] as num?) ?? 0) + delta[r['id']]! < 0)
          '${r['name']}'
    ];
  }
}
