import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';

import '../../../core/utils/master_code.dart';
import '../application/master_number_range_providers.dart';
import '../data/master_number_range.dart';
import 'master_code_field.dart';
import 'document_ranges_section.dart';

class NumberRangesScreen extends ConsumerWidget {
  const NumberRangesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // activeBusinessProvider is an async provider of the business model
    // with an `id` field. If this line does not compile, send me its declaration.
    final String? businessId =
        ref.watch(activeBusinessProvider).asData?.value?.id;

    return Scaffold(
      appBar: const CustomAppBar(title: 'Number Ranges'),
      body: businessId == null
          ? const Center(child: Text('No active business'))
          : _RangesList(businessId: businessId),
    );
  }
}

class _RangesList extends ConsumerWidget {
  const _RangesList({required this.businessId});

  final String businessId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rangesAsync = ref.watch(masterNumberRangesProvider(businessId));

    return rangesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Could not load: $error')),
      data: (ranges) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Masters (customer / vendor / product codes)
            const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: Text('Masters',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
            for (final type in MasterEntityType.values)
              _RangeCard(
                  businessId: businessId, type: type, range: ranges[type]),
            // R-40: every numbered document (invoice, PO, SO, GR, bill …)
            DocumentRangesSection(businessId: businessId),
          ],
        );
      },
    );
  }
}

class _RangeCard extends StatelessWidget {
  const _RangeCard(
      {required this.businessId, required this.type, required this.range});

  final String businessId;
  final MasterEntityType type;
  final MasterNumberRange? range; // null = not set up yet

  @override
  Widget build(BuildContext context) {
    final current = range;

    final String subtitle;
    if (current == null) {
      subtitle = 'Not set up';
    } else if (current.mode == MasterCodeMode.auto) {
      subtitle = 'Auto · Next code: ${current.previewCode}';
    } else {
      subtitle = 'Manual · User types the code';
    }

    return Card(
      child: ListTile(
        title: Text(type.label),
        subtitle: Text(subtitle),
        leading:
            Icon(current?.isLocked == true ? Icons.lock_outline : Icons.tag),
        trailing: const Icon(Icons.edit_outlined),
        onTap: () {
          showDialog<void>(
            context: context,
            builder: (_) => _RangeEditorDialog(
              initial: current ?? MasterNumberRange.defaults(businessId, type),
            ),
          );
        },
      ),
    );
  }
}

class _RangeEditorDialog extends ConsumerStatefulWidget {
  const _RangeEditorDialog({required this.initial});

  final MasterNumberRange initial;

  @override
  ConsumerState<_RangeEditorDialog> createState() => _RangeEditorDialogState();
}

class _RangeEditorDialogState extends ConsumerState<_RangeEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late MasterCodeMode _mode;
  late final TextEditingController _prefixController;
  late final TextEditingController _padController;
  late final TextEditingController _nextController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initial.mode;
    _prefixController = TextEditingController(text: widget.initial.prefix);
    _padController =
        TextEditingController(text: widget.initial.padLength.toString());
    _nextController =
        TextEditingController(text: widget.initial.nextNumber.toString());
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _padController.dispose();
    _nextController.dispose();
    super.dispose();
  }

  int get _padLength => int.tryParse(_padController.text) ?? 0;
  int get _nextNumber => int.tryParse(_nextController.text) ?? 0;

  /// Live example shown under the fields.
  String get _preview {
    if (_padLength < 1 || _nextNumber < 1) return '-';
    return MasterCode.buildAutoCode(
        _prefixController.text, _nextNumber, _padLength);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final updated = widget.initial.copyWith(
      mode: _mode,
      prefix: MasterCode.normalize(_prefixController.text),
      padLength: _padLength,
      nextNumber: _nextNumber,
    );

    try {
      await ref.read(masterNumberRangeRepositoryProvider).saveRange(updated);
      ref.invalidate(masterNumberRangesProvider(updated.businessId));
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${updated.entityType.label} number range saved')),
      );
    } on PostgrestException catch (e) {
      // Messages from the DB guards, e.g. "Mode for customer is fixed once codes exist"
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = widget.initial.isLocked;
    final isAuto = _mode == MasterCodeMode.auto;

    return AlertDialog(
      title: Text('${widget.initial.entityType.label} codes'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          onChanged: () => setState(() {}), // refresh preview
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Mode
              SegmentedButton<MasterCodeMode>(
                segments: const [
                  ButtonSegment(
                      value: MasterCodeMode.auto, label: Text('Auto')),
                  ButtonSegment(
                      value: MasterCodeMode.manual, label: Text('Manual')),
                ],
                selected: {_mode},
                onSelectionChanged: locked
                    ? null // fixed after first code
                    : (selection) => setState(() => _mode = selection.first),
              ),
              if (locked)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Mode is fixed because codes already exist.'),
                ),
              const SizedBox(height: 16),

              // Auto-only settings
              if (isAuto) ...[
                TextFormField(
                  controller: _prefixController,
                  decoration: const InputDecoration(
                    labelText: 'Prefix',
                    hintText: 'e.g. CUST or CUST-',
                  ),
                  inputFormatters: masterCodeInputFormatters,
                  validator: (value) =>
                      MasterCode.validatePrefix(value ?? '', _padLength),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _padController,
                  decoration:
                      const InputDecoration(labelText: 'Number of digits'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (value) {
                    final pad = int.tryParse(value ?? '');
                    if (pad == null || pad < 1 || pad > MasterCode.maxLength) {
                      return 'Enter 1 to ${MasterCode.maxLength}';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nextController,
                  decoration: const InputDecoration(labelText: 'Next number'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (value) {
                    final next = int.tryParse(value ?? '');
                    if (next == null || next < 1) return 'Enter 1 or more';
                    if (locked && next < widget.initial.nextNumber) {
                      return 'Cannot go below ${widget.initial.nextNumber}';
                    }
                    final code = MasterCode.buildAutoCode(
                        _prefixController.text,
                        next,
                        _padLength < 1 ? 1 : _padLength);
                    if (code.length > MasterCode.maxLength) {
                      return 'Code would be longer than ${MasterCode.maxLength} characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 15),
                Text('Next code: $_preview'),
              ] else
                const Text('Users will type the code when creating a record.'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save'),
        ),
      ],
    );
  }
}
