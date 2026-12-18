// Receipt designer (thermal / roll paper), no technical skills needed.
//
// The receipt is a list of blocks, printed top to bottom:
//   • Custom lines – your own text, e.g. "Invoice No: $invoice_no$".
//     Words between $…$ are filled in from the bill (pick them from the list).
//     A line whose variables are all empty is skipped automatically.
//   • Separator ----- / ***** / =====      • Blank line
//   • Business header, Bill title, Bill details, Items, Totals,
//     GST summary, Footer messages, QR codes (ready-made blocks)
// Changes are previewed live with your newest invoice and saved with Save.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/core/interfaces/i_invoice_printer.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/application/print_service.dart';
import 'package:tradeflow/features/invoices/application/template_editor_provider.dart';
import 'package:tradeflow/features/invoices/templates/invoice_view.dart';
import 'package:tradeflow/features/invoices/templates/line_doc.dart';
import 'package:tradeflow/features/invoices/templates/template_config.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'saved_designs_bar.dart';

const _layout = 'receipt';

// Ready-made blocks: section key → name shown to the user
const _fixedBlocks = <String, String>{
  'header': 'Business header (name, address, GSTIN)',
  'title': 'Bill title (TAX INVOICE…)',
  'meta': 'Bill details (number, date…)',
  'items': 'Items',
  'totals': 'Totals',
  'gst_summary': 'GST summary table',
  // 'footer': 'Footer messages',
  'footer': 'Messages tab text (shop rules, greetings)',
  'qr': 'QR codes – all together (old style)',
};

// Blocks every receipt must have
const _required = {'items', 'totals'};

const _ruleChars = ['-', '*', '=', '_', '.', '~'];

String _blockLabel(String s) {
  if (s.startsWith('lines:')) return 'Custom lines';
  if (s.startsWith('qr:')) return 'QR code';
  if (s == 'rule') return 'Separator (default)';
  if (s.startsWith('rule:')) return 'Separator ${s.substring(5) * 8}';
  if (s == 'blank') return 'Blank line';
  return _fixedBlocks[s] ?? s;
}

IconData _blockIcon(String s) {
  if (s.startsWith('lines:')) return Icons.notes;
  if (s.startsWith('qr:')) return Icons.qr_code_2;
  if (s.startsWith('rule')) return Icons.horizontal_rule;
  if (s == 'blank') return Icons.space_bar;
  return switch (s) {
    'items' => Icons.list_alt,
    'totals' => Icons.functions,
    'gst_summary' => Icons.table_chart_outlined,
    'qr' => Icons.qr_code_2,
    _ => Icons.view_agenda_outlined,
  };
}

class ReceiptDesignerScreen extends ConsumerStatefulWidget {
  const ReceiptDesignerScreen({super.key});
  @override
  ConsumerState<ReceiptDesignerScreen> createState() =>
      _ReceiptDesignerScreenState();
}

class _ReceiptDesignerScreenState extends ConsumerState<ReceiptDesignerScreen> {
  late Future<InvoicePrintJob?> _job; // newest invoice, for the preview

  @override
  void initState() {
    super.initState();
    _job = PrintService.latestInvoiceJob(ref);
  }

  TemplateEditorNotifier get _n =>
      ref.read(templateEditorProvider(_layout).notifier);

  // Current list of blocks, as stored in the design
  List<String> _sections(TemplateConfig cfg) {
    final s = cfg.strings('sections');
    return s.isEmpty ? ['header', 'rule', 'meta', 'rule', 'items', 'rule', 'totals', 'footer', 'qr'] : s;
  }

  Map<String, dynamic> _lineBlocks(TemplateConfig cfg) =>
      Map<String, dynamic>.from((cfg.toJson()['line_blocks'] as Map?) ?? const {});

  void _setSections(List<String> s) => _n.set('sections', s);

  Map<String, dynamic> _qrBlocks(TemplateConfig cfg) =>
      Map<String, dynamic>.from((cfg.toJson()['qr_blocks'] as Map?) ?? const {});

