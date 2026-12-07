import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/shared/utils/helper.dart';
import '../../../core/config/country_tax_config.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/models/vendor.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../application/vendor_providers.dart';
import 'package:tradeflow/features/master_codes/application/master_number_range_providers.dart';
import 'package:tradeflow/features/master_codes/data/master_number_range.dart';
import 'package:tradeflow/features/master_codes/presentation/master_code_field.dart';
import 'package:tradeflow/core/theme/app_colors.dart';

class AddEditVendorScreen extends ConsumerStatefulWidget {
  final Vendor? vendor;
  const AddEditVendorScreen({super.key, this.vendor});

  @override
  ConsumerState<AddEditVendorScreen> createState() =>
      _AddEditVendorScreenState();
}

class _AddEditVendorScreenState extends ConsumerState<AddEditVendorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _codeCtrl = TextEditingController(); // used only in Manual mode
  bool _saving = false;
  bool get _isEditing => widget.vendor != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final v = widget.vendor!;
      _nameCtrl.text = v.name;
      _phoneCtrl.text = v.phone ?? '';
      _emailCtrl.text = v.email ?? '';
      _gstinCtrl.text = v.gstin ?? '';
      _codeCtrl.text = v.code ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _phoneCtrl,
      _emailCtrl,
      _gstinCtrl,
      _codeCtrl
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // Future<void> _save() async {
  //   if (!_formKey.currentState!.validate()) return;
  //   final biz = ref.read(activeBusinessProvider).asData?.value;
  //   if (biz == null) return;

  //   final vendor = Vendor(
  //     id: _isEditing ? widget.vendor!.id : '',
  //     businessId: biz.id,
  //     name: _nameCtrl.text.trim(),
  //     phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
  //     email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
  //     gstin: _gstinCtrl.text.trim().isEmpty ? null : _gstinCtrl.text.trim(),
  //   );
  //   await ref.read(saveVendorNotifierProvider.notifier).save(vendor);
  //   if (mounted) Navigator.pop(context);
  // }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (biz == null) return;

    setState(() => _saving = true);

    // Master code: keep a saved code; otherwise Auto gives the next one,
    // Manual checks the typed one.
    String? code = widget.vendor?.code;
    if (code == null || code.isEmpty) {
      try {
        code = await ref
            .read(masterNumberRangeRepositoryProvider)
            .resolveCodeForSave(
              businessId: biz.id,
              type: MasterEntityType.vendor,
              manualInput: _codeCtrl.text,
              excludeId: _isEditing ? widget.vendor!.id : null,
            );
      } on MasterCodeException catch (e) {
        _showError(e.message);
        setState(() => _saving = false);
        return;
      }
    }

    final vendor = Vendor(
      id: _isEditing ? widget.vendor!.id : '',
      businessId: biz.id,
      name: _nameCtrl.text.trim(),
      code: code,
      phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
      email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
      gstin: _gstinCtrl.text.trim().isEmpty ? null : _gstinCtrl.text.trim(),
    );
    await ref.read(saveVendorNotifierProvider.notifier).save(vendor);

    // Refresh the "Next code" preview.
    ref.invalidate(masterNumberRangesProvider(biz.id));

    // Stay on the screen if the save failed (e.g. duplicate code).
    final saveState = ref.read(saveVendorNotifierProvider);
    if (saveState is AsyncError) {
      _showError('Could not save: ${saveState.error}');
      setState(() => _saving = false);
      return;
    }

    if (mounted) Navigator.pop(context);
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final taxConfig = CountryTaxRegistry.forCountry(biz?.countryCode);

    return Scaffold(
      appBar: CustomAppBar(
        title: _isEditing ? 'Edit Vendor' : 'Add Vendor',
        actions: [
          TextButton(
              onPressed: _saving ? null : _save,
              child: const Text('SAVE',
                  style: TextStyle(fontWeight: FontWeight.bold))),
        ],
        onBackPressed: () async {
          final shouldLeave = await onWillPop(
              context, 'Discard Changes?', 'Are you sure you want to leave?');
          if (shouldLeave) {
            if (mounted) context.pop();
          }
        },
      ),
      // AppBar(
      //     title: Text(_isEditing ? 'Edit Vendor' : 'Add. Vendor'),
      //     actions: [
      //       TextButton(
      //           onPressed: _save,
      //           child: const Text('SAVE',
      //               style: TextStyle(
      //                   color: Colors.white, fontWeight: FontWeight.bold))),
      //     ]),
      body: Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (biz != null) ...[
              MasterCodeField(
                businessId: biz.id,
                entityType: MasterEntityType.vendor,
                controller: _codeCtrl,
                existingCode: widget.vendor?.code,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Vendor Name *'),
              validator: (v) => v!.trim().isEmpty ? 'Name required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
                controller: _phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone')),
            const SizedBox(height: 12),
            TextFormField(
                controller: _emailCtrl,
                decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            TextFormField(
                controller: _gstinCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                    labelText: '${taxConfig.taxIdLabel}(optional)',
                    hintText: taxConfig.taxIdHint),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final validator = taxConfig.taxIdValidator;
                  if (validator != null && !validator.hasMatch(v.trim())) {
                    return 'Invalid ${taxConfig.taxIdLabel} format';
                  }
                  return null;
                }),
          ])),
    );
  }
}
