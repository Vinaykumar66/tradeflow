import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/invoices/application/template_editor_provider.dart';
import 'package:tradeflow/features/invoices/templates/template_config.dart';
import 'receipt_designer_screen.dart';
import 'saved_designs_bar.dart';

// Ready-made starting points, per layout
const _presetsByLayout = {
  'a4_tax_invoice': {
    'tally_a4_upi': 'Style 1, with UPI QR',
    'tally_a4_logo': 'Style 2, with logo and ship-to'
  },
  'receipt': {
    'receipt_retail': 'Retail receipt',
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] 'receipt_pharmacy': 'Pharmacy receipt'
    // ↑↑ [kept from before] end
    'receipt_pharmacy': 'Pharmacy receipt',
    'receipt_restaurant': 'Restaurant receipt (with GST summary)'
  },
  'text_grid': {'grid_pharmacy': 'Dot matrix pharmacy bill'},
};

// Optional item columns on the A4 bill. Serial no, name, quantity and amount are always printed.
const _optionalColumns = [
  ('hsn', 'HSN / SAC'),
  ('batch', 'Batch'),
  ('expiry', 'Expiry'),
  ('gst_rate', 'GST rate'),
  ('mrp', 'MRP'),
  ('rate_incl', 'Rate incl. tax'),
  ('rate', 'Rate excl. tax'),
  ('per', 'Unit'),
  ('disc', 'Discount %'),
];

// Puts the chosen columns in the right order
List<String> _columnsFor(Set<String> chosen) => [
      'sl',
      'name',
      for (final c in ['hsn', 'batch', 'expiry', 'gst_rate'])
        if (chosen.contains(c)) c,
      'qty',
      for (final c in ['mrp', 'rate_incl', 'rate', 'per', 'disc'])
        if (chosen.contains(c)) c,
      'amount',
    ];

/// A, Receipt or Dot matrix. Used by the Design and Preview tabs.
class LayoutPicker extends StatelessWidget {
  final String layout;
  final ValueChanged<String> onChanged;
  const LayoutPicker(
      {super.key, required this.layout, required this.onChanged});

  @override
  Widget build(BuildContext context) =>
      SegmentedButton<String>(segments: const [
        ButtonSegment(
            value: 'a4_tax_invoice',
            label: Text('A4'),
            icon: Icon(Icons.description_outlined)),
        ButtonSegment(
            value: 'receipt',
            label: Text('Receipt'),
            icon: Icon(Icons.receipt_long_outlined)),
        ButtonSegment(
            value: 'text_grid',
            label: Text('Dot matrix'),
            icon: Icon(Icons.table_rows_outlined)),
      ], selected: {
        layout
      }, onSelectionChanged: (s) => onChanged(s.first));
}

class DesignTab extends ConsumerWidget {
  final String layout;
  final ValueChanged<String> onLayoutChanged;
  const DesignTab(
      {super.key, required this.layout, required this.onLayoutChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(templateEditorProvider(layout));
    final notifier = ref.read(templateEditorProvider(layout).notifier);
    final design = editor.config;
    if (editor.loading) return const Center(child: CircularProgressIndicator());

    // Two tiny helpers keep the lists below easy to read
    Widget toggle(String key, String title, [String? hint]) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: hint == null ? null : Text(hint),
        value: design.flag(key),
        onChanged: (v) => notifier.set(key, v));

    Widget textField(String key, String label, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
            key: ValueKey(
                '$layout-$key-${editor.version}'), // redraws after a preset or paste
            initialValue: design.str(key),
            maxLines: lines,
            decoration: InputDecoration(
                labelText: label, border: const OutlineInputBorder()),
            onChanged: (v) => notifier.set(key, v)));

