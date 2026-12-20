// PO PDF PREVIEW: shows the PDF first, with Print and Share buttons
// (before: "Share" downloaded the file straight away on web).
// On web, the browser's own limit applies: "Share" saves the file,
// "Print" opens the browser print dialog. On phones "Share" opens the
// share sheet (WhatsApp, email …).

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../../shared/utils/appbar_helper.dart';

class PoPdfPreviewScreen extends StatelessWidget {
  final Uint8List bytes;
  final String poNumber;
  const PoPdfPreviewScreen(
      {super.key, required this.bytes, required this.poNumber});

  static Future<void> open(
          BuildContext context, Uint8List bytes, String poNumber) =>
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  PoPdfPreviewScreen(bytes: bytes, poNumber: poNumber)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar(title: poNumber),
      body: PdfPreview(
        // the PDF is already built; the page format comes from it
        build: (_) async => bytes,
        pdfFileName: '${poNumber.replaceAll('/', '-')}.pdf',
        allowPrinting: true,
        allowSharing: true,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
      ),
    );
  }
}
