// Phones and desktop: no browser download (see csv_download_web.dart).
import 'dart:typed_data';

/// Returns false: not running in a browser.
Future<bool> downloadInBrowser(Uint8List bytes, String fileName) async => false;
