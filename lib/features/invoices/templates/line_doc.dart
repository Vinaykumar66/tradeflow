import 'dart:math';
import 'invoice_view.dart';
import 'print_utils.dart';
import 'template_config.dart';
import 'print_prefs.dart';

class PrintLine {
  final String text;
  final bool bold, big;
  final String? qr;
  // QR size on paper/preview: 's' small, 'm' medium (default), 'l' large
  final String qrSize;
  // const PrintLine(this.text, {this.bold = false, this.big = false, this.qr});
  const PrintLine(this.text,
      {this.bold = false, this.big = false, this.qr, this.qrSize = 'm'});
}

class LineDocBuilder {
  final InvoiceView v;
  final TemplateConfig cfg;
  final int chars;
  final bool allowBig;
  final List<PrintLine> out = [];
  LineDocBuilder(this.v, this.cfg, {required this.chars, this.allowBig = true});

  List<PrintLine> build() {
    final sections = [
      ...cfg.strings('sections')
    ]; // the essentials can never be configured away
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] if (!sections.contains('header')) sections.insert(0, 'header');
    // ↑↑ [kept from before] end
    // Business header is added automatically unless the design has its own
    // custom lines (designer) – then the user decides what goes on top.
    final hasCustomLines = sections.any((s) => s.startsWith('lines:'));
    // A design made in the receipt designer prints only its own blocks:
    // no preset footer lines (e.g. "Thank you for choosing us !",
    // "MRPs in this bill...") that the designer does not show.
    // _designer = hasCustomLines;
    _designer = sections.any((s) =>
        s.startsWith('lines:') ||
        s.startsWith('qr:') ||
        s.startsWith('rule:') ||
        s == 'blank');
    if (!sections.contains('header') && !hasCustomLines) {
      sections.insert(0, 'header');
    }
    // "Show GST summary" switch (Printer tab): add it after the totals
    if (cfg.flag('show_gst_summary') && !sections.contains('gst_summary')) {
      final at = sections.indexOf('totals');
      sections.insert(at < 0 ? sections.length : at + 1, 'gst_summary');
    }
    if (!sections.contains('items')) sections.add('items');
    if (!sections.contains('totals')) sections.add('totals');
    // Links already printed by a designer "QR code" block. The old-style
    // "QR codes – all together" block skips these, so one link is not
    // printed twice with two different texts.
    _linkBlockData = {
      for (final s in sections)
        if (s.startsWith('qr:')) _linkOf(s.substring(3)),
    }..remove('');
    for (final s in sections) {
      switch (s) {
        case 'header':
          _header();
        case 'title':
          _text(v.title, bold: true, center: true);
        case 'rule':
          // ↓↓ [kept from before] old code, replaced below – safe to delete later
          // [kept from before] out.add(PrintLine('-' * chars));
          // ↑↑ [kept from before] end
          out.add(_ruleLine());
        case 'gst_summary':
          _gstSummary();
        case 'meta':
          // ↓↓ [kept from before] old code, replaced below – safe to delete later
          // [kept from before] for (final l in cfg.specLines('meta_lines')) {
          // ↑↑ [kept from before] end
          final metaSpec = cfg.specLines('meta_lines');
          for (final l in metaSpec) {
            out.addAll(_row(l, v.values));
          }
          // Restaurant bills: add table / waiter / KOT lines automatically
          // unless the template already prints them. Empty values print nothing.
          final usedKeys = {for (final l in metaSpec) for (final e in l) e['k']};
          if (!usedKeys.contains('table_no') && !usedKeys.contains('table_waiter')) {
            out.addAll(_row([{'k': 'table_waiter', 'w': 0}], v.values));
          }
          if (!usedKeys.contains('kot_refs') && !usedKeys.contains('kot_line')) {
            out.addAll(_row([{'k': 'kot_line', 'w': 0}], v.values));
          }
        case 'items':
          _items();
        case 'totals':
          _totals();
        case 'footer':
          _footer();
        case 'qr':
          _qrs();
        case 'blank':
          out.add(PrintLine(''));
        default:
          // 'lines:<id>' = custom lines from the designer
          // 'rule:<c>'   = a separator made of character c (e.g. rule:*)
          if (s.startsWith('lines:')) {
            _customLines(s.substring(6));
          } else if (s.startsWith('qr:')) {
            _qrBlock(s.substring(3)); // one QR with its own caption
          } else if (s.startsWith('rule:') && s.length > 5) {
            out.add(PrintLine(s.substring(5, 6) * chars));
          }
      }
    }
    return out;
  }

  // ── Designer helpers ───────────────────────────────────────────────────
  // Separator line; the character comes from the design (default '-')
  PrintLine _ruleLine() {
    final c = cfg.str('rule_char');
    return PrintLine((c.isEmpty ? '-' : c.substring(0, 1)) * chars);
  }

  // Replaces $name$ with its value. Returns null when the line uses
  // variables and ALL of them are empty (so "FSSAI: $fssai$" disappears
  // for a business without FSSAI).
  String? _fill(String text) {
    final re = RegExp(r'\$([a-z0-9_]+)\$');
    var used = 0, empty = 0;
    final result = text.replaceAllMapped(re, (m) {
      used++;
      final val = v.values[m.group(1)] ?? '';
      if (val.isEmpty) empty++;
      return val;
    });
    if (used > 0 && used == empty) return null;
    return result;
  }

  // Custom lines: {t: text, r: right text, a: l|c|r, b: bold, big: double size}
  void _customLines(String id) {
    final blocks = (cfg.toJson()['line_blocks'] as Map?) ?? const {};
    final lines = (blocks[id] as List?) ?? const [];
    for (final raw in lines) {
      final l = Map<String, dynamic>.from(raw as Map);
      final bold = l['b'] == true;
      final big = allowBig && l['big'] == true;
      final left = _fill('${l['t'] ?? ''}');
      final rightRaw = '${l['r'] ?? ''}';
      if (rightRaw.isNotEmpty) {
        // Two columns: left text … right text (e.g. "Net Amount:  185.00")
        final right = _fill(rightRaw);
        if (left == null && right == null) continue;
        _kv(left ?? '', right ?? '', bold: bold, big: big);
        continue;
      }
      if (left == null) continue;
      if (left.trim().isEmpty) {
        out.add(PrintLine('')); // an intentional empty line
        continue;
      }
      final w = big ? chars ~/ 2 : chars;
      final a = '${l['a'] ?? 'l'}';
      for (final part in _wrap(left, w)) {
        out.add(PrintLine(a == 'l' ? part : _align(part, w, a).trimRight(),
            bold: bold, big: big));
      }
    }
  }

  // GST summary table, one row per tax rate (like the sample receipt).
  // 48+ characters: Taxable | CGST% | CGST | SGST% | SGST on one line.
  // 32 characters (58 mm): two lines per rate.
  void _gstSummary() {
    final rows = v.taxRows.where((r) => r.taxable != 0 || r.cgst + r.sgst + r.igst + r.ugst > 0).toList();
    if (rows.isEmpty) return;
    String c(String s, int w, [String a = 'r']) => _align(s, w, a);
    final igst = rows.any((r) => r.igst > 0);
    final wide = chars >= 40;
    _text('GST Summary', center: true, bold: true);
    out.add(_ruleLine());
    if (wide) {
      final w = (chars - 4) ~/ 5; // five columns
      final last = chars - 4 - w * 4;
      out.add(PrintLine(igst
          ? '${c('Taxable', w, 'l')} ${c('IGST%', w)} ${c('IGST Amt', w)}'
          : '${c('Taxable', w, 'l')} ${c('CGST%', w)} ${c('CGST Amt', w)} ${c('SGST%', w)} ${c('SGST Amt', last)}'));
      for (final r in rows) {
        final half = fmtRate(r.rate / 2), full = fmtRate(r.rate);
        out.add(PrintLine(r.igst > 0
            ? '${c(v.m(r.taxable), w, 'l')} ${c(full, w)} ${c(v.m(r.igst), w)}'
            : '${c(v.m(r.taxable), w, 'l')} ${c(half, w)} ${c(v.m(r.cgst), w)} ${c(half, w)} ${c(v.m(r.sgst + r.ugst), last)}'));
      }
    } else {
      for (final r in rows) {
        _kv('GST ${fmtRate(r.rate)}% Taxable', v.m(r.taxable));
        if (r.igst > 0) {
          _kv('  IGST ${fmtRate(r.rate)}%', v.m(r.igst));
        } else {
          _kv('  CGST ${fmtRate(r.rate / 2)}%', v.m(r.cgst));
          _kv('  SGST ${fmtRate(r.rate / 2)}%', v.m(r.sgst + r.ugst));
        }
      }
    }
    out.add(_ruleLine());
    final totalTax = rows.fold<int>(0, (s, r) => s + r.cgst + r.sgst + r.igst + r.ugst);
    _kv('Total GST', v.m(totalTax), bold: true);
  }

  // ── helpers ──
  String _align(String s, int w, String a) {
    final t = s.length > w ? s.substring(0, w) : s;
    if (a == 'r') return t.padLeft(w);
    if (a == 'c') return ' ' * ((w - t.length) ~/ 2) + t;
    return t.padRight(w);
  }

  List<String> _wrap(String s, int w) {
    if (s.isEmpty) return [''];
    final lines = <String>[];
    var cur = '';
    for (final word in s.split(RegExp(r'\s+'))) {
      var wd = word;
      while (wd.length > w) {
        if (cur.isNotEmpty) {
          lines.add(cur);
          cur = '';
        }
        lines.add(wd.substring(0, w));
        wd = wd.substring(w);
      }
      if (cur.isEmpty) {
        cur = wd;
      } else if (cur.length + 1 + wd.length <= w) {
        cur = '$cur $wd';
      } else {
        lines.add(cur);
        cur = wd;
      }
    }
    if (cur.isNotEmpty) lines.add(cur);
    return lines;
  }

  void _text(String s,
      {bool bold = false, bool center = false, bool big = false}) {
    if (s.trim().isEmpty) return;
    final w = big ? chars ~/ 2 : chars;
    for (final l in _wrap(s, w)) {
      out.add(PrintLine(center ? _align(l, w, 'c') : l, bold: bold, big: big));
    }
  }

  void _kv(String label, String value, {bool bold = false, bool big = false}) {
    final w = big ? chars ~/ 2 : chars;
    final room = w - value.length - 1;
    final l = room < 1
        ? ''
        : (label.length > room ? label.substring(0, room) : label)
            .padRight(room);
    out.add(PrintLine(room < 1 ? value : '$l $value', bold: bold, big: big));
  }

  String _cellText(Map<String, dynamic> s, Map<String, String> vals) {
    final raw = (s['lit'] as String?) ?? (vals[s['k']] ?? '');
    if (raw.isEmpty) return '';
    final f = s['f'] as String?;
    return f == null ? raw : f.replaceAll('{v}', raw);
  }

  List<int> _widths(List<Map<String, dynamic>> specs) {
    int w(Map<String, dynamic> s) => (s['w'] as num?)?.toInt() ?? 0;
    final fixed = specs.fold<int>(0, (a, s) => a + w(s));
    final flexN = specs.where((s) => w(s) == 0).length;
    final free = max(4, chars - fixed - (specs.length - 1));
    return [for (final s in specs) w(s) > 0 ? w(s) : free ~/ max(1, flexN)];
  }

  // One row of columns. The flexible column wraps onto extra lines.
  List<PrintLine> _row(
      List<Map<String, dynamic>> specs, Map<String, String> vals,
      {bool header = false, bool bold = false}) {
    final texts = [
      for (final s in specs)
        header ? ((s['h'] as String?) ?? '') : _cellText(s, vals)
    ];
    if (texts.every((t) => t.isEmpty)) return const [];
    final ws = _widths(specs);
    final flex = specs.indexWhere((s) => ((s['w'] as num?)?.toInt() ?? 0) == 0);
    final parts = flex >= 0 ? _wrap(texts[flex], ws[flex]) : <String>[''];
    final lines = <PrintLine>[];
    for (var li = 0; li < parts.length; li++) {
      final cells = <String>[];
      for (var i = 0; i < specs.length; i++) {
        final t = i == flex ? parts[li] : (li == 0 ? texts[i] : '');
        cells.add(_align(t, ws[i], (specs[i]['a'] as String?) ?? 'l'));
      }
      lines.add(PrintLine(cells.join(' ').trimRight(), bold: bold));
    }
    return lines;
  }

  // ── sections ──
  void _header() {
    final center = cfg.str('header_align') != 'left';
    _text(v.values['seller_name'] ?? '',
        bold: true,
        center: center,
        big: allowBig && cfg.flag('header_big_name'));
    for (final l in v.sellerAddressLines) {
      _text(l, center: center);
    }
    for (final k in ['seller_phone', 'seller_email']) {
      _text(v.values[k] ?? '', center: center);
    }
    final g = v.values['seller_gstin'] ?? '';
    if (g.isNotEmpty)
      _text(
          '${cfg.str('gstin_label').isEmpty ? 'GSTIN' : cfg.str('gstin_label')}: $g',
          center: center);
    if (cfg.flag('header_ids')) {
      for (final e in v.extraIds) {
        _text('${e.$1}: ${e.$2}', center: center);
      }
    }
    _blocks(kPositionTop);
  }

  void _items() {
    final lines = cfg.specLines('item_lines');
    if (lines.isEmpty) return;
    final hdr = cfg.strings('item_header_lines');
    if (hdr.isNotEmpty) {
      for (final h in hdr) {
        out.add(PrintLine(_align(h, chars, 'l').trimRight()));
      }
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] out.add(PrintLine('-' * chars));
      // ↑↑ [kept from before] end
      out.add(_ruleLine());
    } else if (cfg.flag('item_header')) {
      out.addAll(_row(lines.first, const {}, header: true, bold: true));
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] out.add(PrintLine('-' * chars));
      // ↑↑ [kept from before] end
      out.add(_ruleLine());
    }
    for (final it in v.items) {
      for (final l in lines) {
        out.addAll(_row(l, it));
      }
    }
  }

  void _taxLines() {
    for (final r in v.taxRows) {
      final h = fmtRate(r.rate / 2), f = fmtRate(r.rate);
      if (r.cgst > 0) _kv('CGST @$h%', v.m(r.cgst));
      if (r.sgst > 0) _kv('SGST @$h%', v.m(r.sgst));
      if (r.ugst > 0) _kv('UGST @$h%', v.m(r.ugst));
      if (r.igst > 0) _kv('IGST @$f%', v.m(r.igst));
      if (r.other > 0) _kv('TAX @$f%', v.m(r.other));
    }
  }

  void _taxCompact() {
    for (final r in v.taxRows) {
      final p = <String>['GST: ${r.rate.toStringAsFixed(2)}%'];
      if (r.cgst > 0) p.add('CGST: ${v.m(r.cgst)}');
      if (r.sgst > 0) p.add('SGST: ${v.m(r.sgst)}');
      if (r.ugst > 0) p.add('UGST: ${v.m(r.ugst)}');
      if (r.igst > 0) p.add('IGST: ${v.m(r.igst)}');
      if (r.other > 0) p.add('TAX: ${v.m(r.other)}');
      _text(p.join('  '));
    }
  }

  void _totals() {
    final keys = cfg.strings('totals');
    final ks = keys.contains('total') ? keys : [...keys, 'total'];
    final labels = cfg.map('labels');
    final bigKeys = cfg.strings('big_keys');
    String lb(String k, String d) => labels[k] ?? d;
    for (final k in ks) {
      switch (k) {
        case 'rule':
          // ↓↓ [kept from before] old code, replaced below – safe to delete later
          // [kept from before] out.add(PrintLine('-' * chars));
          // ↑↑ [kept from before] end
          out.add(_ruleLine());
        case 'counts':
          _kv('Items:${v.itemCount}',
              'Qty:${v.qtyTotal.toStringAsFixed(cfg.integer('qty_decimals'))}');
        case 'subtotal':
          _kv(lb(k, 'Subtotal'), v.m(v.taxable));
        case 'taxable':
          _kv(lb(k, 'Taxable Value'), v.m(v.taxable));
        case 'tax_lines':
          _taxLines();
        case 'tax_compact':
          _taxCompact();
        case 'gst_summary':
          _gstSummary();
        case 'round_off':
          if (v.roundOff != 0)
            _kv(lb(k, 'Round Off'), Money.signed(v.roundOff, lakh: v.lakh));
        case 'exact_total':
          if (v.roundOff != 0)
            _kv(lb(k, 'Total (before round off)'), v.m(v.exact));
        case 'mrp_value':
          if (v.mrpValue > 0) _kv(lb(k, 'MRP Value'), v.m(v.mrpValue));
        case 'savings':
          if (v.savings > 0) _kv(lb(k, 'Savings'), v.m(v.savings));
        case 'total':
          // Tip is shown just above the total it is part of
          if (v.tip > 0) _kv('Tip (non-taxable)', v.m(v.tip));
          _kv(lb(k, 'TOTAL'), '${cfg.str('currency_prefix')}${v.m(v.grand)}',
              bold: true, big: allowBig && bigKeys.contains(k));
        case 'tendered':
          if (v.tendered > 0) _kv(lb(k, 'Cash'), v.m(v.tendered));
        case 'change':
          if (v.change > 0) _kv(lb(k, 'Change'), v.m(v.change));
        case 'amount_words':
          _text(v.words);
        case 'payment_mode':
          if ((v.values['payment_mode'] ?? '').isNotEmpty)
            _text('Payment Mode : ${v.values['payment_mode']}');
      }
    }
  }

  // void _footer() {
  //   final center = cfg.str('footer_align') != 'left';
  //   for (final l in cfg.strings('footer_lines')) {
  //     _text(l, center: center);
  //   }
  //   final i = v.inv;
  //   if (i.irn != null) {
  //     // an e-invoiced bill must carry its IRN and QR on every print format
  //     out.add(_ruleLine());
  //     _text('IRN: ${i.irn}');
  //     if (i.ackNumber != null) _text('Ack No: ${i.ackNumber}');
  //     if (i.signedQrCode != null) out.add(PrintLine('', qr: i.signedQrCode));
  //   }
  // }

  void _footer() {
    final center = cfg.str('footer_align') != 'left';

    // 1. Shop rules (no exchange, exchange terms...) between two lines
    if (v.blocksAt(kPositionTerms).isNotEmpty) {
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] out.add(PrintLine('-' * chars));
      // ↑↑ [kept from before] end
      out.add(_ruleLine());
      _blocks(kPositionTerms);
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] out.add(PrintLine('-' * chars));
      // ↑↑ [kept from before] end
      out.add(_ruleLine());
    }
    // 2. The fixed footer lines of the design
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // for (final l in cfg.strings('footer_lines')) {
    //   _text(l, center: center);
    // }
    // ↑↑ [kept from before] end
    // Not for designer designs: there, closing text is a custom-lines block
    if (!_designer) {
      for (final l in cfg.strings('footer_lines')) {
        _text(l, center: center);
      }
    }
    // 3. Greetings
    _blocks(kPositionFooter);
    // 4. An e-invoiced bill must carry its IRN and QR on every print format
    final i = v.inv;
    if (i.irn != null) {
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] out.add(PrintLine('-' * chars));
      // ↑↑ [kept from before] end
      out.add(_ruleLine());
      _text('IRN: ${i.irn}');
      if (i.ackNumber != null) _text('Ack No: ${i.ackNumber}');
      if (i.signedQrCode != null) out.add(PrintLine('', qr: i.signedQrCode));
    }
  }

  /// Prints the business's messages for one position. A message may contain several lines.
  void _blocks(String position) {
    for (final b in v.blocksAt(position)) {
      for (final line in b.text.split('\n')) {
        _text(line, bold: b.bold, center: b.center);
      }
    }
  }

  void _qrs() {
    // ↓↓ [kept from before] the QRs were added back to back, so the UPI and
    // the review QR looked like one big QR. Now a blank line separates them.
    // if (v.upiData != null)
    //   out.add(PrintLine('Scan to pay via UPI', qr: v.upiData));
    // for (final q in cfg.specs('footer_qrs')) {
    //   final d = '${q['data'] ?? ''}';
    //   if (d.isNotEmpty) out.add(PrintLine('${q['label'] ?? ''}', qr: d));
    // }
    // ↑↑ [kept from before] end
    var first = true;
    void add(PrintLine l) {
      if (!first) out.add(PrintLine('')); // gap between two QRs
      out.add(l);
      first = false;
    }

    if (v.upiData != null) add(PrintLine('Scan to pay via UPI', qr: v.upiData));
    for (final q in cfg.specs('footer_qrs')) {
      final d = '${q['data'] ?? ''}';
      // if (d.isNotEmpty) add(PrintLine('${q['label'] ?? ''}', qr: d));
      // skip a link that a designer "QR code" block already prints
      if (d.isNotEmpty && !_linkBlockData.contains(d.trim())) {
        add(PrintLine('${q['label'] ?? ''}', qr: d));
      }
    }
  }

  // true = design made in the receipt designer (has custom lines)
  bool _designer = false;

  // Filled in build(): links printed by designer "QR code" blocks
  Set<String> _linkBlockData = {};

  // Link of the Design tab field "QR code at the bottom" ('' if none)
  String get _designTabLink {
    final f = cfg.specs('footer_qrs');
    return f.isEmpty ? '' : '${f.first['data'] ?? ''}'.trim();
  }

  // Link a designer "QR with a link" block prints ('' for UPI blocks).
  // Empty link in the block → uses the Design tab link.
  String _linkOf(String id) {
    final blocks = (cfg.toJson()['qr_blocks'] as Map?) ?? const {};
    final q = Map<String, dynamic>.from((blocks[id] as Map?) ?? const {});
    if ('${q['kind'] ?? 'link'}' == 'upi') return '';
    final own = '${q['data'] ?? ''}'.trim();
    return own.isNotEmpty ? own : _designTabLink;
  }

  // One QR from the designer: {kind: 'upi'|'link', data: link,
  // caption: text with $variables$, size: 's'|'m'|'l'}
  // 'upi' = payment QR for the bill amount (needs a UPI ID);
  // 'link' = any link, e.g. Google review page, website, menu.
  void _qrBlock(String id) {
    final blocks = (cfg.toJson()['qr_blocks'] as Map?) ?? const {};
    final q = Map<String, dynamic>.from((blocks[id] as Map?) ?? const {});
    final kind = '${q['kind'] ?? 'link'}';
    // final data = kind == 'upi' ? v.upiData : '${q['data'] ?? ''}'.trim();
    // Link left empty in the block → the Design tab link is used
    final data = kind == 'upi' ? v.upiData : _linkOf(id);
    if (data == null || data.isEmpty) return; // nothing to print
    final caption = _fill('${q['caption'] ?? ''}') ?? '';
    out.add(PrintLine(caption, qr: data, qrSize: '${q['size'] ?? 'm'}'));
  }
}
