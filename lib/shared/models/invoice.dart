import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:tradeflow/core/utils/currency_formatter.dart';
import '../../core/utils/gst_split_calculator.dart';
part 'invoice.freezed.dart';
part 'invoice.g.dart';

//Invoice status values

const kStatusDraft = 'draft';
const kStatusSent = 'sent';
const kStatusPaid = 'paid';
const kStatusPartial = 'partial';
const kStatusCancelled = 'cancelled';
const kDocTypeInvoice = 'invoice';
const kDocTypeProforma = 'proforma';
const kDocTypeEstimate = 'estimate';
const kDocTypeQuotation = 'quotation';
const kStatusConverted = 'converted';
const kDocTypeCreditNote = 'credit_note';
const kStatusIssued = 'issued';
// KOT (kitchen order ticket): a waiter's order for a table. Not a tax
// document; turned into a tax invoice at billing (one or more KOTs → one bill).
const kDocTypeKot = 'kot';
const kStatusOpen = 'open'; // KOT waiting to be billed
// Sales order (Phase B, D-47): customer's order, no stock, no GST report.
// Turned into one or more tax invoices; each invoice line points back to
// the SO line with soItemId. Status: open → 'partial' → converted.
const kDocTypeSalesOrder = 'sales_order';

@freezed
abstract class Invoice with _$Invoice {
  const factory Invoice({
    required String id,
    @JsonKey(name: 'business_id') required String businessId,
    @JsonKey(name: 'customer_id') String? customerId,
    @JsonKey(name: 'invoice_number') required String invoiceNumber,
    @JsonKey(name: 'document_type')
    @Default(kDocTypeInvoice)
    String documentType,
    @Default('draft') String status,
    @JsonKey(name: 'issue_date') required DateTime issueDate,
    @JsonKey(name: 'due_date') DateTime? dueDate,
    // Amounts in smallest currency unit
    @JsonKey(name: 'subtotal') @Default(0) int subtotal,
    @JsonKey(name: 'discount_amount') @Default(0) int discountAmount,
    @JsonKey(name: 'tax_amount') @Default(0) int taxAmount,
    @JsonKey(name: 'cgst_total') @Default(0) int cgstTotal,
    @JsonKey(name: 'sgst_total') @Default(0) int sgstTotal,
    @JsonKey(name: 'igst_total') @Default(0) int igstTotal,
    @JsonKey(name: 'ugst_total') @Default(0) int ugstTotal,
    @JsonKey(name: 'total') @Default(0) int total,
    @JsonKey(name: 'amount_paid') @Default(0) int amountPaid,
    // Currency snapshot at time of invoice creation
    @JsonKey(name: 'currency_code') @Default('INR') String currencyCode,
    @JsonKey(name: 'currency_symbol') @Default('Rs.') String currencySymbol,
    @JsonKey(name: 'use_lakh_format') @Default(true) bool useLakhFormat,
    String? notes,
    String? terms,
    @JsonKey(name: 'created_by') String? createdBy,
    @JsonKey(name: 'created_at') DateTime? createdAt,
    @JsonKey(name: 'updated_at') DateTime? updatedAt,
    @JsonKey(name: 'converted_to_invoice_id') String? convertedToInvoiceId,
    // Populated by join — not stored in invoices table
    @JsonKey(includeFromJson: false, includeToJson: false)
    @JsonKey(name: 'customer_gstin')
    String? customerGstin,
    @JsonKey(name: 'customer_name') String? customerName,
    @JsonKey(name: 'place_of_supply') String? placeOfSupply,
    @JsonKey(name: 'original_invoice_id') String? originalInvoiceId,
    @JsonKey(name: 'original_invoice_number') String? originalInvoiceNumber,
    @JsonKey(name: 'original_invoice_date') DateTime? originalInvoiceDate,
    @JsonKey(name: 'credit_reason') String? creditReason,
    @JsonKey(name: 'restock_items') bool? restockItems,
    @JsonKey(name: 'einvoice_status')
    @Default('not_generated')
    String einvoiceStatus,
    @JsonKey(name: 'irn') String? irn,
    @JsonKey(name: 'ack_number') String? ackNumber,
    @JsonKey(name: 'ack_date') DateTime? ackDate,
    @JsonKey(name: 'signed_qr_code') String? signedQrCode,
    @JsonKey(name: 'round_off') @Default(0) int roundOff,
    @JsonKey(name: 'extra_fields')
    @Default(<String, dynamic>{})
    Map<String, dynamic> extraFields,
    @JsonKey(name: 'template_snapshot') Map<String, dynamic>? templateSnapshot,
    // ── Hotel / restaurant (KOT) ─────────────────────────────────────
    @JsonKey(name: 'table_id') String? tableId,
    @JsonKey(name: 'table_no') String? tableNo, // snapshot, e.g. T5
    @JsonKey(name: 'waiter_uid') String? waiterUid,
    @JsonKey(name: 'waiter_code') String? waiterCode, // snapshot, e.g. W01
    @JsonKey(name: 'waiter_name') String? waiterName, // snapshot
    @JsonKey(name: 'kot_refs') String? kotRefs, // on the bill: "KOT-12, KOT-15"
    // Optional tip in paise: part of the amount payable, NOT taxable
    @JsonKey(name: 'tip_amount') @Default(0) int tipAmount,
    @Default([]) List<InvoiceItem> items,
  }) = _Invoice;
  factory Invoice.fromJson(Map<String, dynamic> json) =>
      _$InvoiceFromJson(json);
}

