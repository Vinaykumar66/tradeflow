// Purchase Order print-out (A4 PDF) for "Release & share".
// Not an invoice printer, so R-04 does not apply (same as KotPrinter).
// Generated on demand, never stored (like R-23).
// The PDF font has no ₹ glyph (§9 "not built"), so amounts are printed
// without a symbol and the currency is named in the header.

import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../core/utils/currency_formatter.dart';
import '../domain/purchase_order_models.dart';
import 'purchase_order_repository.dart' show PoBundleItem; // D-62

/// First non-empty value among [keys] in a row (column names we have not
/// verified are read tolerantly, G-41)
String _pick(Map<String, dynamic>? row, List<String> keys) {
  if (row == null) return '';
  for (final k in keys) {
    final v = row[k];
    if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
  }
  return '';
}

class PoPdf {
  static Future<Uint8List> build({
    required PurchaseOrder po,
    required Map<String, dynamic>? business, // businesses row
    required Map<String, dynamic>? vendor, // vendors row
    bool lakh = true,
    // D-62: items inside bundle lines, printed when the PO screen's
    // "Show bundle items" switch is on
    Map<String, List<PoBundleItem>> bundleItems = const {},
    bool showBundleItems = false,
  }) async {
    String m(int p) => CurrencyFormatter.format(p, sym: '', lakh: lakh).trim();
    String d(DateTime? x) =>
        x == null ? '' : '${x.day.toString().padLeft(2, '0')}/${x.month.toString().padLeft(2, '0')}/${x.year}';
    String q(double v) =>
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

    final bizName = _pick(business, ['name']);
    final bizAddr = _pick(business, ['address', 'address_line1', 'full_address']);
    final bizState = _pick(business, ['state']);
    final bizGst = _pick(business, ['gstin', 'tax_id', 'gst_number']);
    final venName = po.vendorName ?? _pick(vendor, ['name']);
    // [kept from before] final venAddr = _pick(vendor, ['address', 'address_line1', 'full_address']);
    // 2026-12-26: street, then "City - PIN", then State
    final venAddr = [
      _pick(vendor, ['address', 'address_line1', 'full_address']),
      [_pick(vendor, ['city']), _pick(vendor, ['pincode'])]
          .where((s) => s.isNotEmpty)
          .join(' - '),
      _pick(vendor, ['state']).isNotEmpty
          ? _pick(vendor, ['state'])
          : (po.vendorState ?? ''),
    ].where((s) => s.isNotEmpty).join('\n');
    final venGst = _pick(vendor, ['gstin', 'gst_number', 'gst_no', 'tax_id']);
    final venPhone = _pick(vendor, ['phone']);
    final currency = _pick(business, ['currency_code']).isEmpty
        ? 'INR'
        : _pick(business, ['currency_code']);

    final doc = pw.Document();
    const small = pw.TextStyle(fontSize: 8);
    final bold = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);

    pw.Widget cell(String t, {bool right = false, pw.TextStyle? style}) =>
        pw.Padding(
            padding: const pw.EdgeInsets.all(3),
            child: pw.Text(t,
                style: style ?? small,
                textAlign: right ? pw.TextAlign.right : pw.TextAlign.left));

