import 'dart:convert';
import 'dart:typed_data';

/// A small Excel (.xlsx) writer without any extra package.
///
/// An .xlsx file is a zip with a few XML files inside. We write those XML
/// files ourselves and put them in an uncompressed zip.
///
/// Cell values can be: String, int, double, bool, DateTime, XlsxMoney or null.
class XlsxSheet {
  XlsxSheet({
    required this.name,
    required this.header,
    required this.rows,
    this.columnWidths = const [],
  });

  /// Tab name in Excel (max 31 characters, no : \ / ? * [ ] ).
  final String name;
  final List<String> header;
  final List<List<Object?>> rows;
  final List<double> columnWidths;
}

/// Money in paise. Excel shows it as a number with 2 decimals (R-01).
class XlsxMoney {
  const XlsxMoney(this.paise);
  final int paise;
}

/// Builds the .xlsx file and returns its bytes.
Uint8List buildXlsx(List<XlsxSheet> sheets) {
  final files = <String, String>{
    '[Content_Types].xml': _contentTypes(sheets.length),
    '_rels/.rels': _rootRels,
    'xl/workbook.xml': _workbook(sheets),
    'xl/_rels/workbook.xml.rels': _workbookRels(sheets.length),
    'xl/styles.xml': _styles,
  };
  for (var i = 0; i < sheets.length; i++) {
    files['xl/worksheets/sheet${i + 1}.xml'] = _worksheet(sheets[i]);
  }
  return _zip(files);
}

// ---------------------------------------------------------------- XML parts

const _xmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const _mainNs = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _relNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _pkgRelNs =
    'http://schemas.openxmlformats.org/package/2006/relationships';

// Style numbers used in the cells (see _styles below)
const _styleHeader = 1;
const _styleDate = 2;
const _styleMoney = 3;

const _rootRels = '$_xmlHead<Relationships xmlns="$_pkgRelNs">'
    '<Relationship Id="rId1" Type="$_relNs/officeDocument" Target="xl/workbook.xml"/>'
    '</Relationships>';

const _styles = '$_xmlHead<styleSheet xmlns="$_mainNs">'
    '<numFmts count="1"><numFmt numFmtId="164" formatCode="dd\\-mmm\\-yyyy\\ hh:mm:ss"/></numFmts>'
    '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFE7EBF0"/></patternFill></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="4">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="4" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '</cellXfs></styleSheet>';

String _contentTypes(int sheetCount) {
  const base = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final out = StringBuffer(
      '$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="$base.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="$base.styles+xml"/>');
  for (var i = 1; i <= sheetCount; i++) {
    out.write(
        '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="$base.worksheet+xml"/>');
  }
  out.write('</Types>');
  return out.toString();
}

String _workbook(List<XlsxSheet> sheets) {
  final out = StringBuffer(
      '$_xmlHead<workbook xmlns="$_mainNs" xmlns:r="$_relNs"><sheets>');
  for (var i = 0; i < sheets.length; i++) {
    out.write(
        '<sheet name="${_escape(sheets[i].name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>');
  }
  out.write('</sheets></workbook>');
  return out.toString();
}

String _workbookRels(int sheetCount) {
  final out = StringBuffer('$_xmlHead<Relationships xmlns="$_pkgRelNs">');
  for (var i = 1; i <= sheetCount; i++) {
    out.write(
        '<Relationship Id="rId$i" Type="$_relNs/worksheet" Target="worksheets/sheet$i.xml"/>');
  }
  out.write(
      '<Relationship Id="rId${sheetCount + 1}" Type="$_relNs/styles" Target="styles.xml"/>');
  out.write('</Relationships>');
  return out.toString();
}

String _worksheet(XlsxSheet sheet) {
  final out = StringBuffer('$_xmlHead<worksheet xmlns="$_mainNs">');

  // Keep the header row visible while scrolling
  out.write('<sheetViews><sheetView workbookViewId="0">'
      '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
      '</sheetView></sheetViews>');

  if (sheet.columnWidths.isNotEmpty) {
    out.write('<cols>');
    for (var i = 0; i < sheet.columnWidths.length; i++) {
      out.write(
          '<col min="${i + 1}" max="${i + 1}" width="${sheet.columnWidths[i]}" customWidth="1"/>');
    }
    out.write('</cols>');
  }

  out.write('<sheetData>');
  _writeRow(out, 1, sheet.header, style: _styleHeader);
  for (var i = 0; i < sheet.rows.length; i++) {
    _writeRow(out, i + 2, sheet.rows[i]);
  }
  out.write('</sheetData>');

  // Filter arrows on the header row
  final lastColumn = _columnName(sheet.header.length - 1);
  out.write('<autoFilter ref="A1:$lastColumn${sheet.rows.length + 1}"/>');
  out.write('</worksheet>');
  return out.toString();
}