  // Edit one QR block: text under it, link (for link QR) and size
  Future<void> _editQr(String id) async {
    final cfg = ref.read(templateEditorProvider(_layout)).config;
    final blocks = _qrBlocks(cfg);
    final q = Map<String, dynamic>.from((blocks[id] as Map?) ?? const {});
    final upi = q['kind'] == 'upi';
    final captionCtrl = TextEditingController(text: '${q['caption'] ?? ''}');
    // final linkCtrl = TextEditingController(text: '${q['data'] ?? ''}');
    // Empty block → start with the link from Design tab "QR code at the bottom"
    final designLinks = cfg.specs('footer_qrs');
    final designLink =
        designLinks.isEmpty ? '' : '${designLinks.first['data'] ?? ''}';
    final linkCtrl = TextEditingController(
        text: '${q['data'] ?? ''}'.trim().isNotEmpty
            ? '${q['data']}'
            : designLink);
    var size = '${q['size'] ?? 'm'}';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(upi ? 'Payment QR (UPI)' : 'QR with a link'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (upi)
                const Text(
                    'Uses the UPI ID in Business settings and the bill amount. Not printed when there is no UPI ID.',
                    style: TextStyle(color: Colors.grey, fontSize: 12))
              else
                TextField(
                  controller: linkCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Link *',
                      hintText: 'https://g.page/r/your-review-link'),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: captionCtrl,
                decoration: const InputDecoration(
                    labelText: 'Text under the QR',
                    hintText: r'e.g. Scan to pay $total$'),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 's', label: Text('Small')),
                  ButtonSegment(value: 'm', label: Text('Medium')),
                  ButtonSegment(value: 'l', label: Text('Large')),
                ],
                selected: {size},
                onSelectionChanged: (v) => setD(() => size = v.first),
              ),
              const SizedBox(height: 8),
              const Text(
                  'Add a Separator or Blank line block above / below to keep two QRs apart.',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Done')),
          ],
        ),
      ),
    );
    if (saved != true) return;
    _n.set('qr_blocks', {
      ...blocks,
      id: {
        'kind': upi ? 'upi' : 'link',
        'data': upi ? '' : linkCtrl.text.trim(),
        'caption': captionCtrl.text,
        'size': size,
      }
    });
  }

  Future<void> _addBlock(TemplateConfig cfg) async {
    final sections = _sections(cfg);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const ListTile(
              title: Text('Add a block',
                  style: TextStyle(fontWeight: FontWeight.bold))),
          ListTile(
              leading: const Icon(Icons.notes),
              title: const Text('Custom lines'),
              subtitle: const Text('Your own text with \$variables\$'),
              onTap: () => Navigator.pop(ctx, 'lines:new')),
          ListTile(
              leading: const Icon(Icons.qr_code_2),
              title: const Text('Payment QR (UPI)'),
              subtitle: const Text('For the bill amount, with your own text'),
              onTap: () => Navigator.pop(ctx, 'qr:new-upi')),
          ListTile(
              leading: const Icon(Icons.reviews_outlined),
              title: const Text('QR with a link'),
              subtitle: const Text('Google review, website, menu…'),
              onTap: () => Navigator.pop(ctx, 'qr:new-link')),
          ListTile(
              leading: const Icon(Icons.horizontal_rule),
              title: const Text('Separator'),
              onTap: () => Navigator.pop(ctx, 'rule:pick')),
          ListTile(
              leading: const Icon(Icons.space_bar),
              title: const Text('Blank line'),
              onTap: () => Navigator.pop(ctx, 'blank')),
          for (final e in _fixedBlocks.entries)
            if (!sections.contains(e.key))
              ListTile(
                  leading: Icon(_blockIcon(e.key)),
                  title: Text(e.value),
                  onTap: () => Navigator.pop(ctx, e.key)),
        ]),
      ),
    );
    if (choice == null) return;
    var key = choice;
    if (choice == 'lines:new') {
      final id = 'b${DateTime.now().millisecondsSinceEpoch}';
      final blocks = _lineBlocks(cfg)
        ..[id] = [
          {'t': '', 'a': 'l'}
        ];
      _n.set('line_blocks', blocks);
      key = 'lines:$id';
    } else if (choice.startsWith('qr:new-')) {
      final id = 'q${DateTime.now().millisecondsSinceEpoch}';
      final upi = choice == 'qr:new-upi';
      _n.set('qr_blocks', {
        ..._qrBlocks(cfg),
        id: {
          'kind': upi ? 'upi' : 'link',
          'caption': upi ? 'Scan to pay via UPI' : 'Scan to review us',
          'data': '',
          'size': 'm',
        }
      });
      key = 'qr:$id';
    } else if (choice == 'rule:pick') {
      final c = await _pickRuleChar();
      if (c == null) return;
      key = 'rule:$c';
    }
    _setSections([...sections, key]);
    if (key.startsWith('lines:') && mounted) {
      await _editLines(key.substring(6));
    }
    if (key.startsWith('qr:') && mounted) {
      await _editQr(key.substring(3));
    }
  }

  Future<String?> _pickRuleChar() => showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Separator style'),
          children: [
            for (final c in _ruleChars)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c),
                child: Text(c * 24,
                    style: const TextStyle(fontFamily: 'monospace')),
              ),
          ],
        ),
      );

  Future<void> _editLines(String id) async {
    final cfg = ref.read(templateEditorProvider(_layout)).config;
    final blocks = _lineBlocks(cfg);
    final current = [
      for (final l in (blocks[id] as List? ?? const []))
        Map<String, dynamic>.from(l as Map)
    ];
    final result = await Navigator.push<List<Map<String, dynamic>>>(
        context,
        MaterialPageRoute(
            builder: (_) => _CustomLinesEditor(initial: current)));
    if (result == null) return;
    _n.set('line_blocks', {...blocks, id: result});
  }

  void _remove(TemplateConfig cfg, int index) {
    final sections = [..._sections(cfg)];
    final removed = sections.removeAt(index);
    _setSections(sections);
    if (removed.startsWith('lines:')) {
      final blocks = _lineBlocks(cfg)..remove(removed.substring(6));
      _n.set('line_blocks', blocks);
    }
    if (removed.startsWith('qr:')) {
      final q = _qrBlocks(cfg)..remove(removed.substring(3));
      _n.set('qr_blocks', q);
    }
  }

  Future<void> _save() async {
    // First save of a new design: ask for a name so it shows in the
    // "My saved designs" list (Design tab and here)
    final editor = ref.read(templateEditorProvider(_layout));
    bool ok;
    if (editor.rowId == null) {
      final ctrl = TextEditingController(text: 'My receipt');
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Name this design'),
          content: TextField(controller: ctrl, autofocus: true, maxLength: 40),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                child: const Text('Save')),
          ],
        ),
      );
      if (name == null || name.isEmpty) return;
      ok = await _n.saveAs(name);
    } else {
      ok = await _n.save();
    }
    ref.invalidate(savedDesignsProvider(_layout));
    // final ok = await _n.save();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'Receipt design "${ref.read(templateEditorProvider(_layout)).name ?? ''}" saved'
            : 'Could not save: ${ref.read(templateEditorProvider(_layout)).error}')));
  }

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(templateEditorProvider(_layout));
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    if (editor.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final cfg = editor.config;
    final sections = _sections(cfg);
    final ruleChar = cfg.str('rule_char').isEmpty ? '-' : cfg.str('rule_char');
    final paper = cfg.integer('paper_mm') == 58 ? 58 : 80;
    final blocks = _lineBlocks(cfg);

    final designer = ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        // Which saved design is open; switch, or save under a new name
        const SavedDesignsBar(layout: _layout),
        const SizedBox(height: 12),
        // ── Paper, separator, GST summary ─────────────────────────────
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 58, label: Text('58 mm')),
              ButtonSegment(value: 80, label: Text('80 mm')),
            ],
            selected: {paper},
            onSelectionChanged: (s) => _n.set('paper_mm', s.first),
          ),
          DropdownButton<String>(
            value: _ruleChars.contains(ruleChar) ? ruleChar : '-',
            items: [
              for (final c in _ruleChars)
                DropdownMenuItem(
                    value: c,
                    child: Text('Separator ${c * 6}',
                        style: const TextStyle(fontFamily: 'monospace'))),
            ],
            onChanged: (c) => _n.set('rule_char', c ?? '-'),
          ),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('GST summary table'),
          subtitle: const Text('Taxable, CGST %, CGST, SGST %, SGST per rate'),
          value: cfg.flag('show_gst_summary') || sections.contains('gst_summary'),
          onChanged: (v) {
            _n.set('show_gst_summary', v);
            if (!v && sections.contains('gst_summary')) {
              _setSections([...sections]..remove('gst_summary'));
            }
          },
        ),
        const Divider(),
        Row(children: [
          Expanded(
              child: Text('Blocks (drag ☰ to reorder)',
                  style: Theme.of(context).textTheme.titleMedium)),
          TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add block'),
              onPressed: () => _addBlock(cfg)),
        ]),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorder: (from, to) {
            final s = [...sections];
            final item = s.removeAt(from);
            s.insert(to > from ? to - 1 : to, item);
            _setSections(s);
          },
          children: [
            for (var i = 0; i < sections.length; i++)
              ListTile(
                key: ValueKey('${sections[i]}-$i'),
                contentPadding: EdgeInsets.zero,
                leading: ReorderableDragStartListener(
                    index: i, child: const Icon(Icons.drag_handle)),
                title: Row(children: [
                  Icon(_blockIcon(sections[i]), size: 18),
                  const SizedBox(width: 8),
                  Flexible(child: Text(_blockLabel(sections[i]))),
                ]),
                subtitle: sections[i].startsWith('qr:')
                    ? Text(() {
                        final q = (_qrBlocks(cfg)[sections[i].substring(3)]
                                as Map?) ??
                            const {};
                        final what = q['kind'] == 'upi'
                            ? 'Payment (UPI)'
                            : ('${q['data'] ?? ''}'.isEmpty
                                ? 'Link not set – tap to add'
                                : '${q['data']}');
                        return '$what · "${q['caption'] ?? ''}"';
                      }(), maxLines: 1, overflow: TextOverflow.ellipsis)
                    : sections[i].startsWith('lines:')
                    ? Text(
                        [
                          for (final l in (blocks[sections[i].substring(6)] as List? ?? const []))
                            '${(l as Map)['t'] ?? ''}'
                        ].where((t) => t.isNotEmpty).take(2).join(' / '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)
                    : null,
                onTap: sections[i].startsWith('lines:')
                    ? () => _editLines(sections[i].substring(6))
                    : sections[i].startsWith('qr:')
                        ? () => _editQr(sections[i].substring(3))
                        : null,
                trailing: _required.contains(sections[i])
                    ? const Tooltip(
                        message: 'Always printed', child: Icon(Icons.lock_outline, size: 18))
                    : IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _remove(cfg, i)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
            'Tip: start from Design → "Restaurant receipt" to get a ready layout like your sample bill, then change it here.',
            style: TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );

    final preview = FutureBuilder<InvoicePrintJob?>(
      future: _job,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final job = snap.data;
        if (job == null) {
          return const Center(
              child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Create one invoice to see the preview.',
                      textAlign: TextAlign.center)));
        }
        // Same engine as the real print; messages come from print_prefs
        final design = TemplateConfig(_layout, {
          ...editor.overrides,
          'text_blocks': biz?.printPrefs['text_blocks'] ?? const [],
          'hide_bundle_items': biz?.printPrefs['hide_bundle_items'] == true,
        });
        List<PrintLine> lines;
        try {
          final view = InvoiceView.build(job, design);
          lines = LineDocBuilder(view, design, chars: paper == 58 ? 32 : 48)
              .build();
        } catch (e) {
          return Center(child: Text('Preview error: $e'));
        }
        return _PaperPreview(lines: lines, chars: paper == 58 ? 32 : 48);
      },
    );

    return Scaffold(
      appBar: CustomAppBar(
          title: editor.name == null
              ? 'Receipt designer'
              : 'Receipt designer · ${editor.name}',
          actions: [
        IconButton(
            tooltip: 'Refresh preview',
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                setState(() => _job = PrintService.latestInvoiceJob(ref))),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilledButton(
              onPressed: editor.saving ? null : _save,
              child: Text(editor.dirty ? 'Save *' : 'Save')),
        ),
      ]),
      // Side by side on wide screens, stacked on phones
      body: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 900) {
          return Row(children: [
            Expanded(child: designer),
            const VerticalDivider(width: 1),
            SizedBox(width: 420, child: preview),
          ]);
        }
        return Column(children: [
          Expanded(flex: 5, child: designer),
          const Divider(height: 1),
          Expanded(flex: 4, child: preview),
        ]);
      }),
    );
  }
}

