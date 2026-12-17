// KOT (kitchen order ticket) data access.
//
// A KOT is an `invoices` row with document_type = 'kot':
//   • status 'open'      → waiting to be billed
//   • status 'converted' → billed; converted_to_invoice_id = the tax invoice
//   • status 'cancelled' → cancelled before billing
// KOTs never carry a customer and never move stock (the stock trigger only
// acts on 'invoice' and 'credit_note'). Reports ignore them (R-06).
//
// Billing: one or more open KOTs of a table → ONE tax invoice. The KOTs are
// kept and linked forward (R-10), never deleted.

import 'package:tradeflow/core/utils/fiscal_calendar.dart';
import '../../../core/constants/table_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/business.dart';
import '../../../shared/models/invoice.dart';
import '../../admin/data/restaurant_table_repository.dart';
import '../../invoices/data/invoice_repository.dart';

// Who took the order
class KotWaiter {
  final String uid;
  final String? code; // e.g. W01
  final String name;
  const KotWaiter({required this.uid, this.code, required this.name});

  String get label => [if ((code ?? '').isNotEmpty) code!, name].join(' – ');

  factory KotWaiter.fromMemberRow(Map<String, dynamic> r) => KotWaiter(
        uid: r['uid'] as String,
        code: r['staff_code'] as String?,
        name: ((r['name'] as String?)?.trim().isNotEmpty ?? false)
            ? (r['name'] as String).trim()
            : (r['email'] as String? ?? ''),
      );
}

class KotException implements Exception {
  final String message;
  KotException(this.message);
  @override
  String toString() => message;
}

class KotRepository {
  // ── Numbering ──────────────────────────────────────────────────────────
  // Period decided in Dart (R-19); the database only counts.
  static String kotPeriodKey(Business biz, DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    switch (biz.kotNumberingReset) {
      case 'daily':
        return 'D:${d.year}-${two(d.month)}-${two(d.day)}';
      case 'never':
        return 'ALL';
      default:
        return FiscalCalendar(biz.fiscalYearStartMonth)
            .periodKey(NumberingReset.fromKey(biz.kotNumberingReset), d);
    }
  }

  // Stored number must be unique per business, so it carries the period:
  // daily → KOT/261217/12. The short number (12) is kept in extra_fields.
  static String _storedNumber(String periodKey, int seq) {
    final tag = periodKey
        .replaceAll(RegExp(r'^[A-Z]+:'), '')
        .replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
    return periodKey == 'ALL' ? 'KOT/$seq' : 'KOT/$tag/$seq';
  }

  // Short number shown to people: "12"
  static String shortNo(Invoice kot) =>
      '${kot.extraFields['kot_no'] ?? kot.invoiceNumber}';

  // ── Waiter of the logged-in user (login mode) ─────────────────────────
  Future<KotWaiter?> waiterForUser(String businessId, String uid) async {
    final row = await supabase
        .from(SupabaseTables.businessMembers)
        .select('uid, name, email, staff_code')
        .eq('business_id', businessId)
        .eq('uid', uid)
        .maybeSingle();
    return row == null ? null : KotWaiter.fromMemberRow(row);
  }

