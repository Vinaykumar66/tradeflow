import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/core/interfaces/i_invoice_printer.dart';
import 'package:tradeflow/core/utils/platform_capabilities.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/application/print_service.dart';
import 'package:tradeflow/features/invoices/templates/print_prefs.dart';
import 'package:tradeflow/shared/models/business.dart';
import 'package:tradeflow/features/invoices/application/template_editor_provider.dart';
import '../thermal_printer_pairing_screen.dart';

class PrinterTab extends ConsumerStatefulWidget {
  final VoidCallback onOpenThermalPairing;
  const PrinterTab({super.key, required this.onOpenThermalPairing});
  @override
  ConsumerState<PrinterTab> createState() => _PrinterTabState();
}

class _PrinterTabState extends ConsumerState<PrinterTab> {
  double? _left, _top; // slider positions while the finger is still moving

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    if (biz == null) return const Center(child: CircularProgressIndicator());
    final prefs = PrintPrefs(biz.printPrefs);
    Future<void> save(Business b) => PrintService.saveBusiness(context, ref, b);

    Widget formatOption(String key, String title, String hint) =>
        RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            value: key,
            groupValue: biz.defaultPrintFormat,
            title: Text(title),
            subtitle: Text(hint),
            onChanged: (v) {
              if (v != null) save(biz.copyWith(defaultPrintFormat: v));
            });

    Widget slider(String label, double value, double max,
            ValueChanged<double> moving, ValueChanged<double> done) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$label: ${value.round()}'),
          Slider(
              value: value,
              min: 0,
              max: max,
              divisions: max.round(),
              onChanged: moving,
              onChangeEnd: done),
        ]);

    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Which printer do you use at the counter?',
          style: Theme.of(context).textTheme.titleMedium),
      formatOption(kPrintFormatLaser, 'Laser / inkjet (A4)',
          'Full page bill from any normal printer'),
      if (PlatformCapabilities.supportsThermalPrinter)
        formatOption(kPrintFormatThermal, 'Thermal receipt',
            'Narrow roll paper, Bluetooth printer'),
      formatOption(
          kPrintFormatDotMatrix, 'Dot matrix', 'Continuous stationery'),
      if (PlatformCapabilities.supportsThermalPrinter)
        Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
                icon: const Icon(Icons.bluetooth),
                label: const Text('Pair or change the thermal printer'),
                onPressed: widget.onOpenThermalPairing)),
      // Hotels: KOTs print on a separate kitchen printer (this device only)
      if (PlatformCapabilities.supportsThermalPrinter && biz.isRestaurant)
        Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
                icon: const Icon(Icons.soup_kitchen_outlined),
                label: const Text('Pair the kitchen (KOT) printer'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            const ThermalPrinterPairingScreen(kitchen: true))))),
      // Kitchen paper width: each hotel picks the size of ITS kitchen printer
      // (saved for the business in print_prefs.kitchen_paper_mm)
      if (biz.isRestaurant)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            const Expanded(child: Text('Kitchen (KOT) paper width')),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 58, label: Text('58 mm')),
                ButtonSegment(value: 80, label: Text('80 mm')),
              ],
              selected: {biz.printPrefs['kitchen_paper_mm'] == 58 ? 58 : 80},
              onSelectionChanged: (sel) => save(biz.copyWith(
                  printPrefs: {...biz.printPrefs, 'kitchen_paper_mm': sel.first})),
            ),
          ]),
        ),
      // Bundles: print the bundle's items (at Rs 0) under the bundle line?
      // Saved for the business in print_prefs.hide_bundle_items (all formats)
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Show bundle items on the bill'),
        subtitle: const Text(
            'On: the bundle line and its items (at zero value). Off: only the bundle line.'),
        value: biz.printPrefs['hide_bundle_items'] != true,
        onChanged: (v) => save(biz.copyWith(
            printPrefs: {...biz.printPrefs, 'hide_bundle_items': !v})),
      ),
      const Divider(height: 32),
      Text('Thermal receipt', style: Theme.of(context).textTheme.titleMedium),
      // Tax split on the Bluetooth receipt (saved in the receipt design)
      Builder(builder: (context) {
        final editor = ref.watch(templateEditorProvider('receipt'));
        final n = ref.read(templateEditorProvider('receipt').notifier);
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Print GST summary (tax split)'),
          subtitle: const Text(
              'Taxable value, CGST %, CGST, SGST %, SGST for each rate'),
          value: editor.config.flag('show_gst_summary'),
          onChanged: editor.loading || editor.saving
              ? null
              : (v) async {
                  n.set('show_gst_summary', v);
                  final ok = await n.save();
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text('Could not save: ${ref.read(templateEditorProvider('receipt')).error}')));
                  }
                },
        );
      }),
      const Divider(height: 32),
      Text('Dot matrix alignment',
          style: Theme.of(context).textTheme.titleMedium),
      slider(
          'Space from the left edge (characters)',
          _left ?? biz.dotMatrixLeftMarginChars.toDouble(),
          20,
          (v) => setState(() => _left = v), (v) async {
        await save(biz.copyWith(dotMatrixLeftMarginChars: v.round()));
        _left = null;
      }),
      slider(
          'Blank lines at the top',
          _top ?? biz.dotMatrixTopMarginLines.toDouble(),
          15,
          (v) => setState(() => _top = v), (v) async {
        await save(biz.copyWith(dotMatrixTopMarginLines: v.round()));
        _top = null;
      }),
      const Divider(height: 32),
      SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Print automatically after saving an invoice'),
          subtitle: const Text('Uses the default printer chosen above'),
          value: prefs.autoPrint,
          onChanged: (v) => save(
              biz.copyWith(printPrefs: prefs.withFlag('auto_print', v).raw))),
      const SizedBox(height: 8),
      OutlinedButton.icon(
          icon: const Icon(Icons.print_outlined),
          label: const Text('Print a test page'),
          onPressed: () => PrintService.printTest(context, ref)),
      const SizedBox(height: 8),
      const Text(
          'The test uses your newest invoice and the saved design. The look of each '
          'printout is set in the Design tab.',
          style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]);
  }
}