// Shows printed lines on a paper-looking strip in a monospace font
class _PaperPreview extends StatelessWidget {
  final List<PrintLine> lines;
  final int chars;
  const _PaperPreview({required this.lines, required this.chars});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade200,
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.all(8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final l in lines)
                  if (l.qr != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: SizedBox(
                        width: chars * 7.2,
                        child: Column(children: [
                          Icon(Icons.qr_code_2,
                              size: l.qrSize == 's'
                                  ? 44
                                  : l.qrSize == 'l'
                                      ? 96
                                      : 64),
                          if (l.text.isNotEmpty)
                            Text(l.text,
                                style: const TextStyle(
                                    fontFamily: 'monospace', fontSize: 12)),
                        ]),
                      ),
                    )
                  else
                    Text(
                      l.text.isEmpty ? ' ' : l.text,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: l.big ? 24 : 12,
                        fontWeight: l.bold ? FontWeight.bold : FontWeight.normal,
                        height: 1.25,
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Editor for one block of custom lines ─────────────────────────────────
class _CustomLinesEditor extends StatefulWidget {
  final List<Map<String, dynamic>> initial;
  const _CustomLinesEditor({required this.initial});
  @override
  State<_CustomLinesEditor> createState() => _CustomLinesEditorState();
}

class _CustomLinesEditorState extends State<_CustomLinesEditor> {
  late List<Map<String, dynamic>> _lines;
  final List<TextEditingController> _left = [];
  final List<TextEditingController> _right = [];
  TextEditingController? _focused; // where "Insert variable" types

  @override
  void initState() {
    super.initState();
    _lines = [for (final l in widget.initial) {...l}];
    if (_lines.isEmpty) _lines.add({'t': '', 'a': 'l'});
    for (final l in _lines) {
      _left.add(TextEditingController(text: '${l['t'] ?? ''}'));
      _right.add(TextEditingController(text: '${l['r'] ?? ''}'));
    }
  }

  @override
  void dispose() {
    for (final c in [..._left, ..._right]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addLine() => setState(() {
        _lines.add({'t': '', 'a': 'l'});
        _left.add(TextEditingController());
        _right.add(TextEditingController());
      });

  void _removeLine(int i) => setState(() {
        _lines.removeAt(i);
        _left.removeAt(i).dispose();
        _right.removeAt(i).dispose();
      });

  // Puts $key$ at the cursor of the last text field you tapped
  Future<void> _insertVariable() async {
    final target = _focused ?? (_left.isNotEmpty ? _left.last : null);
    if (target == null) return;
    final key = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (_, sc) => ListView(controller: sc, children: [
          const ListTile(
              title: Text('Insert a value from the bill',
                  style: TextStyle(fontWeight: FontWeight.bold))),
          for (final e in kDesignerVariables.entries)
            ListTile(
              dense: true,
              title: Text(e.value),
              subtitle: Text('\$${e.key}\$'),
              onTap: () => Navigator.pop(ctx, e.key),
            ),
        ]),
      ),
    );
    if (key == null) return;
    final token = '\$$key\$';
    final sel = target.selection;
    final text = target.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    target.value = TextEditingValue(
      text: text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
  }

  List<Map<String, dynamic>> _result() => [
        for (var i = 0; i < _lines.length; i++)
          {
            't': _left[i].text,
            if (_right[i].text.trim().isNotEmpty) 'r': _right[i].text,
            'a': _lines[i]['a'] ?? 'l',
            if (_lines[i]['b'] == true) 'b': true,
            if (_lines[i]['big'] == true) 'big': true,
          }
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar(title: 'Custom lines', actions: [
        IconButton(
            tooltip: 'Insert variable',
            icon: const Icon(Icons.data_object),
            onPressed: _insertVariable),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilledButton(
              onPressed: () => Navigator.pop(context, _result()),
              child: const Text('Done')),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _addLine,
          icon: const Icon(Icons.add),
          label: const Text('Add line')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          const Text(
              'Type text, and tap { } to insert a value such as \$invoice_no\$. '
              'Fill "Right side" to print two columns (e.g. Date … Time). '
              'An empty line prints a blank line.',
              style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 12),
          for (var i = 0; i < _lines.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Row(children: [
                    Text('Line ${i + 1}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const Spacer(),
                    IconButton(
                        tooltip: 'Delete line',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _removeLine(i)),
                  ]),
                  Focus(
                    onFocusChange: (f) {
                      if (f) _focused = _left[i];
                    },
                    child: TextField(
                      controller: _left[i],
                      decoration: const InputDecoration(
                          labelText: 'Text',
                          hintText: r'e.g. Invoice No: $invoice_no$',
                          border: OutlineInputBorder(),
                          isDense: true),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Focus(
                    onFocusChange: (f) {
                      if (f) _focused = _right[i];
                    },
                    child: TextField(
                      controller: _right[i],
                      decoration: const InputDecoration(
                          labelText: 'Right side (optional)',
                          hintText: r'e.g. Time: $time$',
                          border: OutlineInputBorder(),
                          isDense: true),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'l', icon: Icon(Icons.format_align_left)),
                        ButtonSegment(value: 'c', icon: Icon(Icons.format_align_center)),
                        ButtonSegment(value: 'r', icon: Icon(Icons.format_align_right)),
                      ],
                      selected: {'${_lines[i]['a'] ?? 'l'}'},
                      onSelectionChanged: (s) =>
                          setState(() => _lines[i]['a'] = s.first),
                    ),
                    FilterChip(
                        label: const Text('Bold'),
                        selected: _lines[i]['b'] == true,
                        onSelected: (v) => setState(() => _lines[i]['b'] = v)),
                    FilterChip(
                        label: const Text('Large'),
                        selected: _lines[i]['big'] == true,
                        onSelected: (v) =>
                            setState(() => _lines[i]['big'] = v)),
                  ]),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
