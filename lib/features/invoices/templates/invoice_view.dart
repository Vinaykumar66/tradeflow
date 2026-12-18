import 'dart:math';
import 'package:tradeflow/core/interfaces/i_invoice_printer.dart';
import 'package:tradeflow/core/utils/upi_qr_builder.dart';
import 'package:tradeflow/shared/models/business.dart';
import 'package:tradeflow/shared/models/customer.dart';
import 'package:tradeflow/shared/models/invoice.dart';
import 'print_prefs.dart';
import 'print_utils.dart';
import 'template_config.dart';

class TaxRow {
  final double rate;
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] int cgst = 0, sgst = 0, igst = 0, ugst = 0, other = 0;
  // ↑↑ [kept from before] end
  // taxable = value before tax for this rate (used by the GST summary)
  int taxable = 0, cgst = 0, sgst = 0, igst = 0, ugst = 0, other = 0;
  TaxRow(this.rate);
}

class HsnRow {
  final String hsn;
  final double rate;
  int taxable = 0, cgst = 0, sgst = 0, igst = 0, ugst = 0, other = 0;
  HsnRow(this.hsn, this.rate);
  int get tax => cgst + sgst + igst + ugst + other;
}

class InvoiceView {
  late final Invoice inv;
  late final Business biz;
  late final Customer? cust;
  late final Map<String, String> values; // document-level values by key
  late final List<Map<String, String>>
      items; // one map of printable values per line
  late final List<TaxRow> taxRows;
  late final List<HsnRow> hsnRows;
  late final int taxable,
      exact,
      grand,
      roundOff,
      mrpValue,
      savings,
      tendered,
      change,
      tip, // optional non-taxable tip (paise), included in grand
      itemCount;
  late final double qtyTotal;
  late final String words, taxWords, title;
  late final bool lakh;
  late final String Function(int) m;
  late final List<String> sellerAddressLines;
  late final List<(String, String)> extraIds;
  late final String? upiData;
  late final List<RenderedBlock>
      blocks; // the business's messages that apply to this bill
  List<RenderedBlock> blocksAt(String position) =>
      blocks.where((b) => b.position == position).toList();

  InvoiceView._();

