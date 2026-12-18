import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/interfaces/i_invoice_printer.dart';
import '../../templates/invoice_view.dart';
import '../../templates/line_doc.dart';
import '../../templates/line_render.dart';
import '../../templates/template_repository.dart';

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