  // Active members for the waiter dropdown (dropdown mode)
  Future<List<KotWaiter>> activeWaiters(String businessId) async {
    final rows = await supabase
        .from(SupabaseTables.businessMembers)
        .select('uid, name, email, staff_code, is_active')
        .eq('business_id', businessId)
        .eq('is_active', true);
    final list = rows.map(KotWaiter.fromMemberRow).toList();
    // Members with a code first, then by code / name
    list.sort((a, b) {
      final ac = a.code ?? '~', bc = b.code ?? '~';
      final c = ac.compareTo(bc);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  // ── Create ─────────────────────────────────────────────────────────────
  Future<Invoice> createKot({
    required Business biz,
    required RestaurantTable table,
    required KotWaiter waiter,
    required List<InvoiceItem> items,
    required String createdBy,
    String? kitchenNote,
  }) async {
    if (items.isEmpty) throw KotException('Add at least one item.');

    // Walk-in: buyer state = business state → CGST + SGST (G-09)
    final lines = [
      for (final it in items)
        it.recalculate(sellerState: biz.state, buyerState: biz.state)
    ];
    final total = lines.fold<int>(0, (s, i) => s + i.lineTotal);
    final tax = lines.fold<int>(0, (s, i) => s + i.taxAmount);

    final now = DateTime.now();
    final period = kotPeriodKey(biz, now);
    final seqResult = await supabase.rpc('next_document_number', params: {
      'p_business_id': biz.id,
      'p_document_type': kDocTypeKot,
      'p_period_key': period,
      'p_prefix': 'KOT',
    });
    final seq = (seqResult as num?)?.toInt() ?? 1;

    final row = await supabase
        .from(SupabaseTables.invoices)
        .insert({
          'business_id': biz.id,
          'customer_id': null, // never a customer on a KOT
          'invoice_number': _storedNumber(period, seq),
          'document_type': kDocTypeKot,
          'status': kStatusOpen,
          'issue_date': now.toIso8601String(),
          'subtotal': total - tax,
          'tax_amount': tax,
          'total': total,
          'cgst_total': lines.fold<int>(0, (s, i) => s + i.cgstAmount),
          'sgst_total': lines.fold<int>(0, (s, i) => s + i.sgstAmount),
          'igst_total': lines.fold<int>(0, (s, i) => s + i.igstAmount),
          'ugst_total': lines.fold<int>(0, (s, i) => s + i.ugstAmount),
          'currency_code': biz.currencyCode,
          'currency_symbol': biz.currencySymbol,
          'use_lakh_format': biz.useLakhFormat,
          'place_of_supply': biz.state,
          'period_key': period,
          'notes': (kitchenNote ?? '').trim().isEmpty ? null : kitchenNote!.trim(),
          'created_by': createdBy,
          'table_id': table.id,
          'table_no': table.tableNo,
          'waiter_uid': waiter.uid,
          'waiter_code': waiter.code,
          'waiter_name': waiter.name,
          'extra_fields': {'kot_no': seq},
        })
        .select()
        .single();

    final kotId = row['id'] as String;
    await supabase.from(SupabaseTables.invoiceItems).insert([
      for (var i = 0; i < lines.length; i++)
        lines[i].copyWith(sortOrder: i).toInsertMap(kotId, biz.id),
    ]);
    return Invoice.fromJson(row).copyWith(items: lines);
  }

  // ── Read ───────────────────────────────────────────────────────────────
  // Live list of open KOTs (header rows only) for the running-tables screen
  Stream<List<Invoice>> streamOpenKots(String businessId) => supabase
      .from(SupabaseTables.invoices)
      .stream(primaryKey: ['id'])
      .eq('business_id', businessId)
      .order('created_at')
      .map((rows) => rows
          .where((r) =>
              r['document_type'] == kDocTypeKot && r['status'] == kStatusOpen)
          .map(Invoice.fromJson)
          .toList());

  // Ids of the open KOTs on one table (read straight from the database)
  Future<List<String>> openKotIdsForTable(
      String businessId, String tableId) async {
    final rows = await supabase
        .from(SupabaseTables.invoices)
        .select('id')
        .eq('business_id', businessId)
        .eq('document_type', kDocTypeKot)
        .eq('status', kStatusOpen)
        .eq('table_id', tableId);
    return [for (final r in rows) r['id'] as String];
  }

  // Full KOTs with their items (for a table's detail and for billing)
  Future<List<Invoice>> getKotsWithItems(List<String> kotIds) async {
    if (kotIds.isEmpty) return const [];
    final heads = await supabase
        .from(SupabaseTables.invoices)
        .select()
        .inFilter('id', kotIds)
        .order('created_at');
    final items = await supabase
        .from(SupabaseTables.invoiceItems)
        .select()
        .inFilter('invoice_id', kotIds)
        .order('sort_order');
    return [
      for (final h in heads)
        Invoice.fromJson(h).copyWith(items: [
          for (final it in items)
            if (it['invoice_id'] == h['id']) InvoiceItem.fromJson(it)
        ])
    ];
  }

  // ── Cancel ─────────────────────────────────────────────────────────────
  Future<void> cancelKot(String kotId) => supabase
      .from(SupabaseTables.invoices)
      .update({'status': kStatusCancelled}).eq('id', kotId);

  // ── Bill: KOTs → one tax invoice ───────────────────────────────────────
  // Same item at the same price/tax across KOTs is merged into one line.
  // tipPaise is added to the amount payable but is not taxed.
  Future<Invoice> convertToBill({
    required Business biz,
    required List<Invoice> kots, // with items (getKotsWithItems)
    required int tipPaise,
    required String createdBy,
  }) async {
    final open = kots.where((k) => k.status == kStatusOpen).toList();
    if (open.isEmpty) throw KotException('These KOTs are already billed.');

    // Merge lines
    final merged = <String, InvoiceItem>{};
    for (final k in open) {
      for (final it in k.items) {
        final key = [
          it.productId ?? it.name,
          it.unitPrice,
          it.taxRate,
          it.taxInclusive,
          it.discountPct
        ].join('|');
        final prev = merged[key];
        merged[key] = prev == null
            ? it.copyWith(id: '', invoiceId: '')
            : prev.copyWith(quantity: prev.quantity + it.quantity);
      }
    }
    final lines = [
      for (final it in merged.values)
        it.recalculate(sellerState: biz.state, buyerState: biz.state)
    ];
    final itemsTotal = lines.fold<int>(0, (s, i) => s + i.lineTotal);
    final tax = lines.fold<int>(0, (s, i) => s + i.taxAmount);
    final first = open.first;
    final kotRefs = open.map(shortNo).join(', ');

    // Tax invoice through the normal invoice numbering
    final created = await InvoiceRepository().createInvoice(
      Invoice(
        id: '',
        businessId: biz.id,
        invoiceNumber: '',
        documentType: kDocTypeInvoice,
        status: kStatusDraft,
        issueDate: DateTime.now(),
        subtotal: itemsTotal - tax,
        taxAmount: tax,
        total: itemsTotal + tipPaise, // tip is payable but NOT taxable
        cgstTotal: lines.fold<int>(0, (s, i) => s + i.cgstAmount),
        sgstTotal: lines.fold<int>(0, (s, i) => s + i.sgstAmount),
        igstTotal: lines.fold<int>(0, (s, i) => s + i.igstAmount),
        ugstTotal: lines.fold<int>(0, (s, i) => s + i.ugstAmount),
        currencyCode: biz.currencyCode,
        currencySymbol: biz.currencySymbol,
        useLakhFormat: biz.useLakhFormat,
        placeOfSupply: biz.state,
        createdBy: createdBy,
      ),
      lines,
    );

    // Restaurant fields are not in createInvoice's insert map: add them now
    final extra = {
      'table_id': first.tableId,
      'table_no': first.tableNo,
      'waiter_uid': first.waiterUid,
      'waiter_code': first.waiterCode,
      'waiter_name': first.waiterName,
      'kot_refs': kotRefs,
      'tip_amount': tipPaise,
    };
    await supabase
        .from(SupabaseTables.invoices)
        .update(extra)
        .eq('id', created.id);

    // Link every KOT forward to the bill (R-10)
    await supabase
        .from(SupabaseTables.invoices)
        .update({
          'status': kStatusConverted,
          'converted_to_invoice_id': created.id,
        })
        .inFilter('id', open.map((k) => k.id).toList());

    return created.copyWith(
      tableId: first.tableId,
      tableNo: first.tableNo,
      waiterUid: first.waiterUid,
      waiterCode: first.waiterCode,
      waiterName: first.waiterName,
      kotRefs: kotRefs,
      tipAmount: tipPaise,
    );
  }
}
