import 'dart:convert'; // NEW: utf8 encoding
import 'dart:io';
import 'dart:typed_data'; // NEW: Uint8List
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform; // web / platform
// [kept from before] import 'package:file_saver/file_saver.dart';
// 2026-12-26: file_saver removed (0.4.0 needs Dart 3.11+, the project now
// builds on Flutter 3.35 / Dart 3.9 – G-51). Browser download through
// package:web; desktop writes to Downloads; phones use the share sheet.
import 'csv_download_stub.dart'
    if (dart.library.js_interop) 'csv_download_web.dart';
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

  /// CSV as bytes: UTF-8 with BOM, so Excel shows ₹ and names correctly
  static Uint8List _bytes(List<List<String>> rows) =>
      Uint8List.fromList(utf8.encode('\uFEFF${_buildCsv(rows)}'));

  /// DOWNLOAD the CSV (2026-12-22; no extra package since 2026-12-26).
  /// Name kept as exportAndShare so every report (GST, HSN, GSTR-3B, PO,
  /// SO, staff) uses it without further changes.
  ///  • Web: browser download (the browser's Downloads folder)
  ///  • Windows / macOS / Linux: Downloads/TradeFlow/<name>.csv
  ///  • Android / iOS: the share sheet (Save to Files / Drive / Downloads …)
  ///    – phones have no Downloads folder an app can write to without an
  ///    extra package; comes back after the Flutter upgrade (G-51)
  /// Returns a short "where it went" text for a message.
  static Future<String> exportAndShare({
    required String fileName,
    required List<List<String>> rows,
  }) async {
    final bytes = _bytes(rows);
    final name =
        fileName.toLowerCase().endsWith('.csv') ? fileName : '$fileName.csv';
    return saveBytes(
        bytes: bytes, fileName: name, mimeType: 'text/csv;charset=utf-8');
  }

  /// Saves any file (CSV, Excel …) the same way on every platform:
  ///  • Web: browser download
  ///  • Windows / macOS / Linux: Downloads/TradeFlow/<fileName>
  ///  • Android / iOS: share sheet (Save to Files / Drive …)
  /// Used by exportAndShare and the change log Excel download.
  /// Returns a short "where it went" text for a message.
  static Future<String> saveBytes({
    required Uint8List bytes,
    required String fileName, // with extension, e.g. change_log.xlsx
    required String mimeType,
  }) async {
    if (kIsWeb) {
      await downloadInBrowser(bytes, fileName, mimeType: mimeType);
      return 'Downloaded $fileName';
    }
    final desktop = defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux;
    if (desktop) {
      final downloads = await getDownloadsDirectory();
      if (downloads != null) {
        final dir = Directory('${downloads.path}/TradeFlow');
        await dir.create(recursive: true);
        final file = File('${dir.path}/$fileName');
        await file.writeAsBytes(bytes);
        return 'Saved to ${file.path}';
      }
    }
    // phones (and a desktop without a Downloads folder): share sheet
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/$fileName');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(file.path, mimeType: mimeType)],
        subject: fileName);
    return 'Choose where to save $fileName';
  }

  // ↓↓ [kept from before] file_saver 0.4.0 version (Save dialog)
  // /// Name kept as exportAndShare so every report (GST, HSN, GSTR-3B, PO,
  // /// SO, staff) downloads without further changes.
  // /// file_saver 0.4.0 (newer versions need Flutter 3.44+):
  // ///  • Web: browser download (the browser's Downloads folder)
  // ///  • Android / iOS / Windows / macOS / Linux: the system "Save" dialog –
  // ///    the user picks the folder (e.g. Downloads)
  // /// Returns a short "where it went" text for a message ('' = cancelled).
  // static Future<String> exportAndShare({
  // required String fileName,
  // required List<List<String>> rows,
  // }) async {
  // final bytes = _bytes(rows);
  // final base = fileName.toLowerCase().endsWith('.csv')
  // ? fileName.substring(0, fileName.length - 4)
  // : fileName;
  //
  // if (kIsWeb) {
  // await FileSaver.instance.saveFile(
  // name: base,
  // bytes: bytes,
  // fileExtension: 'csv',
  // mimeType: MimeType.custom,
  // customMimeType: 'text/csv');
  // return 'Downloaded $base.csv';
  // }
  // // phones and desktop: Save dialog (null / empty = the user cancelled)
  // final where = await FileSaver.instance.saveAs(
  // name: base,
  // bytes: bytes,
  // fileExtension: 'csv',
  // mimeType: MimeType.custom,
  // customMimeType: 'text/csv');
  // final w = where?.toString() ?? '';
  // return w.isEmpty ? 'Not saved (cancelled)' : 'Saved: $w';
  // }
  //
  // ↑↑ [kept from before] end

  // ↓↓ [kept from before] 0.7.0 version (straight into Downloads/TradeFlow,
  // needs Flutter 3.44+). Use it again after a Flutter upgrade.
  // static Future<String> exportAndShare({ … }) async {
  //   …
  //   if (defaultTargetPlatform == TargetPlatform.iOS) {
  //     await FileSaver.instance.saveFile(name: base, bytes: bytes,
  //         fileExtension: 'csv', mimeType: MimeType.custom, customMimeType: 'text/csv');
  //     return 'Saved $base.csv – Files app → On My iPhone → TradeFlow';
  //   }
  //   final where = await FileSaver.instance.saveToDownloads(name: base,
  //       bytes: bytes, fileExtension: 'csv', mimeType: MimeType.custom,
  //       customMimeType: 'text/csv', subfolder: 'TradeFlow');
  //   return defaultTargetPlatform == TargetPlatform.android
  //       ? 'Saved to Downloads/TradeFlow/$base.csv'
  //       : 'Saved: $where';
  // }
  // ↑↑ [kept from before] end

  // ↓↓ [kept from before] the share version (share menu instead of a file
  // in Downloads). Not used now; call shareCsv to bring it back.
  static Future<void> shareCsv({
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
  // ↑↑ [kept from before] end
}
