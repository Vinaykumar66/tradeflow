import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/utils/helper.dart';
import '../../../core/constants/permission_keys.dart';
import '../../../core/di/repository_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../features/auth/application/auth_providers.dart';
import '../../../shared/models/customer.dart';
import '../../../shared/widgets/field_guard.dart';
import '../../business/application/business_providers.dart'
    show activeBusinessProvider;
import '../application/customer_providers.dart';
import '../../../core/config/country_tax_config.dart';
import '../../master_codes/application/master_number_range_providers.dart';
import '../../master_codes/data/master_number_range.dart';
import '../../master_codes/presentation/master_code_field.dart';
// 2026-12-26: address with State dropdown + PIN code, two fields per row
import '../../../core/constants/indian_states.dart';
import '../../../shared/widgets/responsive_fields.dart';
import '../../../shared/widgets/state_field.dart';

class AddEditCustomerScreen extends ConsumerStatefulWidget {
  final Customer? customer;
  const AddEditCustomerScreen({super.key, required this.customer});
  @override
  ConsumerState<AddEditCustomerScreen> createState() =>
      _AddEditCustomerScreenState();
}

class _AddEditCustomerScreenState extends ConsumerState<AddEditCustomerScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _creditCtrl = TextEditingController(text: '0.00');
  final _codeCtrl = TextEditingController();
  final _pinCtrl = TextEditingController(); // 2026-12-26
  int _paymentTerms = 0;
  bool get _isEditing => widget.customer != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) _prefill(widget.customer!);
  }

  void _prefill(Customer c) {
    _nameCtrl.text = c.name;
    _phoneCtrl.text = c.phone ?? '';
    _emailCtrl.text = c.email ?? '';
    _addressCtrl.text = c.address ?? '';
    _cityCtrl.text = c.city ?? '';
    // [kept from before] _stateCtrl.text = c.state ?? '';
    // saved state, or (old customers) the state from the GSTIN
    _stateCtrl.text = c.state ?? stateFromGstin(c.gstin) ?? '';
    _pinCtrl.text = c.pincode ?? '';
    _gstinCtrl.text = c.gstin ?? '';
    _creditCtrl.text = (c.creditLimit / 100).toStringAsFixed(2);
    _paymentTerms = c.paymentTerms;
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _phoneCtrl,
      _emailCtrl,
      _addressCtrl,
      _cityCtrl,
      _stateCtrl,
      _gstinCtrl,
      _creditCtrl,
      _codeCtrl,
      _pinCtrl
    ]) c.dispose();
    super.dispose();
  }

  // Future<void> _onSubmit() async {
  //   if (!_formKey.currentState!.validate()) return;
  //   final biz = ref.read(activeBusinessProvider).asData?.value;
  //   final credit = ((double.tryParse(_creditCtrl.text) ?? 0) * 100).toInt();
  //   final customer = Customer(
  //     id: _isEditing ? widget.customer!.id : '',
  //     businessId: biz?.id ?? '',
  //     name: _nameCtrl.text.trim(),
  //     phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
  //     email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
  //     address:
  //         _addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim(),
  //     city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
  //     state: _stateCtrl.text.trim().isEmpty ? null : _stateCtrl.text.trim(),
  //     gstin: _gstinCtrl.text.trim().isEmpty
  //         ? null
  //         : _gstinCtrl.text.trim().toUpperCase(),
  //     creditLimit: credit,
  //     paymentTerms: _paymentTerms,
  //     createdAt: widget.customer?.createdAt ?? DateTime.now(),
  //   );
  //   await ref.read(saveCustomerNotifierProvider.notifier).save(customer);
  //   if (mounted) Navigator.pop(context);
  // }

  Future<void> _onSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final biz = ref.read(activeBusinessProvider).asData?.value;
    if (biz == null) {
      _showError('No active business');
      return;
    }

    // Master code: keep a saved code; otherwise take the next Auto code
    // or check the typed Manual code.
    String? code = widget.customer?.code;
    if (code == null || code.isEmpty) {
      try {
        code = await ref
            .read(masterNumberRangeRepositoryProvider)
            .resolveCodeForSave(
              businessId: biz.id,
              type: MasterEntityType.customer,
              manualInput: _codeCtrl.text,
              excludeId: _isEditing ? widget.customer!.id : null,
            );
      } on MasterCodeException catch (e) {
        _showError(e.message);
        return;
      }
    }

    final credit = ((double.tryParse(_creditCtrl.text) ?? 0) * 100).toInt();
    final customer = Customer(
      id: _isEditing ? widget.customer!.id : '',
      businessId: biz.id,
      name: _nameCtrl.text.trim(),
      code: code,
      phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
      email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
      address:
          _addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim(),
      city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
      state: _stateCtrl.text.trim().isEmpty ? null : _stateCtrl.text.trim(),
      pincode: _pinCtrl.text.trim().isEmpty ? null : _pinCtrl.text.trim(),
      gstin: _gstinCtrl.text.trim().isEmpty
          ? null
          : _gstinCtrl.text.trim().toUpperCase(),
      creditLimit: credit,
      paymentTerms: _paymentTerms,
      createdAt: widget.customer?.createdAt ?? DateTime.now(),
    );

    await ref.read(saveCustomerNotifierProvider.notifier).save(customer);

    // Refresh the "Next code" preview for the next form.
    ref.invalidate(masterNumberRangesProvider(biz.id));

    // Stay on the screen if the save failed (e.g. duplicate code).
    final saveState = ref.read(saveCustomerNotifierProvider);
    if (saveState is AsyncError) {
      _showError('Could not save: ${saveState.error}');
      return;
    }

    if (mounted) Navigator.pop(context);
  }

  // GSTIN typed → fill the State (only while the State is still empty)
  void _onGstinChanged(String v) {
    if (_stateCtrl.text.trim().isNotEmpty) return;
    final st = stateFromGstin(v);
    if (st != null) _stateCtrl.text = st;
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
    final sym = '₹';
    final isSaving = ref.watch(saveCustomerNotifierProvider) is AsyncLoading;
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final taxConfig = CountryTaxRegistry.forCountry(biz?.countryCode);
    final isIndia = biz?.countryCode == null || biz?.countryCode == 'IN';

    return Scaffold(
      appBar: CustomAppBar(
        title: _isEditing ? 'Edit Customer' : 'Add Customer',
        actions: [
          TextButton(
            onPressed: isSaving ? null : _onSubmit,
            child: isSaving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ))
                : const Text('SAVE',
                    style: TextStyle(fontWeight: FontWeight.bold)),
          )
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
      //   title: Text(_isEditing ? 'Edit Customer' : 'Add Customer'),
      //   actions: [
      //     TextButton(
      //       onPressed: isSaving ? null : _onSubmit,
      //       child: isSaving
      //           ? const SizedBox(
      //               height: 18,
      //               width: 18,
      //               child: CircularProgressIndicator(
      //                   strokeWidth: 2, color: Colors.white))
      //           : const Text('SAVE',
      //               style: TextStyle(
      //                   color: Colors.white, fontWeight: FontWeight.bold)),
      //     )
      //   ],
      // ),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          //Basic details
          const Text(
            'Customer Details',
            style: AppTextStyles.h3,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text('Fields marked with * are required',
                  style: AppTextStyles.bodySmall
                      .copyWith(color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 20),
          // ↓↓ [kept from before] one field per row; address: street,
          // city + state (free text) – old code at the end of this file
          // ↑↑ [kept from before] end
          // R-41: two fields per row on wide screens, one on phones
          ResponsiveFields(children: [
            if (biz != null)
              MasterCodeField(
                businessId: biz.id,
                entityType: MasterEntityType.customer,
                controller: _codeCtrl,
                existingCode: widget.customer?.code,
              ),
            _f(_nameCtrl, 'Customer Name *',
                validator: (v) => v!.trim().isEmpty ? 'Name required' : null),
            _f(_phoneCtrl, 'Phone Number', type: TextInputType.phone),
            _f(_emailCtrl, 'Email Address', type: TextInputType.emailAddress),
          ]),
          const SizedBox(height: 20),

          //Address
          Text('Address (optional)', style: AppTextStyles.h3),
          const SizedBox(height: 4),
          Text(
              'The State decides the GST on invoices: same state as your '
              'business = CGST + SGST, other state = IGST.',
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          ResponsiveFields(children: [
            FullWidthField(child: _f(_addressCtrl, 'Street / Building')),
            _f(_cityCtrl, 'City'),
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: StateField(controller: _stateCtrl, india: isIndia)),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextFormField(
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
            ),
          ]),
          const SizedBox(height: 20),
          // Business details
          Text('Business Details (optional)', style: AppTextStyles.h3),
          const SizedBox(height: 12),
          // GSTIN validator
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: _gstinCtrl,
              textCapitalization: TextCapitalization.characters,
              onChanged: _onGstinChanged, // fills the State (2026-12-26)
              decoration: InputDecoration(
                  labelText: '${taxConfig.taxIdLabel} (optional)',
                  hintText: taxConfig.taxIdHint),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;

                // India keeps the exact 15-character GSTIN.
                // Every other country accepts any non-empty value unless a
                // validator is explicitly configured for it in country_tax_config.dart.
//commenting this to generalize tax ID across Geo
                // if (v.trim().length != 15)
                //   return 'GSTIN must be exactly 15 characters';
                // if (!RegExp(
                //         r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$')
                //     .hasMatch(v.trim())) return 'Invalid GSTIN format';
//commenting this to generalize tax ID across Geo
                final validator = taxConfig.taxIdValidator;
                if (validator != null && !validator.hasMatch(v.trim())) {
                  return 'Invalid ${taxConfig.taxIdLabel} format';
                }

                return null;
              },
            ),
          ),
          const SizedBox(height: 20),

          // Credit terms
          Text('Credit Terms', style: AppTextStyles.h3),
          const SizedBox(height: 12),

          // Credit limit - FieldGuard hides from Salesperson
          FieldGuard(
            fieldKey: AppFieldKeys.customerCreditLimit,
            child: GestureDetector(
              onTap: () async {
                // AUDIT: log when credit limit is accessed
                final user = ref.read(currentAppUserProvider).asData?.value;
                final biz = ref.read(activeBusinessIdProvider) ?? '';
                if (user != null && widget.customer != null) {
                  await ref.read(auditServiceProvider).logSensitiveView(
                        userId: user.id,
                        userName: user.name,
                        businessId: biz,
                        tableName: 'customers',
                        recordId: widget.customer!.id,
                        fieldName: AppFieldKeys.customerCreditLimit,
                      );
                }
              },
              child: _f(_creditCtrl,
                  'Credit Limit ($sym)', // sym from activeBusinessProvider
                  type: TextInputType.number),
            ),
            readOnlyChild: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                    title: const Text('Credit Limit'),
                    trailing: Text(
                        '$sym ${_creditCtrl.text}', // sym from activeBusinessProvider
                        style: const TextStyle(color: Colors.grey)))),
          ),

          // Payment terms
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ButtonTheme(
              alignedDropdown: true,
              child: DropdownButtonFormField<int>(
                borderRadius: BorderRadius.circular(12.0),
                isExpanded: true,
                value: _paymentTerms,
                decoration: const InputDecoration(labelText: 'Payment Terms'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Cash on Delivery')),
                  DropdownMenuItem(value: 7, child: Text('Net 7 days')),
                  DropdownMenuItem(value: 15, child: Text('Net 15 days')),
                  DropdownMenuItem(value: 30, child: Text('Net 30 days')),
                  DropdownMenuItem(value: 60, child: Text('Net 60 days')),
                ],
                onChanged: (v) => setState(() => _paymentTerms = v ?? 0),
              ),
            ),
          ),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }

  Widget _f(TextEditingController ctrl, String label,
          {TextInputType type = TextInputType.text,
          String? Function(String?)? validator}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextFormField(
              controller: ctrl,
              keyboardType: type,
              validator: validator,
              decoration: InputDecoration(labelText: label)));
}

// ↓↓ [kept from before] old basic + address section of build()
//           if (biz != null)
//             Padding(
//               padding: const EdgeInsets.only(bottom: 12),
//               child: MasterCodeField(
//                 businessId: biz.id,
//                 entityType: MasterEntityType.customer,
//                 controller: _codeCtrl,
//                 existingCode: widget.customer?.code,
//               ),
//             ),
//           _f(_nameCtrl, 'Customer Name *',
//               validator: (v) => v!.trim().isEmpty ? 'Name required' : null),
//           _f(_phoneCtrl, 'Phone Number', type: TextInputType.phone),
//           _f(_emailCtrl, 'Email Address', type: TextInputType.emailAddress),
//           const SizedBox(height: 20),
//
//           //Address
//           Text('Address (optional)', style: AppTextStyles.h3),
//           const SizedBox(height: 12),
//           _f(_addressCtrl, 'Street / Building'),
//           Row(children: [
//             Expanded(child: _f(_cityCtrl, 'City')),
//             const SizedBox(width: 12),
//             Expanded(child: _f(_stateCtrl, 'State')),
//             const SizedBox(height: 20),
//           ]),
// ↑↑ [kept from before] end
