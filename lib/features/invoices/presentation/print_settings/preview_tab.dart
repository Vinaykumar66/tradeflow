import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:tradeflow/core/interfaces/i_invoice_printer.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/application/print_service.dart';
import 'package:tradeflow/features/invoices/application/template_editor_provider.dart';
import 'package:tradeflow/features/invoices/templates/template_config.dart';
import 'design_tab.dart';

class PreviewTab extends ConsumerStatefulWidget {
  final String layout;
  final ValueChanged<String> onLayoutChanged;
  const PreviewTab(
      {super.key, required this.layout, required this.onLayoutChanged});
  @override
  ConsumerState<PreviewTab> createState() => _PreviewTabState();
}

class _PreviewTabState extends ConsumerState<PreviewTab> {
  late Future<InvoicePrintJob?> _job;
  int _version = 0; // goes up to force a redraw

  @override
  void initState() {
    super.initState();
    _job = PrintService.latestInvoiceJob(ref);
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final editor = ref.watch(templateEditorProvider(widget.layout));
    // The design being edited (saved or not) plus the business's messages
    final design = TemplateConfig(widget.layout, {
      ...editor.overrides,
      'text_blocks': biz?.printPrefs['text_blocks'] ?? const []
    });

    return Column(children: [
      Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(
                child: LayoutPicker(
                    layout: widget.layout, onChanged: widget.onLayoutChanged)),
            IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh preview',
                onPressed: () => setState(() {
                      _version++;
                      _job = PrintService.latestInvoiceJob(ref);
                    })),
          ])),
      Expanded(
          child: FutureBuilder<InvoicePrintJob?>(
        future: _job,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final job = snap.data;
          if (snap.hasError || job == null) {
            return const Center(
                child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Create at least one invoice to see a preview.',
                        textAlign: TextAlign.center)));
          }
          return PdfPreview(
              key: ValueKey('${widget.layout}-$_version'),
              build: (_) => PrintService.renderPdf(job, widget.layout, design),
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              allowPrinting: false,
              allowSharing: false);
        },
      )),
    ]);
  }
}