void _writeRow(StringBuffer out, int rowNumber, List<Object?> cells,
    {int? style}) {
  out.write('<row r="$rowNumber">');
  for (var i = 0; i < cells.length; i++) {
    final value = cells[i];
    if (value == null || value == '') continue; // empty cell
    final ref = '${_columnName(i)}$rowNumber';

    if (value is XlsxMoney) {
      out.write(
          '<c r="$ref" s="$_styleMoney"><v>${value.paise / 100}</v></c>');
    } else if (value is DateTime) {
      out.write('<c r="$ref" s="$_styleDate"><v>${_excelDate(value)}</v></c>');
    } else if (value is num) {
      out.write('<c r="$ref"><v>$value</v></c>');
    } else {
      final text = value is bool ? (value ? 'Yes' : 'No') : value.toString();
      final styleText = style == null ? '' : ' s="$style"';
      out.write('<c r="$ref"$styleText t="inlineStr"><is>'
          '<t xml:space="preserve">${_escape(text)}</t></is></c>');
    }
  }
  out.write('</row>');
}

/// 0 -> A, 25 -> Z, 26 -> AA
String _columnName(int index) {
  var name = '';
  var n = index + 1;
  while (n > 0) {
    final rest = (n - 1) % 26;
    name = String.fromCharCode(65 + rest) + name;
    n = (n - 1) ~/ 26;
  }
  return name;
}

/// Excel stores a date as the number of days since 30 Dec 1899.
double _excelDate(DateTime value) {
  final local = value.toLocal();
  // Same clock time, but in UTC, so daylight saving can't shift it
  final clock = DateTime.utc(local.year, local.month, local.day, local.hour,
      local.minute, local.second);
  return clock.difference(DateTime.utc(1899, 12, 30)).inSeconds / 86400;
}

String _escape(String text) {
  return text
      // control characters are not allowed in XML
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}

// ---------------------------------------------------------------- zip

Uint8List _zip(Map<String, String> files) {
  final body = BytesBuilder(); // the files
  final index = BytesBuilder(); // the list of files at the end of the zip

  files.forEach((path, content) {
    final name = utf8.encode(path);
    final data = utf8.encode(content);
    final crc = _crc32(data);
    final start = body.length;

    // Fields that are the same in the file header and in the index
    final common = BytesBuilder()
      ..add(_int16(20)) // zip version
      ..add(_int16(0x0800)) // names are UTF-8
      ..add(_int16(0)) // 0 = not compressed
      ..add(_int16(0)) // time
      ..add(_int16(0x21)) // date: 1 Jan 1980
      ..add(_int32(crc))
      ..add(_int32(data.length))
      ..add(_int32(data.length))
      ..add(_int16(name.length))
      ..add(_int16(0)); // no extra data
    final commonBytes = common.toBytes();

    body
      ..add(_int32(0x04034b50))
      ..add(commonBytes)
      ..add(name)
      ..add(data);

    index
      ..add(_int32(0x02014b50))
      ..add(_int16(20))
      ..add(commonBytes)
      ..add(_int16(0)) // no comment
      ..add(_int16(0)) // disk number
      ..add(_int16(0))
      ..add(_int32(0))
      ..add(_int32(start))
      ..add(name);
  });

  final indexStart = body.length;
  final indexBytes = index.toBytes();
  body
    ..add(indexBytes)
    ..add(_int32(0x06054b50))
    ..add(_int16(0))
    ..add(_int16(0))
    ..add(_int16(files.length))
    ..add(_int16(files.length))
    ..add(_int32(indexBytes.length))
    ..add(_int32(indexStart))
    ..add(_int16(0));
  return body.toBytes();
}

Uint8List _int16(int value) =>
    Uint8List(2)..buffer.asByteData().setUint16(0, value, Endian.little);

Uint8List _int32(int value) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, value, Endian.little);

/// Checksum that every file in a zip needs.
int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
  }
  return crc ^ 0xFFFFFFFF;
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var i = 0; i < 8; i++) {
    c = (c & 1) == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});
