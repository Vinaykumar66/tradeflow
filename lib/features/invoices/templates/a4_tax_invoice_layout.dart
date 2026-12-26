import 'dart:math';
import 'package:barcode/barcode.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:tradeflow/shared/models/eway_bill.dart';
import 'invoice_view.dart';
import 'print_utils.dart';
import 'template_config.dart';
import 'dart:typed_data';
import 'print_prefs.dart';

class _Col {
  final String label;
  final int flex;
  final String align;
  const _Col(this.label, this.flex, this.align);
}

class A4TaxInvoiceLayout {
  static const _cols = <String, _Col>{
    'sl': _Col('Sl\nNo.', 4, 'c'),
    'name': _Col('Description of Goods', 30, 'l'),
    'hsn': _Col('HSN/SAC', 10, 'l'),
    'gst_rate': _Col('GST\nRate', 6, 'r'),
    'qty': _Col('Quantity', 9, 'r'),
    'rate': _Col('Rate', 10, 'r'),
    'rate_incl': _Col('Rate\n(Incl. of Tax)', 10, 'r'),
    'per': _Col('per', 5, 'c'),
    'disc': _Col('Disc. %', 7, 'r'),
    'amount': _Col('Amount', 12, 'r'),
    'batch': _Col('Batch', 9, 'l'),
    'expiry': _Col('Expiry', 7, 'c'),
    'mrp': _Col('MRP', 9, 'r'),
  };

  static pw.BorderSide get _bs => pw.BorderSide(width: 0.6);
  static pw.Alignment _al(String a) => a == 'r'
      ? pw.Alignment.centerRight
      : a == 'c'
          ? pw.Alignment.center
          : pw.Alignment.centerLeft;

  static pw.Widget _t(String s,
          {double fs = 8, bool bold = false, bool italic = false}) =>
      pw.Text(s,
          style: pw.TextStyle(
              fontSize: fs,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal));

  static pw.Widget _cell(String s,
          {String a = 'l',
          bool bold = false,
          bool italic = false,
          double fs = 8}) =>
      pw.Container(
          alignment: _al(a),
          padding: pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          child: _t(s, fs: fs, bold: bold, italic: italic));

  static pw.Widget _box(pw.Widget child, {bool top = false}) => pw.Container(
      width: double.infinity,
      padding: pw.EdgeInsets.all(3),
      decoration: pw.BoxDecoration(
          border: pw.Border(
              left: _bs,
              right: _bs,
              bottom: _bs,
              top: top ? _bs : pw.BorderSide.none)), //top ? _bs : null)),
      child: child);

