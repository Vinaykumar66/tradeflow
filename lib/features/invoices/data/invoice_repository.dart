import 'package:tradeflow/core/utils/fiscal_calendar.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/table_constants.dart';
import '../../../core/interfaces/i_invoice_repository.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/invoice_number_generator.dart';
import '../../../core/utils/document_numbering.dart';
import '../../../shared/models/invoice.dart';
import 'package:flutter/foundation.dart'; // debugPrint
import '../templates/template_repository.dart';

class InvoiceRepository implements IInvoiceRepository {
  final _uuid = const Uuid();
  @override
  Future<Invoice> createInvoice(Invoice inv, List<InvoiceItem> items) async {
    // ↓↓ [kept from before] numbering per type (tax invoice: businesses
    // counter; others: get_next_document_number) – replaced by Number Ranges
    // final int seq;
    // final String prefix;
    // const format = '{PREFIX}/{YEAR}/{SEQ:4}';
    //
    // if (inv.documentType == kDocTypeInvoice) {
    //   // Real tax invoices — existing counter, completely untouched.
    //   final seqResult = await supabase.rpc('get_next_invoice_number',
    //       params: {'p_business_id': inv.businessId});
    //   seq = (seqResult as int?) ?? 1;
    //
    //   final bizRow = await supabase
    //       .from(SupabaseTables.businesses)
    //       .select('invoice_prefix')
    //       .eq('id', inv.businessId)
    //       .single();
    //   prefix = (bizRow['invoice_prefix'] as String?) ?? 'INV';
    // } else {
    //   // Proforma / Estimate / Quotation — separate counter per type,
    //   // never touches the tax invoice sequence.
    //   prefix = switch (inv.documentType) {
    //     kDocTypeProforma => 'PRO',
    //     kDocTypeEstimate => 'EST',
    //     kDocTypeQuotation => 'QUO',
    //     kDocTypeCreditNote => 'CN',
    //     kDocTypeSalesOrder => 'SO', // Phase B: SO/2026/0001
    //     _ => 'DOC',
    //   };
    //   final seqResult = await supabase.rpc('get_next_document_number', params: {
    //     'p_business_id': inv.businessId,
    //     'p_document_type': inv.documentType,
    //     'p_default_prefix': prefix,
    //   });
    //   seq = (seqResult as int?) ?? 1;
    // }
    //
    // final documentNumber = InvoiceNumberGenerator.generate(
    //     format: format, prefix: prefix, sequence: seq);
    // ↑↑ [kept from before] end
    // R-40 / D-56: number from Admin → Number Ranges (prefix, format,
    // reset per fiscal year / calendar year / month / never). Tax invoices
    // continue from their current number (migration 20261221_…).
    final docType = DocNumberType.fromKey(inv.documentType);
    final ({String number, String periodKey}) numbered;
    // G-48: a DRAFT tax invoice / credit note takes a DRAFT number; the real
    // number is given by finalizeDraft() when it is saved as final
    final useDraftRange = inv.status == kStatusDraft &&
        kDraftNumberedTypes.contains(inv.documentType);
    if (useDraftRange) {
      final d = await DocumentNumbering.next(
          businessId: inv.businessId,
          type: DocNumberType.draft,
          date: inv.issueDate);
      numbered = (number: d.number, periodKey: kDraftPeriodKey);
    } else if (docType != null) {
      numbered = await DocumentNumbering.next(
          businessId: inv.businessId, type: docType, date: inv.issueDate);
    } else {
      // any other type (none today): the old counter, prefix DOC
      final seqResult = await supabase.rpc('get_next_document_number', params: {
        'p_business_id': inv.businessId,
        'p_document_type': inv.documentType,
        'p_default_prefix': 'DOC',
      });
      numbered = (
        number: InvoiceNumberGenerator.generate(
            format: '{PREFIX}/{YEAR}/{SEQ:4}',
            prefix: 'DOC',
            sequence: (seqResult as int?) ?? 1),
        periodKey: 'ALL'
      );
    }
    final documentNumber = numbered.number;
    DateTime? on;
    FiscalCalendar fiscal = FiscalCalendar.calendarYear;
    final d = on ?? DateTime.now();
    final id = _uuid.v4();

    // R-08: keep a copy of the designs in use today (A4, receipt, dot matrix
    // + messages) on the invoice. Reprints later look exactly the same, even
    // after the design is changed or another saved design is chosen.
    // Printing already reads this copy (TemplateRepository.resolve).
    // A problem here must never stop the sale: then it simply prints with
    // the current design, as before.
    Map<String, dynamic>? designCopy;
    try {
      designCopy = await TemplateRepository()
          .snapshot(inv.businessId, inv.documentType);
    } catch (e) {
      debugPrint('Design copy not saved (invoice still saved): $e');
    }

    final map = {
      'id': id,
      'business_id': inv.businessId,
      'customer_id': inv.customerId,
      'invoice_number': documentNumber,
      'document_type': inv.documentType,
      'status': inv.status,
      'issue_date': inv.issueDate.toIso8601String(),
      'due_date': inv.dueDate?.toIso8601String(),
      'subtotal': inv.subtotal,
      'discount_amount': inv.discountAmount,
      'tax_amount': inv.taxAmount,
      'total': inv.total,
      'currency_code': inv.currencyCode,
      'currency_symbol': inv.currencySymbol,
      'use_lakh_format': inv.useLakhFormat,
      'notes': inv.notes,
      'terms': inv.terms,
      'created_by': inv.createdBy,
      'cgst_total': inv.cgstTotal,
      'sgst_total': inv.sgstTotal,
      'igst_total': inv.igstTotal,
      'ugst_total': inv.ugstTotal,
      'customer_gstin': inv.customerGstin,
      'customer_name': inv.customerName,
      'place_of_supply': inv.placeOfSupply,
      'original_invoice_id': inv.originalInvoiceId,
      'original_invoice_number': inv.originalInvoiceNumber,
      'original_invoice_date': inv.originalInvoiceDate,
      'credit_reason': inv.creditReason,
      'restock_items': inv.restockItems,
      'extra_fields': inv.extraFields,
      'template_snapshot': designCopy, // R-08 (null = use current design)
      'period_key': numbered.periodKey, // numbering period (C-21 / G-35)
    };
    await supabase.from(SupabaseTables.invoices).insert(map);

    if (items.isNotEmpty) {
      final itemMaps = items
          .asMap()
          .entries
          .map((e) => e.value
              .copyWith(sortOrder: e.key)
              .toInsertMap(id, inv.businessId))
          .toList();
      await supabase.from(SupabaseTables.invoiceItems).insert(itemMaps);
    }
    // return inv.copyWith(id: id, invoiceNumber: documentNumber, items: items);
    return inv.copyWith(
        id: id,
        invoiceNumber: documentNumber,
        items: items,
        templateSnapshot: designCopy);
  }

