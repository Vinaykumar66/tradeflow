// Staff orders report (hotels) – reads KOTs and bills for a date range.
// Read-only: nothing is written. No new tables or columns are needed;
// it uses the KOT/bill fields added in 20261215_hotel_foundation.sql
// (table_no, waiter_uid, waiter_code, waiter_name, tip_amount).

import '../../../core/constants/table_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/invoice.dart';

/// One KOT (= one order sent to the kitchen)
class StaffOrder {
  final String id;
  final String kotNo; // short number, e.g. 12
  final String tableNo; // e.g. T5
  final String waiterKey; // groups rows of the same waiter
  final String waiterLabel; // e.g. "W01 · Ravi"
  final String status; // open / converted / cancelled
  final DateTime when; // local time the KOT was made
  final int total; // paise, incl. GST
  double items; // total quantity on the KOT (filled after items load)

  StaffOrder({
    required this.id,
    required this.kotNo,
    required this.tableNo,
    required this.waiterKey,
    required this.waiterLabel,
    required this.status,
    required this.when,
    required this.total,
    this.items = 0,
  });

  bool get isCancelled => status == kStatusCancelled;
}

/// One bill (tax invoice) that came from a table
class StaffBill {
  final String waiterKey;
  final String waiterLabel;
  final String tableNo;
  final DateTime when;
  final int total; // paise, incl. tip
  final int tip; // paise

  StaffBill({
    required this.waiterKey,
    required this.waiterLabel,
    required this.tableNo,
    required this.when,
    required this.total,
    required this.tip,
  });
}

class StaffReportData {
  final List<StaffOrder> orders;
  final List<StaffBill> bills;
  const StaffReportData(this.orders, this.bills);
}

class StaffOrdersRepository {
  static const _page = 1000; // Supabase returns at most 1000 rows per call

  /// [from] and [to] are local dates; [to] is included (whole day).
  Future<StaffReportData> load({
    required String businessId,
    required DateTime from,
    required DateTime to,
  }) async {
    final start = DateTime(from.year, from.month, from.day).toUtc();
    final end = DateTime(to.year, to.month, to.day + 1).toUtc(); // exclusive

    final kotRows = await _rows(businessId, kDocTypeKot, start, end);
    final billRows = await _rows(businessId, kDocTypeInvoice, start, end);

    final orders = [
      for (final r in kotRows)
        StaffOrder(
          id: r['id'] as String,
          kotNo: '${(r['extra_fields'] as Map?)?['kot_no'] ?? r['invoice_number']}',
          tableNo: (r['table_no'] as String?) ?? '-',
          waiterKey: _waiterKey(r),
          waiterLabel: _waiterLabel(r),
          status: (r['status'] as String?) ?? '',
          when: DateTime.parse(r['created_at'] as String).toLocal(),
          total: (r['total'] as num?)?.toInt() ?? 0,
        ),
    ];

    // Bills: only real, non-cancelled bills that carry a waiter/table
    final bills = [
      for (final r in billRows)
        if (r['status'] != kStatusCancelled &&
            (r['waiter_uid'] != null || r['waiter_code'] != null))
          StaffBill(
            waiterKey: _waiterKey(r),
            waiterLabel: _waiterLabel(r),
            tableNo: (r['table_no'] as String?) ?? '-',
            when: DateTime.parse(r['created_at'] as String).toLocal(),
            total: (r['total'] as num?)?.toInt() ?? 0,
            tip: (r['tip_amount'] as num?)?.toInt() ?? 0,
          ),
    ];

    await _fillItemCounts(orders);
    return StaffReportData(orders, bills);
  }

  // Header rows of one document type in the time range, page by page
  Future<List<Map<String, dynamic>>> _rows(
      String businessId, String docType, DateTime start, DateTime end) async {
    final out = <Map<String, dynamic>>[];
    for (var first = 0;; first += _page) {
      final rows = await supabase
          .from(SupabaseTables.invoices)
          .select('id, invoice_number, status, total, tip_amount, table_no, '
              'waiter_uid, waiter_code, waiter_name, created_at, extra_fields')
          .eq('business_id', businessId)
          .eq('document_type', docType)
          .isFilter('deleted_at', null) // R-43: deleted bills not counted
          .gte('created_at', start.toIso8601String())
          .lt('created_at', end.toIso8601String())
          .order('created_at')
          .range(first, first + _page - 1);
      out.addAll(rows);
      if (rows.length < _page) break;
    }
    return out;
  }

  // Adds up item quantities per KOT (50 KOTs per call keeps URLs short)
  Future<void> _fillItemCounts(List<StaffOrder> orders) async {
    final byId = {for (final o in orders) o.id: o};
    final ids = byId.keys.toList();
    for (var i = 0; i < ids.length; i += 50) {
      final chunk = ids.sublist(i, i + 50 > ids.length ? ids.length : i + 50);
      for (var first = 0;; first += _page) {
        final rows = await supabase
            .from(SupabaseTables.invoiceItems)
            .select('invoice_id, quantity')
            .inFilter('invoice_id', chunk)
            .range(first, first + _page - 1);
        for (final r in rows) {
          final o = byId[r['invoice_id']];
          if (o != null) o.items += (r['quantity'] as num?)?.toDouble() ?? 0;
        }
        if (rows.length < _page) break;
      }
    }
  }

  // Same waiter = same login (uid); old rows without uid use the code
  static String _waiterKey(Map<String, dynamic> r) =>
      (r['waiter_uid'] as String?) ??
      (r['waiter_code'] as String?) ??
      'none';

  static String _waiterLabel(Map<String, dynamic> r) {
    final code = (r['waiter_code'] as String?)?.trim() ?? '';
    final name = (r['waiter_name'] as String?)?.trim() ?? '';
    if (code.isEmpty && name.isEmpty) return 'No waiter';
    if (code.isEmpty) return name;
    if (name.isEmpty) return code;
    return '$code · $name';
  }
}