  static InvoiceView build(InvoicePrintJob job, TemplateConfig cfg) {
    final v = InvoiceView._();
    final inv = job.invoice, biz = job.business, cust = job.customer;
    String m(int p) => Money.plain(p, lakh: inv.useLakhFormat);
    v
      ..inv = inv
      ..biz = biz
      ..cust = cust
      ..m = m
      ..lakh = inv.useLakhFormat;

    final qd = cfg.integer('qty_decimals');
    final byTaxable = cfg.str('amount_basis') == 'taxable';
    final tax = <double, TaxRow>{};
    final hsn = <String, HsnRow>{};
    final items = <Map<String, String>>[];
    var qtyTotal = 0.0, mrpValue = 0, exact = 0, taxable = 0;

    // Printer settings → "Show bundle items on the bill" off: the Rs 0
    // item lines of a bundle are not printed (the bundle line is).
    final hideBundleItems = cfg.flag('hide_bundle_items');
    for (var i = 0; i < inv.items.length; i++) {
      final it = inv.items[i];
      if (hideBundleItems &&
          it.bundleProductId != null &&
          it.lineTotal == 0) {
        continue;
      }
      final tx = it.lineTotal - it.taxAmount;
      final rateIn = it.taxInclusive
          ? it.unitPrice
          : (it.unitPrice * (1 + it.taxRate / 100)).round();
      final rateEx = it.taxInclusive
          ? (it.unitPrice / (1 + it.taxRate / 100)).round()
          : it.unitPrice;
      final mrp = it.mrp ?? rateIn;
      final q = it.quantity.toStringAsFixed(qd);
      final other = max(
          0,
          it.taxAmount -
              it.cgstAmount -
              it.sgstAmount -
              it.igstAmount -
              it.ugstAmount);
      qtyTotal += it.quantity;
      mrpValue += (mrp * it.quantity).round();
      exact += it.lineTotal;
      taxable += tx;

      items.add({
        // 'sl': '${i + 1}',
        'sl': '${items.length + 1}', // counts printed lines only
        'name': it.name,
        'hsn': it.hsnSacCode ?? '',
        'per': it.unit,
        'unit': it.unit,
        'qty': cfg.flag('qty_with_unit') ? '$q ${it.unit}' : q,
        'rate': m(rateEx),
        'rate_incl': m(rateIn),
        'mrp': m(mrp),
        'disc':
            it.discountPct > 0 ? '${it.discountPct.toStringAsFixed(2)} %' : '',
        'gst_rate': '${fmtRate(it.taxRate)} %',
        'taxable': m(tx),
        'line_total': m(it.lineTotal),
        'amount': m(byTaxable ? tx : it.lineTotal),
        'cgst_amt': m(it.cgstAmount),
        'sgst_amt': m(it.sgstAmount + it.ugstAmount),
        'igst_amt': m(it.igstAmount),
        'cgst_rate': fmtRate(it.taxRate / 2),
        'sgst_rate': fmtRate(it.taxRate / 2),
        'igst_rate': fmtRate(it.taxRate),
        'batch': it.batchNo ?? '',
        'mfr': it.mfr ?? '',
        'schedule': it.drugSchedule ?? '',
        'expiry': it.expiryDate == null
            ? ''
            : fmtDate(it.expiryDate!, cfg.str('expiry_format')),
      });

      final tr = tax.putIfAbsent(it.taxRate, () => TaxRow(it.taxRate));
      tr.taxable += tx;
      tr.cgst += it.cgstAmount;
      tr.sgst += it.sgstAmount;
      tr.igst += it.igstAmount;
      tr.ugst += it.ugstAmount;
      tr.other += other;
      final hr = hsn.putIfAbsent('${it.hsnSacCode}|${it.taxRate}',
          () => HsnRow(it.hsnSacCode ?? '-', it.taxRate));
      hr.taxable += tx;
      hr.cgst += it.cgstAmount;
      hr.sgst += it.sgstAmount;
      hr.igst += it.igstAmount;
      hr.ugst += it.ugstAmount;
      hr.other += other;
    }

    final grand = inv.total;
    final tendered = (inv.extraFields['amount_tendered'] as num?)?.toInt() ?? 0;
    v
      ..items = items
      ..taxRows = tax.values.toList()
      ..hsnRows = hsn.values.toList()
      ..taxable = taxable
      ..exact = exact
      ..grand = grand
      ..roundOff = inv.roundOff
      ..tip = inv.tipAmount
      ..mrpValue = mrpValue
      ..savings = max(0, mrpValue - exact)
      ..tendered = tendered
      ..change = tendered > grand ? tendered - grand : 0
      ..itemCount = items.length
      ..qtyTotal = qtyTotal
      ..words = AmountInWords.inr(grand, prefix: cfg.str('words_prefix'))
      ..taxWords = AmountInWords.inr(
          tax.values.fold<int>(
              0, (s, r) => s + r.cgst + r.sgst + r.igst + r.ugst + r.other),
          prefix: cfg.str('words_prefix'))
      ..title = inv.documentType == kDocTypeInvoice
          ? cfg.str('title')
          : (kDocTitles[inv.documentType] ?? cfg.str('title'))
      ..upiData =
          cfg.flag('show_upi_qr') ? UpiQrBuilder.forInvoice(biz, inv) : null
      ..extraIds = [
        for (final e in biz.extraIds) ('${e['label']}', '${e['value']}')
      ]
      ..sellerAddressLines = [
        ...(biz.address ?? '').split('\n').where((s) => s.trim().isNotEmpty),
        [biz.city, biz.pincode].where((s) => (s ?? '').isNotEmpty).join(' - '),
      ].where((s) => s.isNotEmpty).toList();

    final vals = <String, String>{
      for (final e in inv.extraFields.entries)
        e.key: (e.key == 'amount_tendered' && e.value is num)
            ? m((e.value as num).toInt())
            : '${e.value ?? ''}',
    };
    void put(String k, String? s) {
      if ((s ?? '').isNotEmpty) vals.putIfAbsent(k, () => s!);
    }

    final df = cfg.str('date_format');
    if (inv.documentType == kDocTypeCreditNote &&
        inv.originalInvoiceNumber != null) {
      put(
          'reference_no',
          '${inv.originalInvoiceNumber}'
              '${inv.originalInvoiceDate == null ? '' : ' dt. ${fmtDate(inv.originalInvoiceDate!, df)}'}');
    }
    put('invoice_no', inv.invoiceNumber);
    put('mode_of_payment', vals['payment_mode']);
    put('date', fmtDate(inv.issueDate, df));
    put('datetime', fmtDate(inv.issueDate, cfg.str('datetime_format')));
    if (inv.dueDate != null) put('due_date', fmtDate(inv.dueDate!, df));
    put('seller_name', biz.name);
    put('seller_gstin', biz.gstin);
    put('seller_phone', biz.phone);
    put('seller_email', biz.email);
    put('seller_state_line', stateLine(biz.gstin, biz.state));
    put('customer_name', inv.customerName ?? cust?.name);
    put('customer_phone', cust?.phone);
    put('customer_gstin', inv.customerGstin ?? cust?.gstin);
    put('customer_address',
        cust?.address); // ADDRESS: rename if your model differs
    put(
        'customer_state_line',
        stateLine(inv.customerGstin ?? cust?.gstin,
            inv.placeOfSupply ?? cust?.state));
    put('place_of_supply', inv.placeOfSupply);
    // Hotel / restaurant bill: table, waiter and KOT numbers
    put('table_no', inv.tableNo);
    put(
        'waiter',
        [inv.waiterCode, inv.waiterName]
            .where((s) => (s ?? '').isNotEmpty)
            .join(' '));
    put('kot_refs', inv.kotRefs);
    final tw = [
      if ((inv.tableNo ?? '').isNotEmpty) 'Table: ${inv.tableNo}',
      if ((vals['waiter'] ?? '').isNotEmpty) 'Waiter: ${vals['waiter']}',
    ].join('   ');
    put('table_waiter', tw);
    if ((inv.kotRefs ?? '').isNotEmpty) put('kot_line', 'KOT: ${inv.kotRefs}');
    // ── More values for the receipt designer ($name$ in custom lines) ──
    final addr = v.sellerAddressLines;
    for (var i = 0; i < 4; i++) {
      put('address_${i + 1}', i < addr.length ? addr[i] : null);
    }
    put('address', addr.join(', '));
    put('city', biz.city);
    put('pincode', biz.pincode);
    put('state', biz.state);
    for (final e in v.extraIds) {
      // e.g. FSSAI → $fssai$, CIN No → $cin_no$
      final k = e.$1.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      if (k.isNotEmpty) put(k, e.$2);
    }
    put('doc_title', v.title.isEmpty ? 'TAX INVOICE' : v.title);
    put('time', fmtDate(inv.issueDate, 'hh:mm a'));
    put('cashier', vals['cashier']);
    put('subtotal', m(v.taxable));
    put('taxable', m(v.taxable));
    put('tax_total', m(inv.taxAmount));
    put('cgst_total', inv.cgstTotal > 0 ? m(inv.cgstTotal) : null);
    put('sgst_total', inv.sgstTotal > 0 ? m(inv.sgstTotal) : null);
    put('igst_total', inv.igstTotal > 0 ? m(inv.igstTotal) : null);
    put('round_off', v.roundOff != 0 ? m(v.roundOff) : null);
    put('tip', v.tip > 0 ? m(v.tip) : null);
    put('total', m(v.grand));
    put('paid', inv.amountPaid > 0 ? m(inv.amountPaid) : null);
    put('balance', inv.balanceDue > 0 ? m(inv.balanceDue) : null);
    put('amount_words', v.words);
    put('item_count', '${v.itemCount}');
    put('qty_total', v.qtyTotal.toStringAsFixed(cfg.integer('qty_decimals')));
    put('notes', inv.notes);

    final vars = {
      'customer_name': vals['customer_name'] ?? '',
      'invoice_no': inv.invoiceNumber,
      'business_name': biz.name,
      'date': fmtDate(inv.issueDate, df),
      'due_date': inv.dueDate == null ? '' : fmtDate(inv.dueDate!, df),
    };
    v.blocks = [
      for (final b in cfg.textBlocks())
        if (b.appliesTo(inv.documentType, inv.issueDate)) b.rendered(vars),
    ];
    v.values = vals;
    return v;
  }
}