    pw.Widget totalRow(String l, int v, {bool strong = false}) => pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.SizedBox(
                  width: 140,
                  child: pw.Text(l, style: strong ? bold : small)),
              pw.SizedBox(
                  width: 80,
                  child: pw.Text(m(v),
                      style: strong ? bold : small,
                      textAlign: pw.TextAlign.right)),
            ]);

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => [
        // ── title ──
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
              child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                pw.Text(bizName,
                    style: pw.TextStyle(
                        fontSize: 14, fontWeight: pw.FontWeight.bold)),
                if (bizAddr.isNotEmpty) pw.Text(bizAddr, style: small),
                if (bizState.isNotEmpty) pw.Text(bizState, style: small),
                if (bizGst.isNotEmpty) pw.Text('GSTIN: $bizGst', style: small),
              ])),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('PURCHASE ORDER',
                style: pw.TextStyle(
                    fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.Text('No: ${po.poNumber}', style: bold),
            pw.Text('Date: ${d(po.poDate)}', style: small),
            if (po.deliveryDate != null)
              pw.Text('Deliver by: ${d(po.deliveryDate)}', style: small),
            if ((po.reference ?? '').isNotEmpty)
              pw.Text('Ref: ${po.reference}', style: small),
            if (po.status == kPoDraft)
              pw.Text('DRAFT – not released',
                  style: pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.red,
                      fontWeight: pw.FontWeight.bold)),
          ]),
        ]),
        pw.SizedBox(height: 12),
        // ── vendor / ship to ──
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
              child: pw.Container(
                  padding: const pw.EdgeInsets.all(6),
                  decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.5)),
                  child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Vendor', style: bold),
                        pw.Text(venName, style: small),
                        if (venAddr.isNotEmpty) pw.Text(venAddr, style: small),
                        if ((po.vendorState ?? '').isNotEmpty)
                          pw.Text(po.vendorState!, style: small),
                        if (venGst.isNotEmpty)
                          pw.Text('GSTIN: $venGst', style: small),
                        if (venPhone.isNotEmpty)
                          pw.Text('Phone: $venPhone', style: small),
                      ]))),
          pw.SizedBox(width: 8),
          pw.Expanded(
              child: pw.Container(
                  padding: const pw.EdgeInsets.all(6),
                  decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.5)),
                  child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Ship to', style: bold),
                        pw.Text(
                            (po.shipTo ?? '').isEmpty
                                ? '$bizName\n$bizAddr'
                                : po.shipTo!,
                            style: small),
                        if ((po.paymentTerms ?? '').isNotEmpty) ...[
                          pw.SizedBox(height: 4),
                          pw.Text('Payment terms: ${po.paymentTerms}',
                              style: small),
                        ],
                      ]))),
        ]),
        // header text for the vendor (switch "Print header text")
        if (po.printHeaderText && (po.headerText ?? '').trim().isNotEmpty) ...[
          pw.SizedBox(height: 10),
          pw.Text(po.headerText!.trim(), style: pw.TextStyle(fontSize: 9)),
        ],
        pw.SizedBox(height: 12),
        pw.Text('Amounts in $currency', style: small),
        pw.SizedBox(height: 4),
        // ── lines ──
        pw.Table(
          border: pw.TableBorder.all(width: 0.5),
          columnWidths: const {
            0: pw.FixedColumnWidth(22),
            1: pw.FlexColumnWidth(4),
            2: pw.FixedColumnWidth(50),
            3: pw.FixedColumnWidth(40),
            4: pw.FixedColumnWidth(55),
            5: pw.FixedColumnWidth(32),
            6: pw.FixedColumnWidth(32),
            7: pw.FixedColumnWidth(65),
          },
          children: [
            pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  cell('#', style: bold),
                  cell('Item', style: bold),
                  cell('HSN/SAC', style: bold),
                  cell('Qty', style: bold, right: true),
                  cell('Rate', style: bold, right: true),
                  cell('Disc%', style: bold, right: true),
                  cell('GST%', style: bold, right: true),
                  cell('Amount', style: bold, right: true),
                ]),
            for (var i = 0; i < po.lines.length; i++)
              pw.TableRow(children: [
                cell('${i + 1}'),
                cell([
                  po.lines[i].name,
                  // item text only when "Print item text" is on
                  if (po.lines[i].printItemText &&
                      (po.lines[i].description ?? '').isNotEmpty)
                    po.lines[i].description!,
                  if (po.lines[i].deliveryDate != null)
                    'Deliver by ${d(po.lines[i].deliveryDate)}',
                  // D-62: the bundle's items (qty × ordered bundles)
                  if (showBundleItems &&
                      bundleItems[po.lines[i].productId] != null) ...[
                    'Bundle contains:',
                    for (final b in bundleItems[po.lines[i].productId]!)
                      '  • ${b.name}  ${q(b.qty * po.lines[i].quantity)} ${b.unit}'
                          '${b.isFree ? '  (free)' : ''}',
                  ],
                ].join('\n')),
                cell(po.lines[i].hsnSacCode ?? ''),
                cell('${q(po.lines[i].quantity)} ${po.lines[i].unit}',
                    right: true),
                cell(m(po.lines[i].unitPrice), right: true),
                cell(q(po.lines[i].discountPct), right: true),
                cell(q(po.lines[i].taxRate), right: true),
                cell(m(po.lines[i].taxable), right: true),
              ]),
            for (final c in po.costs)
              pw.TableRow(children: [
                cell(''),
                cell(c.name),
                cell(''),
                cell(''),
                cell(''),
                cell(''),
                cell(q(c.taxRate), right: true),
                cell(m(c.amount), right: true),
              ]),
          ],
        ),
        // GST split by rate: CGST + SGST (same state) or IGST (other state)
        ..._gstSummary(po, m, q, cell, bold),
        pw.SizedBox(height: 8),
        totalRow('Items (taxable)', po.subtotal),
        if (po.costsTotal != 0) totalRow('Other charges', po.costsTotal),
        if (po.cgstTotal != 0) totalRow('CGST', po.cgstTotal),
        if (po.sgstTotal != 0) totalRow('SGST', po.sgstTotal),
        if (po.ugstTotal != 0) totalRow('UGST', po.ugstTotal),
        if (po.igstTotal != 0) totalRow('IGST', po.igstTotal),
        pw.Divider(thickness: 0.5),
        totalRow('Total', po.total, strong: true),
        pw.SizedBox(height: 16),
        if ((po.terms ?? '').isNotEmpty) ...[
          pw.Text('Terms', style: bold),
          pw.Text(po.terms!, style: small),
          pw.SizedBox(height: 8),
        ],
        // ↓↓ [kept from before] notes were printed; they are internal now
        // if ((po.notes ?? '').isNotEmpty) ...[
        //   pw.Text('Notes', style: bold),
        //   pw.Text(po.notes!, style: small),
        // ],
        // ↑↑ [kept from before] end
        pw.SizedBox(height: 30),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
          pw.Text('For $bizName\n\n\nAuthorised signatory', style: small),
        ]),
      ],
    ));
    return doc.save();
  }

  /// GST summary table: one row per GST rate with the taxable value and the
  /// split. Same state as the business → CGST + SGST (UGST in a Union
  /// Territory); other state → IGST. Columns without any amount are left out.
  static List<pw.Widget> _gstSummary(
    PurchaseOrder po,
    String Function(int) m,
    String Function(double) q,
    pw.Widget Function(String, {bool right, pw.TextStyle? style}) cell,
    pw.TextStyle bold,
  ) {
    // rate → [taxable, cgst, sgst, ugst, igst]
    final byRate = <double, List<int>>{};
    void add(double rate, int taxable, int c, int s, int u, int i) {
      final r = byRate.putIfAbsent(rate, () => [0, 0, 0, 0, 0]);
      r[0] += taxable;
      r[1] += c;
      r[2] += s;
      r[3] += u;
      r[4] += i;
    }

    for (final l in po.lines) {
      add(l.taxRate, l.taxable, l.cgst, l.sgst, l.ugst, l.igst);
    }
    for (final c in po.costs) {
      add(c.taxRate, c.amount, c.cgst, c.sgst, c.ugst, c.igst);
    }
    final totals = [0, 0, 0, 0, 0];
    for (final r in byRate.values) {
      for (var k = 0; k < 5; k++) {
        totals[k] += r[k];
      }
    }
    if (totals[1] + totals[2] + totals[3] + totals[4] == 0) return const [];
    final showC = totals[1] != 0, showS = totals[2] != 0;
    final showU = totals[3] != 0, showI = totals[4] != 0;
    final rates = byRate.keys.toList()..sort();
    final note = showI && !(showC || showS || showU)
        ? 'Interstate supply (vendor in another state): IGST'
        : (showI
            ? 'GST split as per each line'
            : 'Intrastate supply (vendor in the same state): '
                'CGST + ${showU ? 'UGST' : 'SGST'}');

    List<pw.Widget> row(String rate, List<int> v, {bool strong = false}) {
      final st = strong ? bold : null;
      return [
        cell(rate, style: st),
        cell(m(v[0]), right: true, style: st),
        if (showC) cell(m(v[1]), right: true, style: st),
        if (showS) cell(m(v[2]), right: true, style: st),
        if (showU) cell(m(v[3]), right: true, style: st),
        if (showI) cell(m(v[4]), right: true, style: st),
        cell(m(v[1] + v[2] + v[3] + v[4]), right: true, style: st),
      ];
    }

    return [
      pw.SizedBox(height: 8),
      pw.Text('GST summary – $note', style: bold),
      pw.SizedBox(height: 2),
      pw.Table(border: pw.TableBorder.all(width: 0.5), children: [
        pw.TableRow(
            decoration: const pw.BoxDecoration(color: PdfColors.grey200),
            children: [
              cell('GST rate', style: bold),
              cell('Taxable', right: true, style: bold),
              if (showC) cell('CGST', right: true, style: bold),
              if (showS) cell('SGST', right: true, style: bold),
              if (showU) cell('UGST', right: true, style: bold),
              if (showI) cell('IGST', right: true, style: bold),
              cell('Total GST', right: true, style: bold),
            ]),
        for (final r in rates)
          pw.TableRow(children: row('${q(r)}%', byRate[r]!)),
        pw.TableRow(children: row('Total', totals, strong: true)),
      ]),
    ];
  }

  /// Share sheet (WhatsApp, email, save …) on every platform
  static Future<void> share(Uint8List bytes, String poNumber) =>
      Printing.sharePdf(
          bytes: bytes, filename: '${poNumber.replaceAll('/', '-')}.pdf');
}