    Widget heading(String t) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium));

    void snack(String m) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

    final chosenColumns = design.strings('columns').toSet();
    final copyLabels = design.strings('copy_labels');
    final qrLinks = design.specs('footer_qrs');

    return ListView(padding: const EdgeInsets.all(16), children: [
      LayoutPicker(layout: layout, onChanged: onLayoutChanged),
      const SizedBox(height: 16),
      // Named designs: pick one to use, or save the current one under a name
      SavedDesignsBar(layout: layout),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
          value: null,
          isExpanded: true,
          decoration: const InputDecoration(
              labelText: 'Start from a ready-made design',
              border: OutlineInputBorder()),
          items: [
            for (final e in _presetsByLayout[layout]!.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))
          ],
          onChanged: (key) {
            if (key != null) notifier.applyPreset(key);
          }),

      // ───────────── A4 ─────────────
      if (layout == 'a4_tax_invoice') ...[
        heading('Page'),
        textField('title', 'Title at the top (for tax invoices)'),
        toggle('show_logo', 'Show the business logo'),
        toggle('show_upi_qr', 'Show the UPI payment QR',
            'Needs a UPI ID in Business settings'),
        toggle('show_bank_details', 'Show bank details'),
        toggle('show_hsn_summary', 'Show the HSN / tax summary table'),
        toggle('show_tax_in_words', 'Show the tax amount in words'),
        toggle('show_total_qty', 'Show the total quantity'),
        toggle('show_seal_box',
            "Show a box for the customer's seal and signature"),
        toggle('show_ship_to', 'Show a separate ship-to address'),
        toggle('show_place_of_supply', 'Show the place of supply'),
        toggle(
            'terms_in_header',
            'Print terms & conditions in Header, under the reference fields',
            'Off: they are printed in a box above the signature instead'),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show the reference fields'),
            subtitle: const Text(
                "Delivery note, buyer's order no, dispatch details..."),
            value: design.strings('header_fields').isNotEmpty,
            onChanged: (on) => notifier.set(
                'header_fields', on ? kVinA4['header_fields'] : <String>[])),
        heading('Item columns'),
        Wrap(spacing: 8, children: [
          for (final c in _optionalColumns)
            FilterChip(
                label: Text(c.$2),
                selected: chosenColumns.contains(c.$1),
                onSelected: (on) {
                  final next = {...chosenColumns}..remove(c.$1);
                  if (on) next.add(c.$1);
                  notifier.set('columns', _columnsFor(next));
                }),
        ]),
        heading('Wording'),
        textField('declaration', 'Declaration', lines: 3),
        textField('footer', 'Line at the very bottom'),
        textField('round_off_label', 'Label for the round-off line'),
        heading('Copies'),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Print several labelled copies'),
            subtitle:
                const Text('One page per copy, e.g. Original and Duplicate'),
            value: copyLabels.isNotEmpty,
            onChanged: (on) => notifier.set(
                'copy_labels',
                on
                    ? [
                        'Original for Recipient',
                        'Duplicate for Transporter',
                        'Triplicate for Supplier'
                      ]
                    : <String>[])),
        if (copyLabels.isNotEmpty)
          TextFormField(
              key: ValueKey('copies-${editor.version}'),
              initialValue: copyLabels.join('\n'),
              maxLines: 4,
              decoration: const InputDecoration(
                  labelText: 'One copy name per line',
                  border: OutlineInputBorder()),
              onChanged: (v) => notifier.set('copy_labels',
                  v.split('\n').where((l) => l.trim().isNotEmpty).toList())),
      ],

      // ───────────── Receipt ─────────────
      if (layout == 'receipt') ...[
        // No-code designer: own header lines, separators, $variables$, order
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.design_services_outlined),
          label: const Text('Open receipt designer'),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const ReceiptDesignerScreen())),
        ),
        heading('Paper'),
        SegmentedButton<int>(segments: const [
          ButtonSegment(value: 58, label: Text('58 mm')),
          ButtonSegment(value: 80, label: Text('80 mm'))
        ], selected: {
          design.integer('paper_mm') == 58 ? 58 : 80
        }, onSelectionChanged: (s) => notifier.set('paper_mm', s.first)),
        heading('Header'),
        SegmentedButton<String>(segments: const [
          ButtonSegment(value: 'center', label: Text('Centred')),
          ButtonSegment(value: 'left', label: Text('Left'))
        ], selected: {
          design.str('header_align') == 'left' ? 'left' : 'center'
        }, onSelectionChanged: (s) => notifier.set('header_align', s.first)),
        toggle('header_ids', 'Show licence numbers (FSSAI, DL no...)',
            'Entered in the Details tab'),
        toggle('show_upi_qr', 'Show the UPI payment QR'),
        heading('QR code at the bottom'),
        TextFormField(
            key: ValueKey('qr-${editor.version}'),
            initialValue:
                qrLinks.isEmpty ? '' : '${qrLinks.first['data'] ?? ''}',
            decoration: const InputDecoration(
                labelText: 'Link to show as a QR (website, Google review...)',
                border: OutlineInputBorder()),
            // ↓↓ [kept from before] old code, replaced below – safe to delete later
            // onChanged: (v) => notifier.set(
            //     'footer_qrs',
            //     v.trim().isEmpty
            //         ? <Map<String, String>>[]
            //         : [
            //             {'data': v.trim(), 'label': 'Scan me'}
            //           ])),
            // ↑↑ [kept from before] end
            // Keeps the text typed below (was always reset to 'Scan me')
            onChanged: (v) => notifier.set(
                'footer_qrs',
                v.trim().isEmpty
                    ? <Map<String, String>>[]
                    : [
                        {
                          'data': v.trim(),
                          'label': qrLinks.isEmpty
                              ? 'Scan me'
                              : '${qrLinks.first['label'] ?? 'Scan me'}'
                        }
                      ])),
        // Text printed under this QR
        if (qrLinks.isNotEmpty) ...[
          const SizedBox(height: 8),
          TextFormField(
              key: ValueKey('qr-label-${editor.version}'),
              initialValue: '${qrLinks.first['label'] ?? 'Scan me'}',
              decoration: const InputDecoration(
                  labelText: 'Text under the QR',
                  hintText: 'Scan to review us',
                  border: OutlineInputBorder()),
              onChanged: (v) => notifier.set('footer_qrs', [
                    {'data': '${qrLinks.first['data'] ?? ''}', 'label': v}
                  ])),
        ],
      ],

      // ───────────── Dot matrix ─────────────
      if (layout == 'text_grid') ...[
        heading('Paper'),
        SegmentedButton<int>(segments: const [
          ButtonSegment(value: 80, label: Text('80 columns')),
          ButtonSegment(value: 96, label: Text('96 columns')),
          ButtonSegment(value: 132, label: Text('132 columns'))
        ], selected: {
          design.integer('grid_chars')
        }, onSelectionChanged: (s) => notifier.set('grid_chars', s.first)),
        toggle('header_ids', 'Show licence numbers (FSSAI, DL no...)'),
      ],

      const Divider(height: 40),
      if (editor.error != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child:
                Text(editor.error!, style: const TextStyle(color: Colors.red))),
      FilledButton.icon(
          icon: editor.saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: Text(editor.dirty ? 'Save design' : 'Saved'),
          onPressed: (!editor.dirty || editor.saving)
              ? null
              : () async {
                  if (await notifier.save())
                    snack('Design saved. It applies to new invoices.');
                  // keep the "My saved designs" list up to date
                  ref.invalidate(savedDesignsProvider(layout));
                }),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        TextButton.icon(
            icon: const Icon(Icons.restart_alt),
            label: const Text('Reset to standard'),
            onPressed: notifier.resetToDefault),
        TextButton.icon(
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy this design'),
            onPressed: () async {
              await Clipboard.setData(
                  ClipboardData(text: jsonEncode(editor.overrides)));
              snack('Copied. Paste it into another business to reuse it.');
            }),
        TextButton.icon(
            icon: const Icon(Icons.paste_outlined),
            label: const Text('Paste a design'),
            onPressed: () async {
              final text = (await Clipboard.getData('text/plain'))?.text ?? '';
              try {
                final map = Map<String, dynamic>.from(jsonDecode(text) as Map);
                if (map['layout'] != null && map['layout'] != layout) {
                  snack('That design is for a different layout.');
                  return;
                }
                notifier.replaceAll(map);
              } catch (_) {
                snack('The clipboard does not hold a design.');
              }
            }),
      ]),
    ]);
  }
}
