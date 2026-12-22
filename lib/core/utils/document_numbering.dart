// DOCUMENT NUMBERING (R-40, D-56)
// Every numbered document gets its number here:
//   tax invoice, credit note, quotation, proforma, estimate, sales order,
//   purchase order, goods / service receipt, purchase bill (our number).
// • Settings per business + document: document_number_ranges
//   (prefix, format, reset). No row = the defaults below.
// • Format tokens: {PREFIX} {FY} {FY_LONG} {YEAR} {MONTH} {SEQ:n}
//   (see InvoiceNumberGenerator)
// • Reset: fiscal_year / calendar_year / monthly / never. The period key is
//   decided here in Dart from businesses.fiscal_year_start_month (R-19);
//   the database only counts (next_document_number).
// • A number that already exists (e.g. after a format change) is skipped,
//   so a document never fails with a duplicate number.
// • Tax invoices and credit notes: max 16 characters (GST rule, G-08).

import '../supabase/supabase_client.dart';
import 'fiscal_calendar.dart';
import 'invoice_number_generator.dart';

/// The numbered documents, in the order shown in Number Ranges
enum DocNumberType {
  invoice('invoice', 'Tax invoice', 'INV', gst: true),
  creditNote('credit_note', 'Credit note', 'CN', gst: true),
  quotation('quotation', 'Quotation', 'QUO'),
  proforma('proforma', 'Proforma invoice', 'PRO'),
  estimate('estimate', 'Estimate', 'EST'),
  salesOrder('sales_order', 'Sales order', 'SO'),
  purchaseOrder('purchase_order', 'Purchase order', 'PO'),
  goodsReceipt('goods_receipt', 'Goods / service receipt', 'GRN'),
  purchaseBill('purchase_bill', 'Purchase bill (our number)', 'PB'),
  // G-48: drafts of tax invoices and credit notes get a number from here;
  // the real GST number is given only when the draft is saved as final,
  // so removing a draft never leaves a gap in the GST series
  draft('draft', 'Draft (tax invoice / credit note)', 'DRAFT');

  const DocNumberType(this.key, this.label, this.defaultPrefix,
      {this.gst = false});
  final String key; // = invoices.document_type for the invoice family
  final String label;
  final String defaultPrefix;
  final bool gst; // GST document: number max 16 characters

  static DocNumberType? fromKey(String k) {
    for (final t in values) {
      if (t.key == k) return t;
    }
    return null;
  }
}

const kGstNumberMaxLength = 16;

/// invoices.period_key of a document that still has a DRAFT number
/// (finalizeDraft() replaces it with the real number and period)
const kDraftPeriodKey = 'DRAFT';

/// Document types that use the Draft range while in draft (G-48)
const kDraftNumberedTypes = {'invoice', 'credit_note'};

/// Ready-made formats for the editor (the user can also type one)
const kDocNumberFormats = <String, String>{
  '{PREFIX}/{FY}/{SEQ:4}': 'Prefix / fiscal year / number',
  '{PREFIX}/{FY_LONG}/{SEQ:4}': 'Prefix / long fiscal year / number',
  '{PREFIX}/{YEAR}/{SEQ:4}': 'Prefix / calendar year / number',
  '{PREFIX}-{YEAR}{MONTH}-{SEQ:3}': 'Prefix - year month - number',
  '{PREFIX}{SEQ:5}': 'Prefix + number',
};

const kNumberingResets = <String, String>{
  'fiscal_year': 'Every fiscal year',
  'calendar_year': 'Every calendar year',
  'monthly': 'Every month',
  'never': 'Never (one running number)',
};

class DocNumberRange {
  final String businessId;
  final DocNumberType type;
  final String prefix;
  final String format;
  final String reset;
  final bool saved; // false = defaults, no row yet

  const DocNumberRange({
    required this.businessId,
    required this.type,
    required this.prefix,
    required this.format,
    required this.reset,
    this.saved = false,
  });

  factory DocNumberRange.defaults(String businessId, DocNumberType t) =>
      DocNumberRange(
          businessId: businessId,
          type: t,
          prefix: t.defaultPrefix,
          format: '{PREFIX}/{FY}/{SEQ:4}',
          reset: 'fiscal_year');

  factory DocNumberRange.fromMap(Map<String, dynamic> r, DocNumberType t) =>
      DocNumberRange(
          businessId: r['business_id'] as String,
          type: t,
          prefix: (r['prefix'] as String?) ?? t.defaultPrefix,
          format: (r['format'] as String?) ?? '{PREFIX}/{FY}/{SEQ:4}',
          reset: (r['reset'] as String?) ?? 'fiscal_year',
          saved: true);

