import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/features/invoices/application/print_service.dart';

class DetailsTab extends ConsumerStatefulWidget {
  const DetailsTab({super.key});
  @override
  ConsumerState<DetailsTab> createState() => _DetailsTabState();
}

class _DetailsTabState extends ConsumerState<DetailsTab> {
  late final TextEditingController _bank, _account, _ifsc, _branch;
  final List<({TextEditingController label, TextEditingController value})>
      _ids = [];
  int _roundStep = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final biz = ref.read(activeBusinessProvider).asData?.value;
    _bank = TextEditingController(text: biz?.bankName ?? '');
    _account = TextEditingController(text: biz?.bankAccountNo ?? '');
    _ifsc = TextEditingController(text: biz?.bankIfsc ?? '');
    _branch = TextEditingController(text: biz?.bankBranch ?? '');
    _roundStep = biz?.roundOffStep ?? 0;
    for (final e in (biz?.extraIds ?? const <Map<String, dynamic>>[])) {
      _ids.add((
        label: TextEditingController(text: '${e['label'] ?? ''}'),
        value: TextEditingController(text: '${e['value'] ?? ''}')
      ));
    }
  }

  @override
  void dispose() {
    for (final c in [_bank, _account, _ifsc, _branch]) {
      c.dispose();
    }
    for (final r in _ids) {
      r.label.dispose();
      r.value.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (biz == null) return;
    String? clean(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    setState(() => _saving = true);
    final ok = await PrintService.saveBusiness(
        context,
        ref,
        biz.copyWith(
          bankName: clean(_bank),
          bankAccountNo: clean(_account),
          bankIfsc: clean(_ifsc),
          bankBranch: clean(_branch),
          roundOffStep: _roundStep,
          extraIds: [
            for (final r in _ids)
              if (r.label.text.trim().isNotEmpty &&
                  r.value.text.trim().isNotEmpty)
                {'label': r.label.text.trim(), 'value': r.value.text.trim()}
          ],
        ));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok)
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Saved.')));
  }

  Widget _field(TextEditingController c, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
          controller: c,
          decoration: InputDecoration(
              labelText: label, border: const OutlineInputBorder())));

  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleMedium;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Bank details', style: heading),
      const SizedBox(height: 8),
      _field(_bank, 'Bank name'),
      _field(_account, 'Account number'),
      _field(_ifsc, 'IFSC code'),
      _field(_branch, 'Branch'),
      const Divider(height: 32),
      Text('Licence and registration numbers', style: heading),
      const Text(
          'FSSAI, drug licence (DL), CIN, store id... They print under the business address.',
          style: TextStyle(fontSize: 12, color: Colors.grey)),
      const SizedBox(height: 8),
      for (var i = 0; i < _ids.length; i++)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(
                  flex: 2,
                  child: TextField(
                      controller: _ids[i].label,
                      decoration: const InputDecoration(
                          labelText: 'Name, e.g. FSSAI',
                          isDense: true,
                          border: OutlineInputBorder()))),
              const SizedBox(width: 8),
              Expanded(
                  flex: 3,
                  child: TextField(
                      controller: _ids[i].value,
                      decoration: const InputDecoration(
                          labelText: 'Number',
                          isDense: true,
                          border: OutlineInputBorder()))),
              IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _ids.removeAt(i))),
            ])),
      TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add a number'),
          onPressed: () => setState(() => _ids.add((
                label: TextEditingController(),
                value: TextEditingController()
              )))),
      const Divider(height: 32),
      Text('Rounding the bill total', style: heading),
      const SizedBox(height: 8),
      DropdownButtonFormField<int>(
          value: _roundStep,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 0, child: Text('Off: exact amount')),
            DropdownMenuItem(value: 10, child: Text('Nearest 10 paise')),
            DropdownMenuItem(value: 50, child: Text('Nearest 50 paise')),
            DropdownMenuItem(value: 100, child: Text('Nearest rupee')),
          ],
          onChanged: (v) => setState(() => _roundStep = v ?? 0)),
      const SizedBox(height: 4),
      const Text(
          'The round-off shows as its own line on the bill. Tax is never rounded.',
          style: TextStyle(fontSize: 12, color: Colors.grey)),
      const SizedBox(height: 24),
      FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const CircularProgressIndicator()
              : const Text('Save details')),
      const SizedBox(height: 8),
      const Text('The UPI ID is in Business settings.',
          style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]);
  }
}