  // Future<Invoice> createInvoice(Invoice inv, List<InvoiceItem> items) async {
  //   // 1. get next invoice number atomically from DB, to avoid duplicate invoices generated from diff sessions
  //   final seqResult = await supabase.rpc('get_next_invoice_number',
  //       params: {'p_business_id': inv.businessId});
  //   final seq = (seqResult as int?) ?? 1;

  //   //2. fetch format + prefix from businesses
  //   final bizRow = await supabase
  //       .from(SupabaseTables.businesses)
  //       .select('invoice_prefix, invoice_number_format')
  //       .eq('id', inv.businessId)
  //       .single();
  //   final format =
  //       (bizRow['invoice_number_format'] as String?) ?? '{PREFIX}/{YEAR}/SEQ:4';
  //   final prefix = (bizRow['invoice_prefix'] as String?) ?? 'INV';

  //   //3. generate formatted invoice number
  //   final invoiceNumber = InvoiceNumberGenerator.generate(
  //       format: format, prefix: prefix, sequence: seq);

  //   //4. Insert invoice row
  //   final id = _uuid.v4();
  //   final map = {
  //     'id': id,
  //     'business_id': inv.businessId,
  //     'customer_id': inv.customerId,
  //     'invoice_number': invoiceNumber,
  //     'status': inv.status,
  //     'issue_date': inv.issueDate.toIso8601String(),
  //     'due_date': inv.dueDate?.toIso8601String(),
  //     'subtotal': inv.subtotal,
  //     'discount_amount': inv.discountAmount,
  //     'tax_amount': inv.taxAmount,
  //     'total': inv.total,
  //     'currency_code': inv.currencyCode,
  //     'currency_symbol': inv.currencySymbol,
  //     'use_lakh_format': inv.useLakhFormat,
  //     'notes': inv.notes,
  //     'terms': inv.terms,
  //     'created_by': inv.createdBy,
  //   };
  //   await supabase.from(SupabaseTables.invoices).insert(map);

