// Admin → Number Ranges → DOCUMENTS (R-40, D-56)
// One card per numbered document. Tap to set:
//   prefix · format (ready-made or own, with fiscal year if wanted)
//   reset (fiscal year / calendar year / month / never) · next number
// Live preview; tax invoices and credit notes are checked against the
// 16-character GST limit. The fiscal year comes from Business settings.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/document_numbering.dart';
import '../../../core/utils/fiscal_calendar.dart';
import '../../../shared/widgets/responsive_fields.dart';

class _DocData {
  final FiscalCalendar fc;
  final Map<DocNumberType, DocNumberRange> ranges;
  final Map<DocNumberType, int> next;
  const _DocData(this.fc, this.ranges, this.next);
}

final _docRangesProvider =
    FutureProvider.autoDispose.family<_DocData, String>((ref, bizId) async {
  final fc = await DocumentNumbering.fiscalOf(bizId);
  final ranges = await DocumentNumbering.ranges(bizId);
  final next = <DocNumberType, int>{
    for (final e in ranges.entries)
      e.key: await DocumentNumbering.peekNext(e.value, fc)
  };
  return _DocData(fc, ranges, next);
});

class DocumentRangesSection extends ConsumerWidget {
  final String businessId;
  const DocumentRangesSection({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_docRangesProvider(businessId));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(
          padding: EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text('Documents',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
      async.when(
        loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator())),
        error: (e, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Could not load document ranges: $e')),
        data: (d) => Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                  'Fiscal year ${d.fc.label(DateTime.now(), long: true)} '
                  '(starts in ${_monthName(d.fc.startMonth)} – change it in Manage Businesses).',
                  style: const TextStyle(fontSize: 12, color: Colors.grey))),
          for (final t in DocNumberType.values)
            Card(
                child: ListTile(
                    leading: const Icon(Icons.numbers),
                    title: Text(t.label),
                    subtitle: Text(
                        'Next: ${d.ranges[t]!.build(d.fc, DateTime.now(), d.next[t]!)}'
                        ' · ${kNumberingResets[d.ranges[t]!.reset]?.toLowerCase() ?? ''} reset'
                        '${d.ranges[t]!.saved ? '' : ' · default'}'),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () async {
                      final saved = await showDialog<bool>(
                          context: context,
                          builder: (_) => _DocRangeDialog(
                              range: d.ranges[t]!,
                              fc: d.fc,
                              currentNext: d.next[t]!));
                      if (saved == true) {
                        ref.invalidate(_docRangesProvider(businessId));
                      }
                    })),
        ]),
      ),
    ]);
  }
}

String _monthName(int m) => const [
      'January', 'February', 'March', 'April', 'May', 'June', 'July',
      'August', 'September', 'October', 'November', 'December'
    ][(m - 1).clamp(0, 11)];

class _DocRangeDialog extends StatefulWidget {
  final DocNumberRange range;
  final FiscalCalendar fc;
  final int currentNext;
  const _DocRangeDialog(
      {required this.range, required this.fc, required this.currentNext});
  @override
  State<_DocRangeDialog> createState() => _DocRangeDialogState();
}

class _DocRangeDialogState extends State<_DocRangeDialog> {
  late final _prefix = TextEditingController(text: widget.range.prefix);
  late final _format = TextEditingController(text: widget.range.format);
  late final _next =
      TextEditingController(text: widget.currentNext.toString());
  late String _reset = widget.range.reset;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _prefix.dispose();
    _format.dispose();
    _next.dispose();
    super.dispose();
  }

  DocNumberRange get _edited => widget.range.copyWith(
      prefix: _prefix.text.trim(), format: _format.text.trim(), reset: _reset);

  int get _nextNo => int.tryParse(_next.text) ?? 0;

  Future<void> _save() async {
    final r = _edited;
    final problem = r.validate(widget.fc);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final resetChanged = r.reset != widget.range.reset;
    // the next number may go up, not down (numbers already given stay unique);
    // after a reset change the new period starts on its own counter
    if (!resetChanged && _nextNo < widget.currentNext) {
      setState(() => _error =
          'The next number cannot be lower than ${widget.currentNext}.');
      return;
    }
    if (_nextNo < 1) {
      setState(() => _error = 'Enter 1 or more.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await DocumentNumbering.saveRange(r);
      if (resetChanged || _nextNo != widget.currentNext) {
        final current = await DocumentNumbering.peekNext(r, widget.fc);
        if (_nextNo > current) {
          await DocumentNumbering.setNext(r, widget.fc, _nextNo);
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = 'Could not save: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _nextNo < 1
        ? '-'
        : _edited.build(widget.fc, DateTime.now(), _nextNo);
    final tooLong =
        widget.range.type.gst && preview.length > kGstNumberMaxLength;
    return AlertDialog(
      title: Text(widget.range.type.label),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResponsiveFields(children: [
                  TextField(
                      controller: _prefix,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'Prefix'),
                      onChanged: (_) => setState(() {})),
                  DropdownButtonFormField<String>(
                      value: _reset,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Start again at 1'),
                      items: [
                        for (final e in kNumberingResets.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) =>
                          setState(() => _reset = v ?? 'fiscal_year')),
                  FullWidthField(
                      child: TextField(
                          controller: _format,
                          decoration: const InputDecoration(
                              labelText: 'Format',
                              helperText:
                                  '{PREFIX} {FY} 26-27 · {FY_LONG} 2026-27 · {YEAR} · {MONTH} · {SEQ:4} 0001'),
                          onChanged: (_) => setState(() {}))),
                  FullWidthField(
                      child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final e in kDocNumberFormats.entries)
                      ActionChip(
                          label: Text(e.value,
                              style: const TextStyle(fontSize: 12)),
                          onPressed: () =>
                              setState(() => _format.text = e.key)),
                  ])),
                  TextField(
                      controller: _next,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                          labelText: 'Next number (this period)',
                          helperText: 'Now ${widget.currentNext}'),
                      onChanged: (_) => setState(() {})),
                ]),
                const SizedBox(height: 12),
                Text('Next document: $preview',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: tooLong ? Colors.red : null)),
                if (widget.range.type.gst)
                  Text(
                      'GST rule: at most $kGstNumberMaxLength characters, unique per fiscal year.',
                      style: const TextStyle(fontSize: 11, color: Colors.grey)),
                if (_reset != widget.range.reset)
                  const Text(
                      'Changing the reset starts a new counter (at 1, or the next number above).',
                      style: TextStyle(fontSize: 11, color: Colors.orange)),
                if (_error != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!,
                          style: const TextStyle(color: Colors.red))),
              ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save')),
      ],
    );
  }
}
