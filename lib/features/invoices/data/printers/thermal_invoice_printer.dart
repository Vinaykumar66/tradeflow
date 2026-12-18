// ↓↓ [kept from before] old code, replaced below – safe to delete later
// [kept from before] import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
// ↑↑ [kept from before] end
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ↓↓ [kept from before] old code, replaced below – safe to delete later
// [kept from before] import 'package:tradeflow/shared/models/invoice.dart';
// ↑↑ [kept from before] end
import '../../../../core/interfaces/i_invoice_printer.dart';
// ↓↓ [kept from before] old code, replaced below – safe to delete later
// [kept from before] import '../../../../core/utils/upi_qr_builder.dart';
// ↑↑ [kept from before] end
import '../../templates/invoice_view.dart';
import '../../templates/line_doc.dart';
import '../../templates/line_render.dart';
import '../../templates/template_repository.dart';

// ↓↓ [kept from before] old code, replaced below – safe to delete later
// [kept from before] const _kPrefKeyPairedPrinter = 'thermal_printer_mac_address';
// ↑↑ [kept from before] end
// Paired printers are stored on THIS device only (not in Supabase)
const kPrefKeyPairedPrinter = 'thermal_printer_mac_address'; // billing counter
const kPrefKeyKitchenPrinter = 'kitchen_printer_mac_address'; // KOT printer

/// Sends ESC/POS bytes to a paired Bluetooth printer.
/// [kitchen] = use the kitchen printer (falls back to the billing printer).
Future<void> sendToBluetoothPrinter(List<int> bytes,
    {bool kitchen = false}) async {
  final prefs = await SharedPreferences.getInstance();
  final mac = (kitchen ? prefs.getString(kPrefKeyKitchenPrinter) : null) ??
      prefs.getString(kPrefKeyPairedPrinter);
  if (mac == null) {
    throw Exception(
        'No thermal printer paired. Open Printing → Printer → Pair first.');
  }
  // Only one printer can be connected at a time: drop the old connection
  // when switching between the billing and kitchen printer.
  if (await PrintBluetoothThermal.connectionStatus) {
    await PrintBluetoothThermal.disconnect;
  }
  final connected = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
  if (!connected) {
    throw Exception('Could not connect to the paired thermal printer.');
  }
  await PrintBluetoothThermal.writeBytes(bytes);
}

class ThermalInvoicePrinter implements IInvoicePrinter {
  @override
  String get formatKey => kPrintFormatThermal;
  @override
  String get displayName => 'Thermal Receipt';
  @override
  String get iconAssetHint => 'receipt_log_outlined';

  // Prints with the business's receipt design (Printing → Design /
  // Receipt designer): custom lines, separators, GST summary, QR, 58/80 mm.
  @override
  Future<void> print(InvoicePrintJob job) async {
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] final prefs = await SharedPreferences.getInstance();
    // [kept from before] final mac = prefs.getString(_kPrefKeyPairedPrinter);
    // [kept from before] if (mac == null) {
    // [kept from before] throw Exception(
    // [kept from before] 'No thermal printer paired. Open Thermal Printer settings first.');
    // [kept from before] }

    // [kept from before] final connected =
    // [kept from before] await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    // [kept from before] if (!connected) {
    // [kept from before] throw Exception('Could not connect to the paired thrmal printer.');
    // [kept from before] }
    // [kept from before] final bytes = await _buildReceipt(job);
    // [kept from before] await PrintBluetoothThermal.writeBytes(bytes);
    // [kept from before] }

    // [kept from before] Future<List<int>> _buildReceipt(InvoicePrintJob job) async {
    // [kept from before] final inv = job.invoice;
    // [kept from before] final biz = job.business;

    // [kept from before] //80mm paper
    // [kept from before] final profile = await CapabilityProfile.load();
    // [kept from before] final generator = Generator(PaperSize.mm80, profile);
    // [kept from before] var bytes = <int>[];

    // [kept from before] bytes += generator.text(biz.name,
    // [kept from before] styles: const PosStyles(
    // [kept from before] align: PosAlign.center,
    // [kept from before] bold: true,
    // [kept from before] height: PosTextSize.size2,
    // [kept from before] width: PosTextSize.size2));
    // [kept from before] if (biz.address != null) {
    // [kept from before] bytes += generator.text(biz.address!,
    // [kept from before] styles: const PosStyles(align: PosAlign.center));
    // [kept from before] }
    // [kept from before] bytes += generator.hr();

    // [kept from before] bytes +=
    // [kept from before] generator.text(inv.invoiceNumber, styles: const PosStyles(bold: true));
    // [kept from before] bytes += generator.hr();

    // [kept from before] for (final item in inv.items) {
    // [kept from before] bytes += generator.text(item.name);
    // [kept from before] bytes += generator.row([
    // [kept from before] PosColumn(
    // [kept from before] text: '${item.quantity} * ${inv.fmt(item.unitPrice)}', width: 8),
    // [kept from before] PosColumn(
    // [kept from before] text: inv.fmt(item.lineTotal),
    // [kept from before] width: 4,
    // [kept from before] styles: const PosStyles(align: PosAlign.right))
    // [kept from before] ]);
    // [kept from before] }
    // [kept from before] bytes += generator.hr();
    // [kept from before] //totals
    // [kept from before] bytes += generator.row([
    // [kept from before] PosColumn(text: 'TOTAL', width: 6, styles: const PosStyles(bold: true)),
    // [kept from before] PosColumn(
    // [kept from before] text: inv.formattedTotal,
    // [kept from before] width: 6,
    // [kept from before] styles: const PosStyles(bold: true, align: PosAlign.right)),
    // [kept from before] ]);
    // [kept from before] if (inv.balanceDue > 0) {
    // [kept from before] bytes += generator.row([
    // [kept from before] PosColumn(text: 'Balance Due', width: 6),
    // [kept from before] PosColumn(
    // [kept from before] text: inv.formattedBalanceDue,
    // [kept from before] width: 6,
    // [kept from before] styles: const PosStyles(align: PosAlign.right)),
    // [kept from before] ]);
    // [kept from before] }
    // [kept from before] final upi = UpiQrBuilder.forInvoice(biz, inv);
    // [kept from before] if (upi != null) {
    // [kept from before] bytes += generator.text('Scan to pay via UPI',
    // [kept from before] styles: const PosStyles(align: PosAlign.center));
    // [kept from before] bytes += generator.qrcode(upi);
    // [kept from before] }
    // [kept from before] bytes += generator.feed(2);
    // [kept from before] bytes += generator.cut();
    // [kept from before] return bytes;
    // ↑↑ [kept from before] end
    final design = await TemplateRepository().resolve(job, 'receipt');
    final mm = design.integer('paper_mm') == 58 ? 58 : 80;
    final view = InvoiceView.build(job, design);
    final lines =
        LineDocBuilder(view, design, chars: mm == 58 ? 32 : 48).build();
    // escPosBytes turns ₹ into "Rs." and other non-ASCII into "?", so the
    // printer never prints garbage like "ÿÿÿ"
    final bytes = await escPosBytes(lines, mm);
    await sendToBluetoothPrinter(bytes);
  }
}