  //   //5. insert all line items
  //   if (items.isNotEmpty) {
  //     final itemMaps = items
  //         .asMap()
  //         .entries
  //         .map((e) => e.value
  //             .copyWith(sortOrder: e.key)
  //             .toInsertMap(id, inv.businessId))
  //         .toList();
  //     await supabase.from(SupabaseTables.invoiceItems).insert(itemMaps);
  //   }
  //   return inv.copyWith(id: id, invoiceNumber: invoiceNumber, items: items);
  // }

  @override
  Stream<List<Invoice>> streamInvoices(String businessId, {String? status}) {
    var q = supabase
        .from(SupabaseTables.invoices)
        .stream(primaryKey: ['id'])
        .eq('business_id', businessId)
        .order('created_at', ascending: false);
    return q.map((rows) {
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] var list = rows.map((r) => Invoice.fromJson(r)).toList();
      // ↑↑ [kept from before] end
      // [kept from before] var list = rows
      // [kept from before]     .map((r) => Invoice.fromJson(r))
      var list = rows
          // R-43: deleted documents are in the Deleted tab only
          .where((r) => r['deleted_at'] == null)
          .map((r) => Invoice.fromJson(r))
          // KOTs are kitchen orders, not bills: they live in Tables / KOT
          .where((i) => i.documentType != kDocTypeKot)
          .toList();
      if (status != null) list = list.where((i) => i.status == status).toList();
      return list;
    });
  }

  /// NEW (R-43): deleted invoices, quotations, credit notes … (not KOTs,
  /// not sales orders – those have their own screens). For the Deleted tab.
  Stream<List<Invoice>> streamDeletedInvoices(String businessId) {
    return supabase
        .from(SupabaseTables.invoices)
        .stream(primaryKey: ['id'])
        .eq('business_id', businessId)
        .order('created_at', ascending: false)
        .map((rows) => rows
            .where((r) => r['deleted_at'] != null)
            .map((r) => Invoice.fromJson(r))
            .where((i) =>
                i.documentType != kDocTypeKot &&
                i.documentType != kDocTypeSalesOrder)
            .toList());
  }

  /// NEW (R-43): move to Deleted. The database gives the stock back, takes
  /// the document out of the customer balance and gives a sales order its
  /// quantity back. It refuses converted documents, invoices with payments
  /// or credit notes, and sales orders that are invoiced or ordered.
  Future<void> softDelete(String invoiceId) async {
    final r = await supabase
        .from(SupabaseTables.invoices)
        .update({
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
          'deleted_by': supabase.auth.currentUser?.id,
        })
        .eq('id', invoiceId)
        .select('id');
    if (r.isEmpty) {
      throw Exception('Not deleted. You may not have permission.');
    }
  }

  /// NEW (R-43): back from Deleted (stock, balance, SO quantity re-applied)
  Future<void> restore(String invoiceId) async {
    await supabase.from(SupabaseTables.invoices).update({
      'deleted_at': null,
      'deleted_by': null,
    }).eq('id', invoiceId);
  }

  /// NEW: remove a DRAFT for good (the app asks first). The database
  /// removes the lines first, so the stock goes back.
  Future<void> deleteDraft(String invoiceId) => supabase
      .rpc('delete_draft_invoice', params: {'p_invoice_id': invoiceId});

  @override
  Future<void> updateStatus(String invoiceId, String status) async {
    await supabase.from(SupabaseTables.invoices).update({
      'status': status,
      'updated_at': DateTime.now().toIso8601String()
    }).eq('id', invoiceId);
  }

  @override
  Future<List<InvoiceItem>> getItems(String invoiceId) async {
    final rows = await supabase
        .from(SupabaseTables.invoiceItems)
        .select()
        .eq('invoice_id', invoiceId)
        .order('sort_order');
    return rows.map((r) => InvoiceItem.fromJson(r)).toList();
  }

  @override
  Future<void> cancelInvoice(String invoiceId) =>
      updateStatus(invoiceId, kStatusCancelled);

  @override
  Future<Invoice?> getInvoice(String businessId, String invoiceId) async {
    final row = await supabase
        .from(SupabaseTables.invoices)
        .select()
        .eq('business_id', businessId)
        .eq('id', invoiceId)
        .maybeSingle();
    if (row == null) return null;
    final inv = Invoice.fromJson(row);
    final items = await getItems(invoiceId);
    return inv.copyWith(items: items);
  }

  Future<void> updateInvoice(Invoice inv) async {
    await supabase.from(SupabaseTables.invoices).update({
      'status': inv.status,
      'due_date': inv.dueDate?.toIso8601String(),
      'subtotal': inv.subtotal,
      'discount_amount': inv.discountAmount,
      'tax_amount': inv.taxAmount,
      'total': inv.total,
      'notes': inv.notes,
      'terms': inv.terms,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', inv.id);
  }

  Future<Invoice> updateDraftInvoice(
      Invoice inv, List<InvoiceItem> items) async {
    // Safety check: only drafts may be edited
    final row = await supabase
        .from(SupabaseTables.invoices)
        .select('status')
        .eq('id', inv.id)
        .single();
    if (row['status'] != kStatusDraft) {
      throw Exception('Only draft documents can be edited.');
    }

    // 1. Update the invoice row (the number and doc type are NOT changed)
    await supabase.from(SupabaseTables.invoices).update({
      'customer_id': inv.customerId,
      'customer_name': inv.customerName,
      'customer_gstin': inv.customerGstin,
      'place_of_supply': inv.placeOfSupply,
      'issue_date': inv.issueDate.toIso8601String(),
      'due_date': inv.dueDate?.toIso8601String(),
      'subtotal': inv.subtotal,
      'tax_amount': inv.taxAmount,
      'total': inv.total,
      'cgst_total': inv.cgstTotal,
      'sgst_total': inv.sgstTotal,
      'igst_total': inv.igstTotal,
      'ugst_total': inv.ugstTotal,
      'notes': inv.notes,
      'extra_fields': inv.extraFields,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', inv.id);

    // 2. Replace the line items: delete the old ones, insert the new ones
    await supabase
        .from(SupabaseTables.invoiceItems)
        .delete()
        .eq('invoice_id', inv.id);
    if (items.isNotEmpty) {
      final itemMaps = items
          .asMap()
          .entries
          .map((e) => e.value
              .copyWith(sortOrder: e.key)
              .toInsertMap(inv.id, inv.businessId))
          .toList();
      await supabase.from(SupabaseTables.invoiceItems).insert(itemMaps);
    }
    return inv.copyWith(items: items);
  }

  /// G-48: a draft tax invoice / credit note becomes final – it gets the
  /// real number from its range (dated [inv].issueDate) and status 'sent'.
  /// Drafts made before the Draft range existed keep their number.
  Future<Invoice> finalizeDraft(Invoice inv) async {
    final row = await supabase
        .from(SupabaseTables.invoices)
        .select('status, document_type, invoice_number, period_key')
        .eq('id', inv.id)
        .single();
    if (row['status'] != kStatusDraft) {
      throw Exception('Only drafts can be saved as final.');
    }
    var number = row['invoice_number'] as String;
    var period = row['period_key'] as String?;
    if (period == kDraftPeriodKey) {
      final type = DocNumberType.fromKey(row['document_type'] as String)!;
      final real = await DocumentNumbering.next(
          businessId: inv.businessId, type: type, date: inv.issueDate);
      number = real.number;
      period = real.periodKey;
    }
    await supabase
        .from(SupabaseTables.invoices)
        .update({
          'invoice_number': number,
          'period_key': period,
          'status': kStatusSent,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', inv.id)
        .eq('status', kStatusDraft); // never twice
    return inv.copyWith(invoiceNumber: number, status: kStatusSent);
  }

  // ↓↓ [kept from before] the converted invoice was always a draft
  // @override
  // Future<Invoice> convertToInvoice(Invoice source) async { … status: kStatusDraft … }
  // ↑↑ [kept from before] end

  /// Quotation / proforma / estimate → tax invoice.
  /// [asDraft] true = a draft (DRAFT number, can still be edited);
  /// false = a final invoice with its real number straight away.
  @override
  Future<Invoice> convertToInvoice(Invoice source, {bool asDraft = true}) async {
    final full = await getInvoice(source.businessId, source.id);
    if (full == null) {
      throw Exception('Source document not found');
    }

    final newInvoice = full.copyWith(
      id: '',
      invoiceNumber: '',
      documentType: kDocTypeInvoice,
      // [kept from before] status: kStatusDraft,
      status: asDraft ? kStatusDraft : kStatusSent,
      convertedToInvoiceId: null,
    );

    final newItems =
        full.items.map((i) => i.copyWith(id: '', invoiceId: '')).toList();

    final created = await createInvoice(newInvoice, newItems);
    await supabase.from(SupabaseTables.invoices).update({
      'status': kStatusConverted,
      'converted_to_invoice_id': created.id,
    }).eq('id', source.id);
    return created;
  }

  @override
  Future<List<Invoice>> getInvoicesForPeriod(
      String businessId, DateTime start, DateTime end) async {
    final rows = await supabase
        .from(SupabaseTables.invoices)
        .select()
        .eq('business_id', businessId)
        .eq('document_type', kDocTypeInvoice)
        .neq('status', kStatusCancelled)
        .isFilter('deleted_at', null) // R-43
        .gte('issue_date', start.toIso8601String().split('T').first)
        .lte('issue_date', end.toIso8601String().split('T').first)
        .order('issue_date');
    final result = <Invoice>[];
    for (final row in rows) {
      final inv = Invoice.fromJson(row);
      final items = await getItems(inv.id);
      result.add(inv.copyWith(items: items));
      // result.add(Invoice.fromJson(row));
    }
    return result;
  }

  Future<Map<String, double>> getCreditedQuantities(String invoiceId) async {
    final notes = await supabase
        .from(SupabaseTables.invoices)
        .select('id')
        .eq('original_invoice_id', invoiceId)
        .eq('document_type', kDocTypeCreditNote)
        .neq('status', kStatusCancelled)
        .isFilter('deleted_at', null); // R-43
    if (notes.isEmpty) return {};

    final ids = notes.map((n) => n['id'] as String).toList();

    final rows = await supabase
        .from(SupabaseTables.invoiceItems)
        // FIX: column name typo ('original_ite_id') made this query fail
        // [kept from before] .select('original_ite_id, quantity')
        .select('original_item_id, quantity')
        .inFilter('invoice_id', ids);
    final credited = <String, double>{};
    for (final r in rows) {
      final key = r['original_item_id'] as String?;
      if (key == null) continue;
      credited[key] = (credited[key] ?? 0) + (r['quantity'] as num).toDouble();
    }
    return credited;
  }

  @override
  Future<List<Invoice>> getCreditNotesForPeriod(
      String businessId, DateTime start, DateTime end) async {
    final rows = await supabase
        .from(SupabaseTables.invoices)
        .select()
        .eq('business_id', businessId)
        .eq('document_type', kDocTypeCreditNote)
        .neq('status', kStatusCancelled)
        .isFilter('deleted_at', null) // R-43
        .gte('issue_date', start.toIso8601String().split('T').first)
        .lte('issue_date', end.toIso8601String().split('T').first)
        .order('issue_date');
    final result = <Invoice>[];
    for (final row in rows) {
      final inv = Invoice.fromJson(row);
      result.add(inv.copyWith(items: await getItems(inv.id)));
    }
    return result;
  }
}