  Map<String, dynamic> toMap() => {
        'business_id': businessId,
        'doc_type': type.key,
        'prefix': prefix.trim(),
        'format': format.trim(),
        'reset': reset,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

  DocNumberRange copyWith({String? prefix, String? format, String? reset}) =>
      DocNumberRange(
          businessId: businessId,
          type: type,
          prefix: prefix ?? this.prefix,
          format: format ?? this.format,
          reset: reset ?? this.reset,
          saved: saved);

  String periodKey(FiscalCalendar fc, DateTime d) =>
      fc.periodKey(NumberingReset.fromKey(reset), d);

  String build(FiscalCalendar fc, DateTime d, int seq) =>
      InvoiceNumberGenerator.generate(
          format: format, prefix: prefix, sequence: seq, date: d, fiscal: fc);

  /// Problem with these settings, or null when fine
  String? validate(FiscalCalendar fc) {
    if (!format.contains('{SEQ')) return 'The format needs {SEQ:4} (the number).';
    final sample = build(fc, DateTime.now(), 9999);
    if (type.gst && sample.length > kGstNumberMaxLength) {
      return 'GST documents allow at most $kGstNumberMaxLength characters; '
          '"$sample" has ${sample.length}. Shorten the prefix or format.';
    }
    return null;
  }
}

class DocumentNumbering {
  /// Fiscal year of the business (start month from Business settings)
  static Future<FiscalCalendar> fiscalOf(String businessId) async {
    final r = await supabase
        .from('businesses')
        .select('fiscal_year_start_month')
        .eq('id', businessId)
        .maybeSingle();
    final m = (r?['fiscal_year_start_month'] as num?)?.toInt() ?? 1;
    return FiscalCalendar(m < 1 || m > 12 ? 1 : m);
  }

  static Future<Map<DocNumberType, DocNumberRange>> ranges(
      String businessId) async {
    final rows = await supabase
        .from('document_number_ranges')
        .select()
        .eq('business_id', businessId);
    final out = <DocNumberType, DocNumberRange>{
      for (final t in DocNumberType.values) t: DocNumberRange.defaults(businessId, t)
    };
    for (final r in rows) {
      final t = DocNumberType.fromKey(r['doc_type'] as String? ?? '');
      if (t != null) out[t] = DocNumberRange.fromMap(r, t);
    }
    return out;
  }

  static Future<DocNumberRange> range(String businessId, DocNumberType t) async =>
      (await ranges(businessId))[t]!;

  static Future<void> saveRange(DocNumberRange r) async {
    await supabase
        .from('document_number_ranges')
        .upsert(r.toMap(), onConflict: 'business_id,doc_type');
  }

  /// Next number that would be given today (for the settings screen)
  static Future<int> peekNext(DocNumberRange r, FiscalCalendar fc) async {
    final row = await supabase
        .from('document_number_counters')
        .select('next_number')
        .eq('business_id', r.businessId)
        .eq('document_type', r.type.key)
        .eq('period_key', r.periodKey(fc, DateTime.now()))
        .maybeSingle();
    return (row?['next_number'] as num?)?.toInt() ?? 1;
  }

  /// Set the next number of the CURRENT period (e.g. to continue from an
  /// old system). The screen does not allow going below the current one.
  static Future<void> setNext(
      DocNumberRange r, FiscalCalendar fc, int next) async {
    await supabase.from('document_number_counters').upsert({
      'business_id': r.businessId,
      'document_type': r.type.key,
      'period_key': r.periodKey(fc, DateTime.now()),
      'prefix': r.prefix,
      'next_number': next,
    }, onConflict: 'business_id,document_type,period_key');
  }

  /// Give the next number for a document dated [date].
  /// Returns the number and the period key (stored on invoices.period_key).
  static Future<({String number, String periodKey})> next({
    required String businessId,
    required DocNumberType type,
    DateTime? date,
  }) async {
    final d = date ?? DateTime.now();
    final fc = await fiscalOf(businessId);
    final r = await range(businessId, type);
    final period = r.periodKey(fc, d);
    // a few tries: skip numbers that already exist
    for (var attempt = 0; attempt < 20; attempt++) {
      final seq = await supabase.rpc('next_document_number', params: {
        'p_business_id': businessId,
        'p_document_type': type.key,
        'p_period_key': period,
        'p_prefix': r.prefix,
      });
      final number = r.build(fc, d, (seq as num).toInt());
      if (!await _exists(businessId, type, number)) {
        return (number: number, periodKey: period);
      }
    }
    throw Exception('Could not find a free ${type.label} number. '
        'Check Admin → Number Ranges.');
  }

  static Future<bool> _exists(
      String businessId, DocNumberType type, String number) async {
    final List rows;
    switch (type) {
      case DocNumberType.purchaseOrder:
        rows = await supabase.from('purchase_orders').select('id')
            .eq('business_id', businessId).eq('po_number', number).limit(1);
      case DocNumberType.goodsReceipt:
        rows = await supabase.from('goods_receipts').select('id')
            .eq('business_id', businessId).eq('grn_number', number).limit(1);
      case DocNumberType.purchaseBill:
        rows = await supabase.from('purchase_bills').select('id')
            .eq('business_id', businessId).eq('doc_number', number).limit(1);
      case DocNumberType.draft:
        // a draft number may sit on a tax invoice or a credit note
        rows = await supabase.from('invoices').select('id')
            .eq('business_id', businessId)
            .inFilter('document_type', kDraftNumberedTypes.toList())
            .eq('invoice_number', number)
            .limit(1);
      default: // invoice family: unique per document type
        rows = await supabase.from('invoices').select('id')
            .eq('business_id', businessId)
            .eq('document_type', type.key)
            .eq('invoice_number', number)
            .limit(1);
    }
    return rows.isNotEmpty;
  }
}