  static pw.Widget _gridCell(String label, String value) => pw.Padding(
      padding: pw.EdgeInsets.all(3),
      child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [_t(label, fs: 6.5), _t(value, bold: true)]));

  static List<pw.Widget> _party(String heading, String name, String addr,
          String state, String gstin) =>
      [
        _t(heading, fs: 7),
        _t(name, bold: true),
        if (addr.isNotEmpty) _t(addr),
        if (gstin.isNotEmpty) _t('GSTIN/UIN : $gstin'),
        if (state.isNotEmpty) _t('State Name : $state'),
      ];

  static pw.Document build(InvoiceView v, TemplateConfig cfg,
      {pw.MemoryImage? logo,
      EwayBill? eway,
      bool forceMulti = false,
      pw.Document? into,
      String copyLabel = ''}) {
    final inv = v.inv, biz = v.biz;
    String val(String k) => v.values[k] ?? '';
    String lbl(String k) => cfg.map('labels')[k] ?? kExtraFieldLabels[k] ?? k;
    final cols = [
      for (final c in cfg.strings('columns'))
        if (_cols.containsKey(c)) c
    ];
    final Map<int, pw.TableColumnWidth> widths = {
      for (var i = 0; i < cols.length; i++)
        i: pw.FlexColumnWidth(_cols[cols[i]]!.flex.toDouble())
    };
    final buyer = val('customer_name').isEmpty ? 'Cash' : val('customer_name');

    // ── header: seller and parties on the left, reference grid on the right ──
    final left =
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        if (logo != null && cfg.flag('show_logo')) ...[
          pw.Image(logo, width: 44, height: 44),
          pw.SizedBox(width: 6)
        ],
        pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
              _t(val('seller_name'), fs: 10, bold: true),
              for (final l in v.sellerAddressLines) _t(l),
              if (val('seller_gstin').isNotEmpty)
                _t('GSTIN/UIN: ${val('seller_gstin')}'),
              if (val('seller_state_line').isNotEmpty)
                _t('State Name : ${val('seller_state_line')}'),
              if (val('seller_phone').isNotEmpty)
                _t('Contact : ${val('seller_phone')}'),
              if (val('seller_email').isNotEmpty)
                _t('E-Mail : ${val('seller_email')}'),
              for (final e in v.extraIds) _t('${e.$1} : ${e.$2}'),
            ])),
      ]),
      pw.Divider(height: 6, thickness: 0.5, indent: 0),
      ..._party('Buyer (Bill to)', buyer, val('customer_address'),
          val('customer_state_line'), val('customer_gstin')),
      if (cfg.flag('show_place_of_supply') && val('place_of_supply').isNotEmpty)
        _t('Place of Supply : ${val('place_of_supply')}'),
      pw.Divider(height: 6, thickness: 0.5),
      if (cfg.flag('show_ship_to'))
        ..._party(
            'Consignee (Ship to)',
            val('ship_to_name').isNotEmpty ? val('ship_to_name') : buyer,
            val('ship_to_address'),
            val('customer_state_line'),
            ''),
    ]);

    final fields = cfg.strings('header_fields');

    final gridRows = <pw.TableRow>[
      pw.TableRow(children: [
        // [kept from before] _gridCell('Invoice No.', val('invoice_no')),
        // G-49: 'Order No.' on a sales order, 'Quotation No.' on a quotation …
        _gridCell(kDocNumberLabels[inv.documentType] ?? 'Invoice No.',
            val('invoice_no')),
        _gridCell('Dated', val('date'))
      ]),
      for (var i = 0; i + 1 < fields.length; i += 2)
        pw.TableRow(children: [
          _gridCell(lbl(fields[i]), val(fields[i])),
          _gridCell(lbl(fields[i + 1]), val(fields[i + 1])),
        ]),
    ];

// commented to add terms and condition in the header
    // final grid = pw.Container(
    //     decoration: pw.BoxDecoration(border: pw.Border(bottom: _bs)),
    //     child: pw.Column(children: [
    //       pw.Table(
    //           border:
    //               pw.TableBorder(horizontalInside: _bs, verticalInside: _bs),
    //           children: gridRows),
    //       // A leftover last field (Terms of Delivery) gets the whole width, like in Vin
    //       if (fields.length.isOdd)
    //         pw.Container(
    //             width: double.infinity,
    //             decoration: pw.BoxDecoration(border: pw.Border(top: _bs)),
    //             child: _gridCell(lbl(fields.last), val(fields.last))),
    //     ]));