@freezed
abstract class InvoiceItem with _$InvoiceItem {
  const factory InvoiceItem({
    required String id,
    @JsonKey(name: 'invoice_id') required String invoiceId,
    @JsonKey(name: 'business_id') required String businessId,
    @JsonKey(name: 'product_id') String? productId,
    required String name,
    String? description,
    @Default(1.0) double quantity,
    @Default('pcs') String unit,
    @JsonKey(name: 'unit_price') @Default(0) int unitPrice,
    @JsonKey(name: 'mrp') @Default(0) int mrp,
    @JsonKey(name: 'discount_pct') @Default(0.0) double discountPct,
    @JsonKey(name: 'tax_rate') @Default(0.0) double taxRate,
    @JsonKey(name: 'tax_inclusive') @Default(false) bool taxInclusive,
    @JsonKey(name: 'tax_amount') @Default(0) int taxAmount,
    @JsonKey(name: 'line_total') @Default(0) int lineTotal,
    @JsonKey(name: 'sort_order') @Default(0) int sortOrder,
    @JsonKey(name: 'batch_no') String? batchNo,
    @JsonKey(name: 'mfr') String? mfr,
    @JsonKey(name: 'drug_schedule') String? drugSchedule,
    @JsonKey(name: 'expiry_date') DateTime? expiryDate,
    // @JsonKey(name: 'round_off') @Default(0) int roundOff,
    // @JsonKey(name: 'extra_fields')
    // @Default(<String, dynamic>{})
    // Map<String, dynamic> extraFields,
    // @JsonKey(name: 'template_snapshot') Map<String, dynamic>? templateSnapshot,
//GST calc, tax amount
    @JsonKey(name: 'cgst_amount') @Default(0) int cgstAmount,
    @JsonKey(name: 'sgst_amount') @Default(0) int sgstAmount,
    @JsonKey(name: 'igst_amount') @Default(0) int igstAmount,
    @JsonKey(name: 'ugst_amount') @Default(0) int ugstAmount,

//GST calc tax total
    @JsonKey(name: 'cgst_total') @Default(0) int cgstTotal,
    @JsonKey(name: 'sgst_total') @Default(0) int sgstTotal,
    @JsonKey(name: 'igst_total') @Default(0) int igstTotal,
    @JsonKey(name: 'ugst_total') @Default(0) int ugstTotal,
    @JsonKey(name: 'hsn_sac_code') String? hsnSacCode,
    @JsonKey(name: 'commodity_code') String? commodityCode,
    @JsonKey(name: 'original_item_id') String? originalItemId,
    // Line came from a bundle / combo (for grouping on screen and print)
    @JsonKey(name: 'bundle_product_id') String? bundleProductId,
    @JsonKey(name: 'bundle_name') String? bundleName,
    // Invoice line made from a sales order line (Phase B)
    @JsonKey(name: 'so_item_id') String? soItemId,
  }) = _InvoiceItem;
  factory InvoiceItem.fromJson(Map<String, dynamic> json) =>
      _$InvoiceItemFromJson(json);
}

