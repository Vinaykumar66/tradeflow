import 'dart:convert'; // NEW: utf8 encoding
import 'dart:io';
import 'dart:typed_data'; // NEW: Uint8List
import 'package:flutter/foundation.dart' show kIsWeb; // NEW: web check
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class CsvExportService {
  static String _buildCsv(List<List<String>> rows) {
    // FIX: was '/n' (slash + n), so every row ended up on ONE line.
    // '\r\n' is the real new line; Excel reads it correctly.
    return rows.map((row) => row.map(_escapeCell).join(',')).join('\r\n');
    // [kept from before]
    // return rows.map((row) => row.map(_escapeCell).join(',')).join('/n');
  }

  static String _escapeCell(String value) {
    // FIX: was checking '/' (slash). It must check for new lines, because a
    // cell with a line break (e.g. an address) must be wrapped in quotes.
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"' + value.replaceAll('"', '""') + '"';
    }
    // [kept from before]
    // if (value.contains(',') || value.contains('"') || value.contains('/')) {
    //   return '"' + value.replaceAll('"', '""') + '"';
    // }
    return value;
  }

  static Future<void> exportAndShare({
    required String fileName,
    required List<List<String>> rows,
  }) async {
    final csv = _buildCsv(rows);

    // NEW: '\uFEFF' (BOM) at the start tells Excel the file is UTF-8,
    // so ₹ and non-English names show correctly.
    final bytes = Uint8List.fromList(utf8.encode('\uFEFF$csv'));

    // NEW: on web there is no temp folder and no dart:io File
    // (getTemporaryDirectory throws there). Share the bytes directly;
    // share_plus downloads the file when the browser can't share it.
    if (kIsWeb) {
      await Share.shareXFiles(
        [XFile.fromData(bytes, name: fileName, mimeType: 'text/csv')],
        subject: fileName,
      );
      return;
    }

    // Mobile / desktop: same as before, but writes the bytes (with BOM).
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/$fileName');
    await file.writeAsBytes(bytes);
    // [kept from before] await file.writeAsString(csv);
    await Share.shareXFiles([XFile(file.path)], subject: fileName);
    try {
      await file.delete();
    } catch (_) {}
  }
}
