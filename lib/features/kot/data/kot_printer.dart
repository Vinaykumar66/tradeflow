// Kitchen copy of a KOT: no prices, big KOT number, table, waiter,
// items as "qty x name", kitchen note.
// Phone/tablet with Bluetooth: prints on the KITCHEN printer
// (Printing → Printer → Pair the kitchen printer; falls back to the billing
// printer). Web/desktop or no printer paired: opens the print dialog (PDF).

import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/utils/platform_capabilities.dart';
import '../../../shared/models/business.dart';
import '../../../shared/models/invoice.dart';
import '../../invoices/data/printers/thermal_invoice_printer.dart';
import '../../invoices/templates/line_doc.dart';
import '../../invoices/templates/line_render.dart';
import '../../invoices/templates/print_utils.dart';
import 'kot_repository.dart';

class KotPrinter {
  static const chars80 = 48;

  // The lines of the kitchen ticket
  static List<PrintLine> buildLines(Invoice kot, Business biz,
      {int chars = chars80}) {
    String center(String s) =>
        s.length >= chars ? s : ' ' * ((chars - s.length) ~/ 2) + s;
    String two(String l, String r) {
      final room = chars - r.length - 1;
      final left = l.length > room ? l.substring(0, room) : l.padRight(room);
      return '$left $r';
    }

    final rule = '-' * chars;
    final out = <PrintLine>[
      PrintLine(center(biz.name), bold: true),
      PrintLine(center('KOT ${KotRepository.shortNo(kot)}'),
          bold: true, big: true),
      PrintLine(rule),
      PrintLine(two('Table: ${kot.tableNo ?? '-'}',
          fmtDate(kot.createdAt ?? kot.issueDate, 'dd-MM-yy hh:mm a'))),
      if ((kot.waiterName ?? '').isNotEmpty)
        PrintLine('Waiter: ${[
          kot.waiterCode,
          kot.waiterName
        ].whereType<String>().where((s) => s.isNotEmpty).join(' - ')}'),
      PrintLine(rule),
      PrintLine(two('Item', 'Qty'), bold: true),
      PrintLine(rule),
    ];
    for (final it in kot.items) {
      final q = it.quantity == it.quantity.roundToDouble()
          ? it.quantity.toStringAsFixed(0)
          : it.quantity.toString();
      // long names wrap; the quantity stays on the first line
      final name = it.name;
      final room = chars - q.length - 1;
      var first = true;
      for (var i = 0; i < name.length; i += room) {
        final part = name.substring(i, (i + room).clamp(0, name.length));
        out.add(PrintLine(first ? two(part, q) : part, bold: true));
        first = false;
      }
    }
    out.add(PrintLine(rule));
    if ((kot.notes ?? '').isNotEmpty) {
      out.add(PrintLine('NOTE: ${kot.notes}', bold: true));
      out.add(PrintLine(rule));
    }
    out.add(PrintLine(center('${kot.items.length} items')));
    return out;
  }

  // 58 or 80 mm, chosen per business in Printing → Printer
  static int paperMm(Business biz) =>
      biz.printPrefs['kitchen_paper_mm'] == 58 ? 58 : 80;

  static Future<void> print(Invoice kot, Business biz) async {
    final mm = paperMm(biz);
    final chars = mm == 58 ? 32 : chars80;
    final prefs = await SharedPreferences.getInstance();
    final hasBluetooth = PlatformCapabilities.supportsThermalPrinter &&
        (prefs.getString(kPrefKeyKitchenPrinter) != null ||
            prefs.getString(kPrefKeyPairedPrinter) != null);

    if (hasBluetooth) {
      // final bytes = await escPosBytes(buildLines(kot, biz), 80);
      final bytes =
          await escPosBytes(buildLines(kot, biz, chars: chars), mm);
      await sendToBluetoothPrinter(bytes, kitchen: true);
      return;
    }
    // Web / desktop: roll paper (58 / 80 mm) through the normal print dialog
    final lines = buildLines(kot, biz, chars: chars);
    final page = PdfPageFormat(mm * PdfPageFormat.mm, double.infinity,
        marginAll: 3 * PdfPageFormat.mm);
    final doc = linesToPdf(lines, format: page, chars: chars);
    await Printing.layoutPdf(
        onLayout: (_) => doc.save(),
        name: 'KOT-${KotRepository.shortNo(kot)}');
  }
}