// commented to add terms and condition in the header

    // Terms & conditions written in Printing & templates > Messages
    final termsInHeader =
        cfg.flag('terms_in_header') && v.blocksAt(kPositionTerms).isNotEmpty;

    final headerTerms = termsInHeader
        ? pw.Container(
            width: double.infinity,
            padding: pw.EdgeInsets.all(4),
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _t('Terms & Conditions', fs: 7),
                  for (final b in v.blocksAt(kPositionTerms))
                    pw.Padding(
                        padding: pw.EdgeInsets.only(top: 2),
                        child: pw.Text(b.text,
                            style: pw.TextStyle(
                                fontSize: 7.5,
                                fontWeight: b.bold
                                    ? pw.FontWeight.bold
                                    : pw.FontWeight.normal))),
                ]))
        : pw.SizedBox();

    final grid =
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border(bottom: _bs)),
          child: pw.Column(children: [
            pw.Table(
                border:
                    pw.TableBorder(horizontalInside: _bs, verticalInside: _bs),
                children: gridRows),
            // A leftover last field (Terms of Delivery) gets the whole width
            if (fields.length.isOdd)
              pw.Container(
                  width: double.infinity,
                  decoration: pw.BoxDecoration(border: pw.Border(top: _bs)),
                  child: _gridCell(lbl(fields.last), val(fields.last))),
          ])),
      headerTerms, // the terms and conditions go in the blank space below
    ]);

    // ONE box around the whole header. The right and bottom lines now always reach the end,
    // whether the left side or the grid is taller.
    final header = pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
        child:
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
              flex: 11,
              child: pw.Container(
                  constraints: pw.BoxConstraints(minHeight: 150),
                  padding: pw.EdgeInsets.all(3),
                  decoration: pw.BoxDecoration(
                      border: pw.Border(
                          right: _bs)), // the line between the two halves
                  child: left)),
          pw.Expanded(
              flex: 9,
              child: pw.Container(
                  decoration: pw.BoxDecoration(border: pw.Border(left: _bs)),
                  child: grid)),
        ]));
    // final gridRows = <pw.TableRow>[
    //   pw.TableRow(children: [_gridCell('Invoice No.', val('invoice_no')), _gridCell('Dated', val('date'))]),
    //   for (var i = 0; i + 1 < fields.length; i += 2)
    //     pw.TableRow(children: [
    //       _gridCell(lbl(fields[i]), val(fields[i])),
    //       _gridCell(lbl(fields[i + 1]), val(fields[i + 1])),
    //     ]),
    // ];

    // final grid = pw.Container(
    //   decoration: pw.BoxDecoration(border: pw.Border(bottom: _bs)),
    //   child: pw.Column(children: [
    //     pw.Table(
    //         border: pw.TableBorder(horizontalInside: _bs, verticalInside: _bs),
    //         children: gridRows),
    //     // A leftover last field (Terms of Delivery) gets the whole width, like in Vin
    //     if (fields.length.isOdd)
    //       pw.Container(
    //           width: double.infinity,
    //           decoration: pw.BoxDecoration(border: pw.Border(top: _bs)),
    //           child: _gridCell(lbl(fields.last), val(fields.last))),
    //   ]));

    // // ONE box around the whole header. The right and bottom lines now always reach the end,
    // // whether the left side or the grid is taller.
    // final header = pw.Container(
    //   decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
    //   child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
    //     pw.Expanded(flex: 11, child: pw.Container(
    //         constraints: pw.BoxConstraints(minHeight: 150),
    //         padding: pw.EdgeInsets.all(3),
    //         decoration: pw.BoxDecoration(border: pw.Border(right: _bs)),   // the line between the two halves
    //         child: left)),
    //     pw.Expanded(flex: 9, child: pw.Container(
    //         decoration: pw.BoxDecoration(border: pw.Border(left: _bs)),
    //         child: grid)),
    //   ]));

    // ── items table: lines first, then tax rows, then round-off ──
    final rateCol =
        cols.contains('per') ? 'per' : (cols.contains('disc') ? 'disc' : '');
    pw.TableRow extraRow(
            {String label = '',
            String rate = '',
            String amount = '',
            bool line = false}) =>
        pw.TableRow(
            decoration:
                line ? pw.BoxDecoration(border: pw.Border(top: _bs)) : null,
            children: [
              for (final c in cols)
                c == 'name'
                    ? _cell(label, a: 'r', bold: true, italic: true)
                    : c == rateCol
                        ? _cell(rate, a: 'c')
                        : c == 'amount'
                            ? _cell(amount, a: 'r', bold: true)
                            : _cell('')
            ]);
    // pw.TableRow dividerRow() => pw.TableRow(children: [
    //       for (var i = 0; i < cols.length; i++)
    //         pw.Divider(height: 6, thickness: 0.5),
    //     ]);
    pw.TableRow dividerRow() => pw.TableRow(children: [
          for (var i = 0; i < cols.length; i++)
            pw.Padding(
                padding: pw.EdgeInsets.symmetric(horizontal: 3),
                child: pw.Divider(height: 3, thickness: 0.2))
          // : pw.SizedBox(height: 6),
        ]);
    final rows = <pw.TableRow>[
      pw.TableRow(
          decoration: pw.BoxDecoration(border: pw.Border(bottom: _bs)),
          children: [
            for (final c in cols)
              _cell(_cols[c]!.label, a: 'c', bold: true, fs: 7.5)
          ]),
      for (final it in v.items)
        pw.TableRow(children: [
          for (final c in cols)
            _cell(it[c] ?? '',
                a: _cols[c]!.align, bold: c == 'name' || c == 'amount')
        ]),
    ];
    // if (cfg.str('amount_basis') == 'taxable')
    //   rows.add(extraRow(amount: v.m(v.taxable), line: true));

    rows.add(dividerRow()); // thin line under the last item
    if (cfg.str('amount_basis') == 'taxable') {
      rows.add(extraRow(
          label: 'Subtotal',
          amount: v.m(v.taxable))); // "Subtotal" in the description column
    }
    String tl(String k, double rate) =>
        (cfg.map('tax_labels')[k] ?? '').replaceAll('{R}', fmtRate(rate));
    for (final r in v.taxRows) {
      final half = r.rate / 2;
      if (r.cgst > 0)
        rows.add(extraRow(
            label: tl('cgst', half),
            rate: '${fmtRate(half)} %',
            amount: v.m(r.cgst)));
      if (r.sgst > 0)
        rows.add(extraRow(
            label: tl('sgst', half),
            rate: '${fmtRate(half)} %',
            amount: v.m(r.sgst)));
      if (r.ugst > 0)
        rows.add(extraRow(
            label: tl('ugst', half),
            rate: '${fmtRate(half)} %',
            amount: v.m(r.ugst)));
      if (r.igst > 0)
        rows.add(extraRow(
            label: tl('igst', r.rate),
            rate: '${fmtRate(r.rate)} %',
            amount: v.m(r.igst)));
      if (r.other > 0)
        rows.add(extraRow(
            label: tl('other', r.rate),
            rate: '${fmtRate(r.rate)} %',
            amount: v.m(r.other)));
    }
    // Optional tip (non-taxable), part of the grand total
    if (v.tip > 0) {
      rows.add(extraRow(label: 'Tip (non-taxable)', amount: v.m(v.tip)));
    }
    if (v.roundOff != 0) {
      rows.add(extraRow(
          label: cfg.str('round_off_label'),
          amount: Money.signed(v.roundOff, lakh: v.lakh)));
    }
    final itemsTable = pw.Table(
        columnWidths: widths,
        border: pw.TableBorder(
          left: _bs,
          right: _bs,
          top: _bs,
          verticalInside: _bs,
          // horizontalInside: pw.BorderSide.none
        ),
        children: rows);

    // vertical lines continue down to the total row (single-page mode only)
    final filler =
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < cols.length; i++)
        pw.Expanded(
            flex: _cols[cols[i]]!.flex,
            child: pw.Container(
                decoration: pw.BoxDecoration(
                    border: pw.Border(
                        left: i == 0 ? _bs : pw.BorderSide.none, right: _bs)))),
    ]);

    final totalRow = pw.Table(
        columnWidths: widths,
        border: pw.TableBorder(
            left: _bs, right: _bs, top: _bs, bottom: _bs, verticalInside: _bs),
        children: [
          pw.TableRow(children: [
            for (final c in cols)
              c == 'name'
                  ? _cell('Total', a: 'r', bold: true)
                  : (c == 'qty' && cfg.flag('show_total_qty'))
                      ? _cell(
                          '${v.qtyTotal.toStringAsFixed(cfg.integer('qty_decimals'))} Nos',
                          a: 'r',
                          bold: true)
                      : c == 'amount'
                          ? _cell(
                              '${cfg.str('currency_prefix')} ${v.m(v.grand)}',
                              a: 'r',
                              bold: true,
                              fs: 10)
                          : _cell('')
          ])
        ]);

    final words =
        _box(pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
            _t('Amount Chargeable (in words)', fs: 7),
            _t(v.words, bold: true, fs: 9)
          ])),
      _t('E. & O.E', fs: 7),
    ]));

    pw.Widget hsnBox() {
      final igst = v.hsnRows.any((r) => r.igst > 0);
      final head = [
        'HSN/SAC',
        'Taxable Value',
        if (igst) ...[
          'IGST Rate',
          'IGST Amount'
        ] else ...[
          'CGST Rate',
          'CGST Amount',
          'SGST/UTGST Rate',
          'SGST/UTGST Amount'
        ],
        'Total Tax Amount'
      ];
      List<String> line(HsnRow r) => [
            r.hsn,
            v.m(r.taxable),
            if (igst) ...[
              '${fmtRate(r.rate)}%',
              v.m(r.igst)
            ] else ...[
              '${fmtRate(r.rate / 2)}%',
              v.m(r.cgst),
              '${fmtRate(r.rate / 2)}%',
              v.m(r.sgst + r.ugst)
            ],
            v.m(r.tax)
          ];
      pw.TableRow tr(List<String> c, {bool bold = false}) =>
          pw.TableRow(children: [
            for (var i = 0; i < c.length; i++)
              _cell(c[i], a: i == 0 ? 'l' : 'r', bold: bold, fs: 7.5)
          ]);
      final totals = [
        'Total',
        v.m(v.hsnRows.fold(0, (s, r) => s + r.taxable)),
        if (igst) ...[
          '',
          v.m(v.hsnRows.fold(0, (s, r) => s + r.igst))
        ] else ...[
          '',
          v.m(v.hsnRows.fold(0, (s, r) => s + r.cgst)),
          '',
          v.m(v.hsnRows.fold(0, (s, r) => s + r.sgst + r.ugst))
        ],
        v.m(v.hsnRows.fold(0, (s, r) => s + r.tax))
      ];
      return _box(pw.Table(border: pw.TableBorder.all(width: 0.5), children: [
        tr(head, bold: true),
        for (final r in v.hsnRows) tr(line(r)),
        tr(totals, bold: true)
      ]));
    }

    final bank = <String>[
      if ((biz.bankName ?? '').isNotEmpty) 'Bank Name : ${biz.bankName}',
      if ((biz.bankAccountNo ?? '').isNotEmpty)
        'A/c No. : ${biz.bankAccountNo}',
      if ((biz.bankBranch ?? '').isNotEmpty || (biz.bankIfsc ?? '').isNotEmpty)
        'Branch & IFS Code : ${biz.bankBranch ?? ''} & ${biz.bankIfsc ?? ''}',
    ];
    final ack = inv.ackDate == null
        ? ''
        : '   Ack Date: ${fmtDate(inv.ackDate!, 'dd-MMM-yyyy')}';
    final ebn = eway == null
        ? ''
        : 'E-Way Bill No: ${eway.ebn ?? ''}'
            '${eway.validUntil == null ? '' : '   Valid until: ${fmtDate(eway.validUntil!, 'dd-MMM-yyyy')}'}';

    final bottom = _box(
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
              _t('Declaration', fs: 7),
              _t(cfg.str('declaration'), fs: 7.5)
            ])),
        pw.SizedBox(width: 8),
        pw.Expanded(
            child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
              if (v.upiData != null) ...[
                pw.BarcodeWidget(
                    barcode: Barcode.qrCode(),
                    data: v.upiData!,
                    width: 52,
                    height: 52),
                pw.SizedBox(width: 6)
              ],
              if (cfg.flag('show_bank_details') && bank.isNotEmpty)
                pw.Expanded(
                    child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                      _t("Company's Bank Details", fs: 7),
                      for (final l in bank) _t(l, fs: 7.5)
                    ])),
            ])),
      ]),
      pw.SizedBox(height: 6),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
            child: cfg.flag('show_seal_box')
                ? pw.Container(
                    height: 46,
                    padding: pw.EdgeInsets.all(3),
                    decoration:
                        pw.BoxDecoration(border: pw.Border.all(width: 0.5)),
                    child: _t("Customer's Seal and Signature", fs: 7))
                : pw.SizedBox()),
        pw.SizedBox(width: 8),
        pw.Expanded(
            child: pw.Container(
                height: 46,
                padding: pw.EdgeInsets.all(3),
                decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.5)),
                child: pw.Column(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _t('for ${val('seller_name')}', bold: true),
                      _t('Authorised Signatory', fs: 7)
                    ]))),
      ]),
      if (inv.irn != null) ...[
        pw.SizedBox(height: 4),
        pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _t('IRN: ${inv.irn}', fs: 7),
                    _t('Ack No: ${inv.ackNumber ?? ''}$ack', fs: 7)
                  ]),
              if (inv.signedQrCode != null)
                pw.BarcodeWidget(
                    barcode: Barcode.qrCode(),
                    data: inv.signedQrCode!,
                    width: 56,
                    height: 56),
            ]),
      ],
      if (ebn.isNotEmpty) _t(ebn, fs: 7),
    ]));

    final title = pw.Center(
        child:
            _t(v.title.isEmpty ? 'Tax Invoice' : v.title, fs: 11, bold: true));
    final taxWords = cfg.flag('show_tax_in_words')
        ? _box(_t('Tax Amount (in words) : ${v.taxWords}', fs: 8, bold: true))
        : pw.SizedBox();
    final hsn = (cfg.flag('show_hsn_summary') && v.hsnRows.isNotEmpty)
        ? hsnBox()
        : pw.SizedBox();
    final footer = cfg.str('footer').isEmpty
        ? pw.SizedBox()
        : pw.Center(child: _t(cfg.str('footer'), fs: 7.5));

    pw.Widget messages(String position, {bool boxed = false}) {
      final list = v.blocksAt(position);
      if (list.isEmpty) return pw.SizedBox();
      final content = pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (boxed) _t('Terms & conditions', fs: 7),
            for (final b in list)
              pw.Container(
                  alignment:
                      b.center ? pw.Alignment.center : pw.Alignment.centerLeft,
                  padding: pw.EdgeInsets.symmetric(vertical: 1),
                  child: pw.Text(b.text,
                      textAlign:
                          b.center ? pw.TextAlign.center : pw.TextAlign.left,
                      style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: b.bold
                              ? pw.FontWeight.bold
                              : pw.FontWeight.normal))),
          ]);
      return boxed
          ? _box(content)
          : pw.Padding(
              padding: pw.EdgeInsets.symmetric(vertical: 3), child: content);
    }

    // "Original for Recipient" and so on, in the top right corner of a copy
    final copyTag = copyLabel.isEmpty
        ? pw.SizedBox()
        : pw.Align(
            alignment: pw.Alignment.centerRight,
            child: _t(copyLabel, fs: 8, bold: true));

    final est = v.items.fold<int>(
            0, (s, it) => s + max(1, ((it['name'] ?? '').length / 36).ceil())) +
        v.taxRows.length * 2 +
        3;
    final multi = forceMulti || est > cfg.integer('single_page_max_lines');
    final doc =
        into ?? pw.Document(); // "into" lets several copies share one document
    if (!multi) {
      doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.all(18),
          build: (_) => pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    copyTag,
                    title,
                    header,
                    messages(kPositionTop),
                    itemsTable,
                    pw.Expanded(child: filler),
                    totalRow,
                    words,
                    hsn,
                    taxWords,
                    // messages(kPositionTerms, boxed: true),
                    (termsInHeader
                        ? pw.SizedBox()
                        : messages(kPositionTerms, boxed: true)),
                    bottom,
                    footer,
                    messages(kPositionFooter)
                  ])));
    } else {
      doc.addPage(pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.all(18),
          build: (_) => [
                copyTag,
                title,
                header,
                messages(kPositionTop),
                itemsTable,
                totalRow,
                words,
                hsn,
                taxWords,
                // messages(kPositionTerms, boxed: true),
                (termsInHeader
                    ? pw.SizedBox()
                    : messages(kPositionTerms, boxed: true)),
                bottom,
                footer,
                messages(kPositionFooter)
              ]));
    }
    return doc;
    //commented on 27.11.2026
    // final doc = pw.Document();
    // if (!multi) {
    //   doc.addPage(pw.Page(
    //       pageFormat: PdfPageFormat.a4,
    //       margin: pw.EdgeInsets.all(18),
    //       build: (_) => pw.Column(
    //               crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    //               children: [
    //                 title,
    //                 header,
    //                 itemsTable,
    //                 pw.Expanded(child: filler),
    //                 totalRow,
    //                 words,
    //                 hsn,
    //                 taxWords,
    //                 bottom,
    //                 footer
    //               ])));
    // } else {
    //   doc.addPage(pw.MultiPage(
    //       pageFormat: PdfPageFormat.a4,
    //       margin: pw.EdgeInsets.all(18),
    //       build: (_) => [
    //             title,
    //             header,
    //             itemsTable,
    //             totalRow,
    //             words,
    //             hsn,
    //             taxWords,
    //             bottom,
    //             footer
    //           ]));
    // }
    // return doc;
    //commented on 27.11.2026
  }

  static Future<Uint8List> buildPdf(InvoiceView v, TemplateConfig cfg,
      {pw.MemoryImage? logo, EwayBill? eway}) async {
    final labels =
        cfg.strings('copy_labels').where((l) => l.trim().isNotEmpty).toList();
    final copies = labels.isEmpty ? [''] : labels;

    Future<Uint8List> make({required bool forceMulti}) {
      final doc = pw.Document();
      for (final label in copies) {
        // every copy builds its own widgets, so nothing is shared between pages
        build(v, cfg,
            logo: logo,
            eway: eway,
            forceMulti: forceMulti,
            into: doc,
            copyLabel: label);
      }
      return doc.save();
    }

    try {
      return await make(forceMulti: false);
    } catch (_) {
      return await make(
          forceMulti:
              true); // too many lines for one page: let it flow over pages
    }
  }
}
