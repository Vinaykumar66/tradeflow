import 'package:barcode/barcode.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart' hide Barcode;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'line_doc.dart';

// ESC/POS bytes for a Bluetooth thermal printer. 80mm is 48 characters, 58mm is 32.
Future<List<int>> escPosBytes(List<PrintLine> lines, int paperMm) async {
  final g = Generator(paperMm == 58 ? PaperSize.mm58 : PaperSize.mm80,
      await CapabilityProfile.load());
  var b = <int>[];
  String ascii(String s) =>
      s.replaceAll('₹', 'Rs.').replaceAll(RegExp(r'[^\x00-\x7F]'), '?');
  for (final l in lines) {
    if (l.qr != null) {
      b += g.qrcode(l.qr!);
      if (l.text.isNotEmpty)
        b += g.text(ascii(l.text),
            styles: const PosStyles(align: PosAlign.center));
      b += g.feed(1); // a little space after every QR
      continue;
    }
    b += g.text(ascii(l.text),
        styles: PosStyles(
            bold: l.bold,
            height: l.big ? PosTextSize.size2 : PosTextSize.size1,
            width: l.big ? PosTextSize.size2 : PosTextSize.size1));
  }
  b += g.feed(2);
  b += g.cut();
  return b;
}

// Monospace PDF for the 80mm roll on desktop (single tall page) and for dot matrix (multi-page).
pw.Document linesToPdf(List<PrintLine> lines,
    {required PdfPageFormat format,
    required int chars,
    int leftPad = 0,
    bool multi = false,
    pw.MemoryImage? logo}) {
  final fs = format.availableWidth /
      ((chars + leftPad) * 0.6); // Courier is 0.6 em wide
  final pad = ' ' * leftPad;
  final widgets = <pw.Widget>[
    if (logo != null) pw.Center(child: pw.Image(logo, height: 40)),
    for (final l in lines)
      if (l.qr != null)
        // ↓↓ [kept from before] old code, replaced below – safe to delete later
        // [kept from before] pw.Center(
        // [kept from before] child: pw.BarcodeWidget(
        // [kept from before] barcode: Barcode.qrCode(), data: l.qr!, width: 80, height: 80))
        // ↑↑ [kept from before] end
        // ↓↓ [kept from before] QR without its caption and without space
        // pw.Center(
        //     child: pw.BarcodeWidget(
        //         barcode: Barcode.qrCode(), data: l.qr!, width: 80, height: 80))
        // ↑↑ [kept from before] end
        // QR + its caption, with space above and below (size s/m/l)
        pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Column(children: [
              pw.Center(
                  child: pw.BarcodeWidget(
                      barcode: Barcode.qrCode(),
                      data: l.qr!,
                      width: l.qrSize == 's' ? 56 : l.qrSize == 'l' ? 110 : 80,
                      height:
                          l.qrSize == 's' ? 56 : l.qrSize == 'l' ? 110 : 80)),
              if (l.text.isNotEmpty)
                pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: pw.Text(l.text,
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                            font: pw.Font.courier(), fontSize: fs))),
            ]))
      else
        pw.Text(l.text.isEmpty ? ' ' : pad + l.text,
            style: pw.TextStyle(
                font: l.bold ? pw.Font.courierBold() : pw.Font.courier(),
                fontSize: l.big ? fs * 2 : fs)),
  ];
  final doc = pw.Document();
  if (multi) {
    doc.addPage(pw.MultiPage(pageFormat: format, build: (_) => widgets));
  } else {
    doc.addPage(pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: widgets)));
  }
  return doc;
}