extension InvoiceX on Invoice {
  static Invoice fromMap(Map<String, dynamic> m) => Invoice.fromJson(m);
  int get balanceDue => total - amountPaid;
  bool get isOverdue =>
      dueDate != null &&
      dueDate!.isBefore(DateTime.now()) &&
      status != kStatusPaid &&
      status != kStatusCancelled;
  String fmt(int amount) => CurrencyFormatter.format(amount,
      sym: currencySymbol, lakh: useLakhFormat);
  String get formattedTotal => fmt(total);
  String get formattedBalanceDue => fmt(balanceDue);
  String get formattedAmountPaid => fmt(amountPaid);
  String get formattedSubtotal => fmt(subtotal);
  String get formattedTax => fmt(taxAmount);
  String get formattedDiscount => fmt(discountAmount);
}

extension InvoiceItemX on InvoiceItem {
  static InvoiceItem fromMap(Map<String, dynamic> m) => InvoiceItem.fromJson(m);

  InvoiceItem recalculate({String? sellerState, String? buyerState}) {
    final gross = (unitPrice * quantity).round();
    final discAmt = (gross * discountPct / 100).round();
    final afterDisc = gross - discAmt;
    final int tax;
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] // if (taxInclusive) {
    // [kept from before] if (discAmt > 0) {
    // [kept from before] // tax = (afterDisc - (afterDisc * 100 / (100 + taxRate)).round());
    // [kept from before] tax = ((afterDisc * taxRate) / 100).round();
    // ↑↑ [kept from before] end
    if (taxInclusive) {
      // Price already CONTAINS the tax (e.g. menu price Rs 185 at 5%).
      // Taxable value = price x 100 / (100 + rate) -> 176.19
      // Tax           = price - taxable value      -> 8.81
      final taxable = (afterDisc * 100 / (100 + taxRate)).round();
      tax = afterDisc - taxable;
    } else {
      // Tax is ADDED on top of the price.
      tax = (afterDisc * taxRate / 100).round();
    }
    final total = taxInclusive ? afterDisc : afterDisc + tax;

    // Split stays all-zero whenever sellerState/buyerState are not
    //passed - exactly the non-Indian business case.
    final split = GstSplitCalculator.split(
        sellerState: sellerState, buyerState: buyerState, totalTaxPaise: tax);

    return copyWith(
        taxAmount: tax,
        lineTotal: total,
        cgstAmount: split.cgst,
        sgstAmount: split.sgst,
        igstAmount: split.igst,
        ugstAmount: split.ugst);
  }

//commented to add GST split calculations
  // InvoiceItem recalculate() {
  //   final gross = (unitPrice * quantity).round();
  //   final discAmt = (gross * discountPct / 100).round();
  //   final afterDisc = gross - discAmt;
  //   final int tax;
  //   if (taxInclusive) {
  //     //Tax already inside unit price - extract it
  //     tax = (afterDisc - (afterDisc * 100 / (100 + taxRate)).round());
  //   } else {
  //     //Tax on top of price
  //     tax = (afterDisc * taxRate / 100).round();
  //   }
  //   final total = taxInclusive ? afterDisc : afterDisc + tax;
  //   return copyWith(taxAmount: tax, lineTotal: total);
  // }
//commented to add GST split calculations

  Map<String, dynamic> toInsertMap(String invoiceId, String bizId) => {
        'invoice_id': invoiceId,
        'business_id': bizId,
        'product_id': productId,
        'name': name,
        'description': description,
        'quantity': quantity,
        'unit': unit,
        'unit_price': unitPrice,
        'mrp': mrp,
        'discount_pct': discountPct,
        'tax_rate': taxRate,
        'tax_inclusive': taxInclusive,
        'tax_amount': taxAmount,
        'line_total': lineTotal,
        'sort_order': sortOrder,
        'batch_no': batchNo,
        'mfr': mfr,
        'drug_schedule': drugSchedule,
        'expiry_date': expiryDate,
        'hsn_sac_code': hsnSacCode,
        'commodity_code': commodityCode,
        'cgst_amount': cgstAmount,
        'sgst_amount': sgstAmount,
        'igst_amount': igstAmount,
        'ugst_amount': ugstAmount,
        'original_item_id': originalItemId,
        'bundle_product_id': bundleProductId,
        'bundle_name': bundleName,
        'so_item_id': soItemId, // Phase B: link to the sales order line
        // 'round_off': roundOff,
        // 'extra_fields': extraFields,
        // 'template_snapshot': templateSnapshot,
      };
}
