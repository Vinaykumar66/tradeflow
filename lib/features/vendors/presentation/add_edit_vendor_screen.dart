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
// 2026-12-26: address + responsive layout (sample screen for R-41)
import '../../../core/constants/indian_states.dart';
import '../../../shared/widgets/responsive_fields.dart';
import '../../../shared/widgets/state_field.dart';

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
  // Address (columns address, city, state, pincode)
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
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
      _addressCtrl.text = v.address ?? '';
      _cityCtrl.text = v.city ?? '';
      // saved state, or (old vendors) the state from the GSTIN
      _stateCtrl.text = v.state ?? stateFromGstin(v.gstin) ?? '';
      _pinCtrl.text = v.pincode ?? '';
    }
  }

  // GSTIN typed → fill the State from its first two digits (only when the
  // State is still empty, so a chosen state is never overwritten)
  void _onGstinChanged(String v) {
    if (_stateCtrl.text.trim().isNotEmpty) return;
    final st = stateFromGstin(v);
    if (st != null) _stateCtrl.text = st;
  }

  String? _blank(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _phoneCtrl,
      _emailCtrl,
      _gstinCtrl,
      _codeCtrl,
      _addressCtrl,
      _cityCtrl,
      _stateCtrl,
      _pinCtrl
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
      // address (2026-12-26)
      address: _blank(_addressCtrl),
      city: _blank(_cityCtrl),
      state: _blank(_stateCtrl),
      pincode: _blank(_pinCtrl),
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
    // India (or not set yet): State dropdown + 6-digit PIN code
    final isIndia = biz?.countryCode == null || biz?.countryCode == 'IN';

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
      // ↓↓ [kept from before] one field per row on every screen, no address
      // (the old body is at the end of this file)
      // ↑↑ [kept from before] end
      // R-41 sample: two fields per row on wide screens, one on phones
      body: Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text('Vendor details', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ResponsiveFields(children: [
              if (biz != null)
                MasterCodeField(
                  businessId: biz.id,
                  entityType: MasterEntityType.vendor,
                  controller: _codeCtrl,
                  existingCode: widget.vendor?.code,
                ),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Vendor Name *'),
                validator: (v) => v!.trim().isEmpty ? 'Name required' : null,
              ),
              TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone')),
              TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email')),
              TextFormField(
                  controller: _gstinCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: _onGstinChanged,
                  decoration: InputDecoration(
                      labelText: '${taxConfig.taxIdLabel} (optional)',
                      hintText: taxConfig.taxIdHint,
                      helperText: isIndia ? 'Fills the State below' : null),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final validator = taxConfig.taxIdValidator;
                    if (validator != null && !validator.hasMatch(v.trim())) {
                      return 'Invalid ${taxConfig.taxIdLabel} format';
                    }
                    return null;
                  }),
            ]),
            const SizedBox(height: 16),
            Text('Address', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text(
                'The State decides the GST on purchase orders and bills: same '
                'state as your business = CGST + SGST, other state = IGST.',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 12),
            ResponsiveFields(children: [
              FullWidthField(
                child: TextFormField(
                    controller: _addressCtrl,
                    maxLines: 2,
                    minLines: 1,
                    decoration: const InputDecoration(
                        labelText: 'Street / building / area')),
              ),
              TextFormField(
                  controller: _cityCtrl,
                  decoration: const InputDecoration(labelText: 'City')),
              StateField(controller: _stateCtrl, india: isIndia),
              TextFormField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: isIndia ? 'PIN code' : 'Postal code'),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty || !isIndia) return null;
                    return RegExp(r'^[1-9][0-9]{5}$').hasMatch(t)
                        ? null
                        : 'PIN code has 6 digits';
                  }),
            ]),
            const SizedBox(height: 32),
          ])),
    );
  }
}

// ↓↓ [kept from before] old body (one field per row, no address)
//       body: Form(
//           key: _formKey,
//           child: ListView(padding: const EdgeInsets.all(16), children: [
//             if (biz != null) ...[
//               MasterCodeField(
//                 businessId: biz.id,
//                 entityType: MasterEntityType.vendor,
//                 controller: _codeCtrl,
//                 existingCode: widget.vendor?.code,
//               ),
//               const SizedBox(height: 12),
//             ],
//             TextFormField(
//               controller: _nameCtrl,
//               decoration: const InputDecoration(labelText: 'Vendor Name *'),
//               validator: (v) => v!.trim().isEmpty ? 'Name required' : null,
//             ),
//             const SizedBox(height: 12),
//             TextFormField(
//                 controller: _phoneCtrl,
//                 decoration: const InputDecoration(labelText: 'Phone')),
//             const SizedBox(height: 12),
//             TextFormField(
//                 controller: _emailCtrl,
//                 decoration: const InputDecoration(labelText: 'Email')),
//             const SizedBox(height: 12),
//             TextFormField(
//                 controller: _gstinCtrl,
//                 textCapitalization: TextCapitalization.characters,
//                 decoration: InputDecoration(
//                     labelText: '${taxConfig.taxIdLabel}(optional)',
//                     hintText: taxConfig.taxIdHint),
//                 validator: (v) {
//                   if (v == null || v.trim().isEmpty) return null;
//                   final validator = taxConfig.taxIdValidator;
//                   if (validator != null && !validator.hasMatch(v.trim())) {
//                     return 'Invalid ${taxConfig.taxIdLabel} format';
//                   }
//                   return null;
//                 }),
//           ])),
// ↑↑ [kept from before] end
