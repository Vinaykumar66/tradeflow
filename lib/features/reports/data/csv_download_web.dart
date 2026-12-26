// Web: start a normal browser download (the browser's Downloads folder).
// Uses package:web (already in the app through share_plus) – no extra
// download package needed (file_saver needs a newer Dart, G-51).
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

Future<bool> downloadInBrowser(Uint8List bytes, String fileName) async {
  final blob = web.Blob(
      [bytes.toJS].toJS, web.BlobPropertyBag(type: 'text/csv;charset=utf-8'));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName;
  a.style.display = 'none';
  web.document.body?.appendChild(a);
  a.click(); // the browser saves the file
  a.remove();
  web.URL.revokeObjectURL(url);
  return true;
}
