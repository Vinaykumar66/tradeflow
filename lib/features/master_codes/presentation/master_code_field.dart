import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/master_code.dart';
import '../application/master_number_range_providers.dart';
import '../data/master_number_range.dart';

/// Turns typed letters into capitals.
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

/// Formatters for any code or prefix box: only A-Z, 0-9, '-' and '/'; capitals.
final List<TextInputFormatter> masterCodeInputFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-/]')),
  UpperCaseTextFormatter(),
  LengthLimitingTextInputFormatter(MasterCode.maxLength),
];

/// Shows the right "Code" box on a customer / vendor / product form:
/// - record already has a code  -> read-only, locked
/// - range not set up           -> warning
/// - auto mode                  -> read-only "assigned on save"
/// - manual mode                -> text box with validation
class MasterCodeField extends ConsumerWidget {
  const MasterCodeField({
    super.key,
    required this.businessId,
    required this.entityType,
    required this.controller,
    this.existingCode,
  });

  final String businessId;
  final MasterEntityType entityType;

  /// Used only in manual mode. Read it on save and pass to resolveCodeForSave().
  final TextEditingController controller;

  /// The saved code of the record being edited (null for new records).
  final String? existingCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1. Code already saved: show it, cannot change.
    if (existingCode != null && existingCode!.isNotEmpty) {
      return InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Code',
          helperText: 'A code cannot be changed once saved',
          suffixIcon: Icon(Icons.lock_outline),
        ),
        child: Text(existingCode!),
      );
    }

    final rangesAsync = ref.watch(masterNumberRangesProvider(businessId));

    return rangesAsync.when(
      loading: () => const InputDecorator(
        decoration: InputDecoration(labelText: 'Code'),
        child: Text('Loading…'),
      ),
      error: (error, _) => InputDecorator(
        decoration: const InputDecoration(labelText: 'Code'),
        child: Text('Could not load number range: $error'),
      ),
      data: (ranges) {
        final range = ranges[entityType];

        // 2. Not set up yet.
        if (range == null) {
          final example =
              MasterNumberRange.defaults(businessId, entityType).previewCode;
          return InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Code',
              helperText: 'Default Auto numbering will be set up on save',
            ),
            child: Text('Next: $example'),
          );
        }

        // 3. Auto mode: the code is given on save.
        if (range.mode == MasterCodeMode.auto) {
          return InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Code',
              helperText: 'Assigned automatically when you save',
            ),
            child: Text('Next: ${range.previewCode}'),
          );
        }

        // 4. Manual mode: user types it.
        return TextFormField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Code',
            hintText: 'e.g. CUST-001',
            helperText: 'A-Z, 0-9, and "-" or "/" between characters',
          ),
          inputFormatters: masterCodeInputFormatters,
          validator: MasterCode.validate,
        );
      },
    );
  }
}

class MasterCodeChip extends StatelessWidget {
  const MasterCodeChip(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        code,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w600, color: colors.primary),
      ),
    );
  }
}
