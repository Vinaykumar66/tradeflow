import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:tradeflow/core/di/repository_providers.dart';
import 'package:tradeflow/core/interfaces/i_invoice_printer.dart';
import 'package:tradeflow/core/supabase/supabase_client.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/data/printers/invoice_printer_registry.dart';
import 'package:tradeflow/features/invoices/templates/a4_tax_invoice_layout.dart';
import 'package:tradeflow/features/invoices/templates/invoice_view.dart';
import 'package:tradeflow/features/invoices/templates/line_doc.dart';
import 'package:tradeflow/features/invoices/templates/line_render.dart';
import 'package:tradeflow/features/invoices/templates/print_utils.dart';
import 'package:tradeflow/features/invoices/templates/template_config.dart';
import 'package:tradeflow/features/invoices/templates/template_repository.dart';
import 'package:tradeflow/shared/models/business.dart';
import 'package:tradeflow/shared/models/customer.dart';
import 'package:tradeflow/shared/models/eway_bill.dart';
import 'package:tradeflow/shared/models/invoice.dart';

class PrintService {
  static void _snack(BuildContext context, String message,
      {bool error = true}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message), backgroundColor: error ? Colors.red : null));
  }

  /// Everything a printer needs for one invoice, loaded fresh from Supabase.
  /// [useLatestDesign] ignores the design the bill was issued with and uses today's.
  static Future<InvoicePrintJob> buildJob(WidgetRef ref, String invoiceId,
      {bool useLatestDesign = false}) async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (biz == null) throw Exception('No business is loaded.');

    // A list row only has the invoice header, so load the lines as well
    final invoice =
        await ref.read(invoiceRepositoryProvider).getInvoice(biz.id, invoiceId);
    if (invoice == null) throw Exception('That invoice no longer exists.');

    Customer? customer;
    if (invoice.customerId != null) {
      // If your customer repository names this differently, change this one line
      customer = await ref
          .read(customerRepositoryProvider)
          .getCustomer(biz.id, invoice.customerId!);
    }
    final ewayRow = await supabase
        .from('eway_bills')
        .select()
        .eq('invoice_id', invoice.id)
        .maybeSingle();

    return InvoicePrintJob(
      invoice:
          useLatestDesign ? invoice.copyWith(templateSnapshot: null) : invoice,
      business: biz,
      customer: customer,
      ewayBill: ewayRow == null ? null : EwayBill.fromJson(ewayRow),
    );
  }

  /// Prints with the business's default printer (or [format] when given).
  static Future<void> printInvoice(
      BuildContext context, WidgetRef ref, Invoice invoice,
      {String? format, bool useLatestDesign = false}) async {
    try {
      final job =
          await buildJob(ref, invoice.id, useLatestDesign: useLatestDesign);
      await invoicePrinterFor(format ?? job.business.defaultPrintFormat)
          .print(job);
    } catch (e) {
      _snack(context, 'Could not print: $e');
    }
  }

  /// Share the bill as a PDF (WhatsApp, email...). Always uses the A4 design.
  static Future<void> sharePdf(
      BuildContext context, WidgetRef ref, Invoice invoice) async {
    try {
      final job = await buildJob(ref, invoice.id);
      final design = await TemplateRepository().resolve(job, 'a4_tax_invoice');
      final bytes = await renderPdf(job, 'a4_tax_invoice', design);
      await Printing.sharePdf(
          bytes: bytes,
          filename: '${job.invoice.invoiceNumber}.pdf'.replaceAll('/', '-'));
    } catch (e) {
      _snack(context, 'Could not share: $e');
    }
  }

  /// Draws one layout as a PDF. Used by the preview and by Share PDF.
  static Future<Uint8List> renderPdf(
      InvoicePrintJob job, String layout, TemplateConfig design) async {
    final view = InvoiceView.build(job, design);

    if (layout == 'receipt') {
      // 80 mm or 58 mm roll
      final mm = design.integer('paper_mm') == 58 ? 58 : 80;
      final chars = mm == 58 ? 32 : 48;
      final lines = LineDocBuilder(view, design, chars: chars).build();
      final page = PdfPageFormat(mm * PdfPageFormat.mm, double.infinity,
          marginAll: 3 * PdfPageFormat.mm);
      return linesToPdf(lines, format: page, chars: chars).save();
    }
    if (layout == 'text_grid') {
      // dot matrix stationery
      final chars = design.integer('grid_chars');
      final lines = LineDocBuilder(view, design, chars: chars, allowBig: false)
          .build()
          .where((l) => l.qr == null)
          .toList();
      final size = design.nums('grid_page_in');
      final page = PdfPageFormat(
          size[0] * PdfPageFormat.inch, size[1] * PdfPageFormat.inch,
          marginAll: 0.25 * PdfPageFormat.inch);
      return linesToPdf(lines, format: page, chars: chars, multi: true).save();
    }
    final logo = await fetchLogoImage(job.business.logoUrl);
    return A4TaxInvoiceLayout.buildPdf(view, design,
        logo: logo, eway: job.ewayBill);
  }

  /// The newest tax invoice, used for the preview and for test prints.
  static Future<InvoicePrintJob?> latestInvoiceJob(WidgetRef ref) async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (biz == null) return null;
    final rows = await supabase
        .from('invoices')
        .select('id')
        .eq('business_id', biz.id)
        .eq('document_type', 'invoice')
        .order('created_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return null;
    return buildJob(ref, '${rows.first['id']}', useLatestDesign: true);
  }

  /// Prints the newest invoice with the SAVED design, to check the real printer.
  static Future<void> printTest(BuildContext context, WidgetRef ref) async {
    try {
      final job = await latestInvoiceJob(ref);
      if (job == null)
        throw Exception('Create one invoice first, then you can test print.');
      await invoicePrinterFor(job.business.defaultPrintFormat).print(job);
    } catch (e) {
      _snack(context, '$e');
    }
  }

  /// Saves changes to the business. update() keeps its errors inside its own state, so check it.
  static Future<bool> saveBusiness(
      BuildContext context, WidgetRef ref, Business updated) async {
    await ref.read(updateBusinessNotifierProvider.notifier).update(updated);
    final state = ref.read(updateBusinessNotifierProvider);
    if (state.hasError) {
      _snack(context, 'Could not save: ${state.error}');
      return false;
    }
    return true;
  }
}
