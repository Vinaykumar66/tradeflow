// lib/features/business/presentation/onboarding_screen.dart
//
// Post sign-up screen that completes the business profile.
// Shown once after a new user creates their account.
// Fields: Country picker → auto-fills currency/tax, GSTIN/Tax ID, Phone, Address.
// Has a Skip button in the AppBar top-right.
// On Save: updates Supabase businesses row with all i18n fields + sets activeBusinessId.
// On Skip: sets activeBusinessId only and goes to /dashboard.
//
// DEPENDS ON:
//   lib/core/utils/country_data.dart           CountryData, kSupportedCountries
//   lib/shared/models/business.dart            Business Freezed model + BusinessX
//   lib/features/business/application/
//     business_providers.dart                  userBusinessListProvider, updateBusinessNotifierProvider
//   lib/features/auth/application/
//     auth_providers.dart                      activeBusinessIdProvider

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'; // ConsumerStatefulWidget, WidgetRef
import 'package:go_router/go_router.dart'; // context.go() for navigation
import 'package:tradeflow/core/supabase/supabase_client.dart';

import '../../../core/di/repository_providers.dart';
import '../../../core/router/app_router.dart'; // AppRoutes.dashboard constant
import '../../../core/theme/app_colors.dart'; // AppColors constants
import '../../../core/theme/app_text_styles.dart'; // AppTextStyles constants
import '../../../core/utils/country_data.dart'; // CountryData, kSupportedCountries
import '../../../core/utils/business_field_rules.dart'; // tax number / PIN checks
import '../../../core/utils/fiscal_calendar.dart'; // usual fiscal year per country
// import '../../auth/application/auth_providers.dart'; // activeBusinessIdProvider
import '../application/active_business_selector.dart'; // switch to the new business
import '../application/business_providers.dart'; // userBusinessListProvider, updateBusinessNotifierProvider
import '../../../shared/models/business.dart';
import '../../../shared/utils/session_actions.dart';
import '../../../shared/models/business_type.dart';
import '../../../shared/widgets/responsive_fields.dart';
import '../../../shared/widgets/state_field.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  // Form key used by Form widget to validate all fields at once
  final _formKey = GlobalKey<FormState>();

  // ── TEXT CONTROLLERS ───────────────────────────────────────────────────────
  // Each controller manages one text input field
  // Must be disposed in dispose() to prevent memory leaks

  // Tax ID field: GSTIN for India, TRN for UAE, VAT Reg No for others (optional)
  final _taxIdCtrl = TextEditingController();
  final _nameCtrl = TextEditingController(); // business name (new, required)
  Business?
      _created; // set once the business exists, so a retry never creates a second one
  bool _saving = false;

  // final _gstinCtrl = TextEditingController();

  // Business phone number (optional)
  final _phoneCtrl = TextEditingController();

  // Street address line (optional, maxLines 3)
  final _addressCtrl = TextEditingController();

  // City name (optional)
  final _cityCtrl = TextEditingController();

  // State/Province/Emirate (optional)
  final _stateCtrl = TextEditingController();

  // PIN code / ZIP code / Postal code (optional)
  final _pincodeCtrl = TextEditingController();

  // ── STATE ──────────────────────────────────────────────────────────────────

  // _selectedCountry: the CountryData object the user picked from the dropdown
  // Starts as India (first in kSupportedCountries) so fields pre-populate
  CountryData _selectedCountry = kSupportedCountries.first;
  String _businessType = 'retail';

  // Month the fiscal year starts in (1-12). Required; India starts with April.
  late int _fiscalStartMonth = _usualFiscalStart(_selectedCountry.countryCode);

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  int _usualFiscalStart(String countryCode) => countryCode == 'IN'
      ? 4
      : FiscalCalendar.suggestedStartMonth(countryCode);

  @override
  void dispose() {
    // Dispose all controllers to release memory when screen is removed

    // _gstinCtrl.dispose();
    _taxIdCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pincodeCtrl.dispose();

    super.dispose();
  }

  // ── TAX ID FIELD HELPERS ───────────────────────────────────────────────────

  // _taxIdLabel returns the correct label for the tax registration number field
  // depending on which country was selected
  String get _taxIdLabel => switch (_selectedCountry.countryCode) {
        'IN' => 'GSTIN (optional)', // India: GST Identification Number
        'AE' => 'TRN - Tax Registration Number (optional)', // UAE
        'SA' => 'VAT Registration Number (optional)', // Saudi Arabia
        _ => 'Tax ID / VAT Number (optional)', // all other countries
      };

  // _taxIdHint returns an example value for the tax ID placeholder text
  String get _taxIdHint => switch (_selectedCountry.countryCode) {
        'IN' =>
          '22AAAAA0000A1Z5', // India GSTIN example: state code + PAN + entity
        'AE' => '100123456700003', // UAE TRN example
        'SA' => '300123456700003', // Saudi VAT number example
        _ => 'Enter your tax registration number',
      };

  // _validateTaxId validates the tax ID format per country
  // Returns null if valid (or empty since it is optional)
  // Returns an error string if the format is wrong
  // The rules are shared with Business Settings (business_field_rules.dart)
  String? _validateTaxId(String? v) {
    final country = _selectedCountry.countryCode;
    return checkTaxId(country, v) ??
        checkTaxIdMatchesState(country, v, _stateCtrl.text);
  }

  // ↓↓ [kept from before]
  // String? _validateTaxId(String? v) {
  //   // Empty is always allowed - tax ID is optional
  //   if (v == null || v.trim().isEmpty) return null;
  //
  //   if (_selectedCountry.countryCode == 'IN') {
  //     // India GSTIN: exactly 15 chars in specific format
  //     // Format: 2 digits (state) + 5 uppercase letters + 4 digits + 1 letter + 1 alphanumeric + Z + 1 alphanumeric
  //     if (v.trim().length != 15) {
  //       return 'GSTIN must be exactly 15 characters';
  //     }
  //     // Regex validates the exact GSTIN format
  //     if (!RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$')
  //         .hasMatch(v.trim())) {
  //       return 'Invalid GSTIN format. Example: 29AAAAA0000A1Z5';
  //     }
  //   }
  //   // Other countries: no strict format validation, any text is accepted
  //   return null;
  // }
  // ↑↑ end

  // Future<void> ensureBusinessForCurrentUser(Ref ref) async {
  //   final user = supabase.auth.currentUser;
  //   if (user == null) return;
  //   final has = await supabase
  //       .from('business_members')
  //       .select('business_id')
  //       .eq('uid', user.id)
  //       .eq('is_active', true)
  //       .limit(1);
  //   if (has.isNotEmpty) return;

  //   final meta = user.userMetadata ?? {};
  //   final bizName = '${meta['businessName'] ?? ''}'.trim();
  //   if (bizName.isEmpty) return; // let the onboarding screen ask for it

  //   await ref.read(businessRepositoryProvider).createBusiness(
  //       ownerUid: user.id,
  //       ownerName: '${meta['name'] ?? ''}',
  //       ownerEmail: user.email ?? '',
  //       businessName: bizName);
  //   ref.invalidate(activeBusinessProvider);
  //   ref.invalidate(userBusinessListProvider);
  // }

  // ── SAVE HANDLER ──────────────────────────────────────────────────────────

  void _snack(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m), backgroundColor: Colors.red));

  Future<void> _onSave() async {
    if (!_formKey.currentState!.validate()) return;
    final user = supabase.auth.currentUser;
    if (user == null) {
      _snack('Your session has expired. Please log in again.');
      return;
    }

    // Read before creating: is this an additional business?
    final isAdditional = ref.read(activeBusinessProvider).asData?.value != null;

    setState(() => _saving = true);
    try {
      // 1. Create the business and the owner membership. Only the first time.
      _created ??= await ref.read(businessRepositoryProvider).createBusiness(
          ownerUid: user.id,
          ownerName: '${user.userMetadata?['name'] ?? ''}',
          ownerEmail: user.email ?? '',
          businessName: _nameCtrl.text.trim());

      // 2. Fill in the profile with the same fields as before
      final country = _selectedCountry.countryCode;
      final taxId = cleanTaxId(country, _taxIdCtrl.text);
      // [kept from before]
      // final taxId = _taxIdCtrl.text.trim().isEmpty
      //     ? null
      //     : _selectedCountry.countryCode == 'IN'
      //         ? _taxIdCtrl.text.trim().toUpperCase()
      //         : _taxIdCtrl.text.trim();
      String? opt(TextEditingController c) =>
          c.text.trim().isEmpty ? null : c.text.trim();

      await ref
          .read(updateBusinessNotifierProvider.notifier)
          .update(_created!.copyWith(
            gstin: _selectedCountry.countryCode == 'IN' ? taxId : null,
            // Other countries: TRN / VAT number goes to tax_number
            taxNumber: _selectedCountry.countryCode == 'IN' ? null : taxId,
            phone: opt(_phoneCtrl),
            address: opt(_addressCtrl),
            city: opt(_cityCtrl),
            // state: opt(_stateCtrl), // [kept from before]
            // no state typed: take it from the GSTIN
            state: cleanState(country, _stateCtrl.text) ??
                stateOfTaxId(country, taxId),
            pincode: opt(_pincodeCtrl),
            country: _selectedCountry.countryName,
            currencyCode: _selectedCountry.currencyCode,
            currencySymbol: _selectedCountry.currencySymbol,
            countryCode: _selectedCountry.countryCode,
            taxLabel: _selectedCountry.taxLabel,
            defaultTaxRate: _selectedCountry.defaultTaxRate,
            useLakhFormat: _selectedCountry.useLakhFormat,
            businessType: _businessType,
            fiscalYearStartMonth: _fiscalStartMonth,
          ));
      // update() swallows errors into its state (AsyncValue.guard), so check it
      final st = ref.read(updateBusinessNotifierProvider);
      if (st.hasError) throw st.error!;

      // Additional business: make the new one the active business
      if (isAdditional) {
        await ref
            .read(activeBusinessSelectorProvider.notifier)
            .select(_created!.id);
        if (!mounted) return;
      }

      // Last, so the gate doesn't remove this screen before the update has run
      ref.invalidate(activeBusinessProvider);
      ref.invalidate(userBusinessListProvider);
      if (mounted) context.go(AppRoutes.dashboard);
    } catch (e, s) {
      debugPrint('ONBOARDING save failed: $e\n$s');
      if (mounted) _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Future<void> _onSave() async {
  //   // Validate all form fields before saving
  //   // _formKey.currentState!.validate() triggers all validator functions
  //   if (!_formKey.currentState!.validate()) return;

  //   // Load the list of businesses this user owns
  //   // userBusinessListProvider is a FutureProvider from business_providers.dart
  //   final list = await ref.read(userBusinessListProvider.future);

  //   // Guard: if somehow no business exists, just navigate to dashboard
  //   if (list.isEmpty) {
  //     // ensureBusinessForCurrentUser(ref as Ref<Object?>);
  //     _navigateToDashboard(null);
  //     return;
  //   }

  //   // Get the first (and usually only) business this user owns
  //   // This is the business created automatically during sign-up in SignUpNotifier
  //   final business = list.first;

  //   // Build the tax ID value - convert to uppercase for India GSTIN
  //   final taxId = _taxIdCtrl.text.trim().isEmpty
  //       ? null // null if empty
  //       : _selectedCountry.countryCode == 'IN'
  //           ? _taxIdCtrl.text.trim().toUpperCase() // GSTIN must be uppercase
  //           : _taxIdCtrl.text.trim(); // other countries: as-is

  //   // Update the business with all fields using Freezed copyWith
  //   // copyWith creates a new Business object with the specified fields changed
  //   await ref.read(updateBusinessNotifierProvider.notifier).update(
  //         business.copyWith(
  //           // ── TAX ID (country-specific) ────────────────────────────────────
  //           // Store in gstin column for India, or a general tax_id column for others
  //           // For India: this is the GSTIN field
  //           // For other countries: this is stored in a general tax ID field
  //           gstin: _selectedCountry.countryCode == 'IN' ? taxId : null,

  //           // ── CONTACT ─────────────────────────────────────────────────────
  //           // phone from _phoneCtrl, null if empty
  //           phone:
  //               _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),

  //           // ── ADDRESS ─────────────────────────────────────────────────────
  //           address: _addressCtrl.text.trim().isEmpty
  //               ? null
  //               : _addressCtrl.text.trim(),

  //           city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),

  //           // state is the state/province/emirate field
  //           state:
  //               _stateCtrl.text.trim().isEmpty ? null : _stateCtrl.text.trim(),

  //           // country stored as full name e.g. 'India', 'UAE'
  //           country: _selectedCountry.countryName,

  //           pincode: _pincodeCtrl.text.trim().isEmpty
  //               ? null
  //               : _pincodeCtrl.text.trim(),

  //           // ── INTERNATIONALISATION FIELDS ──────────────────────────────────
  //           // These come from the CountryData object the user selected
  //           // They drive CurrencyFormatter and invoice PDF generation throughout the app

  //           // currencyCode: ISO 4217 e.g. 'INR', 'AED', 'NGN', 'BDT', 'LKR'
  //           currencyCode: _selectedCountry.currencyCode,

  //           // currencySymbol: display symbol e.g. 'Rs.', 'AED', '₦', '৳'
  //           currencySymbol: _selectedCountry.currencySymbol,

  //           // countryCode: ISO 3166-1 alpha-2 e.g. 'IN', 'AE', 'NG'
  //           countryCode: _selectedCountry.countryCode,

  //           // taxLabel: shown on invoices and reports e.g. 'GST', 'VAT', 'Tax'
  //           taxLabel: _selectedCountry.taxLabel,

  //           // defaultTaxRate: percentage applied to new products by default
  //           // e.g. 18.0 for India, 5.0 for UAE, 7.5 for Nigeria
  //           defaultTaxRate: _selectedCountry.defaultTaxRate,

  //           // useLakhFormat: true = 1,00,000 style (India/Bangladesh)
  //           //               false = 100,000 style (UAE, Nigeria etc.)
  //           useLakhFormat: _selectedCountry.useLakhFormat,
  //         ),
  //       );

  //   // Check mounted before any context operations (widget may have been disposed)
  //   if (mounted) {
  //     // Navigate to dashboard and set activeBusinessId
  //     _navigateToDashboard(business.id);
  //   }
  // }

  // ── SKIP HANDLER ──────────────────────────────────────────────────────────

  // Future<void> _onSkip() async {
  //   // Load business list even on skip so we can set activeBusinessId
  //   final list = await ref.read(userBusinessListProvider.future);
  //   // Navigate with business id if available, null if no business found
  //   _navigateToDashboard(list.isEmpty ? null : list.first.id);
  // }

  // ── NAVIGATION HELPER ─────────────────────────────────────────────────────

  // void _navigateToDashboard(String? businessId) {
  //   // Set the active business ID in Riverpod state
  //   // activeBusinessIdProvider is a StateNotifier from auth_providers.dart
  //   if (businessId != null) {
  //     // ref.read(activeBusinessIdProvider.notifier).set(businessId); commented on 04.08.2026
  //     ref.invalidate(activeBusinessProvider);
  //   }
  //   // Navigate to dashboard using GoRouter
  //   // context.go() replaces the current route (cannot go back to onboarding)
  //   context.go(AppRoutes.dashboard);
  // }

  // ── BUILD ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Watch the update notifier to know when a save is in progress
    // AsyncLoading state = save is running (show spinner on button)
    //commented on 24.10.2026 to fix business creation
    // final isSaving = ref.watch(updateBusinessNotifierProvider) is AsyncLoading;

    // Keeps the save result (and its error) available after saving
    ref.listen(updateBusinessNotifierProvider, (_, __) {});

    // true  = the user already has a business and is adding another one
    // false = first business after signup (screen stays as before)
    final hasBusiness = ref.watch(activeBusinessProvider).asData?.value != null;

    return Scaffold(
      appBar: AppBar(
        // title: const Text('Complete Business Profile'), // [kept from before]
        title: Text(hasBusiness ? 'Add Business' : 'Complete Business Profile'),
        // automaticallyImplyLeading: false removes the back arrow
        // User must use Save or Skip - cannot go back to signup
        automaticallyImplyLeading: false,
        // Back button only when there is a business to go back to
        leading: hasBusiness
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
                onPressed: _saving
                    ? null
                    : () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          // e.g. browser refresh on this page
                          context.go(AppRoutes.dashboard);
                        }
                      },
              )
            : null,
        actions: [
          // Sign out is only needed when there is no way back
          if (!hasBusiness)
            TextButton(
                onPressed: () => signOutWithAudit(ref),
                child: const Text('Sign out',
                    style: TextStyle(color: Colors.white))),
        ],
      ),
      body: SingleChildScrollView(
        // Padding 24px all sides for comfortable reading
        padding: const EdgeInsets.all(24),
        child: Form(
          key:
              _formKey, // GlobalKey used by Form to validate all fields at once
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── HEADER ────────────────────────────────────────────────────
              const Text(
                'Create Your Business',
                style: AppTextStyles.h2, // from app_text_styles.dart
              ),
              const SizedBox(height: 8),
              const Text(
                'This helps personalise invoices and reports. '
                'You can update these anytime from Settings.',
                style: AppTextStyles.bodyMedium,
              ),

              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter your business name'
                    : null,
                decoration: const InputDecoration(
                    labelText: 'Business name',
                    prefixIcon: Icon(Icons.storefront_outlined)),
              ),
              const SizedBox(height: 16),
              // Type of business – decides which features the app shows
              DropdownButtonFormField<String>(
                initialValue: _businessType,
                decoration: const InputDecoration(
                  labelText: 'Type of business',
                  border: OutlineInputBorder(),
                ),
                items: kBusinessTypes
                    .map((t) =>
                        DropdownMenuItem(value: t.value, child: Text(t.label)))
                    .toList(),
                onChanged: (v) => setState(() => _businessType = v ?? 'retail'),
              ),
              const SizedBox(height: 20),

              const SizedBox(height: 32),

              // ── COUNTRY PICKER ────────────────────────────────────────────
              // This is the most important field - drives all i18n settings
              Text('Country & Currency', style: AppTextStyles.labelMedium),
              const SizedBox(height: 8),

              ButtonTheme(
                alignedDropdown: true,
                child: DropdownButtonFormField<CountryData>(
                  // Current selected country from _selectedCountry state
                  value: _selectedCountry,
                  decoration: InputDecoration(
                    // Border and fill from app theme
                    prefixIcon: const Icon(Icons.public_outlined),
                    helperText:
                        'Sets currency: ${_selectedCountry.currencySymbol}  '
                        '|  Tax: ${_selectedCountry.taxLabel} ${_selectedCountry.defaultTaxRate}%',
                    helperMaxLines: 2,
                  ),
                  // Build one item per supported country from kSupportedCountries list
                  items: kSupportedCountries.map((country) {
                    return DropdownMenuItem<CountryData>(
                      value: country, // CountryData object as value
                      child: Row(
                        children: [
                          // Country name
                          Text(country.countryName),
                          const SizedBox(width: 8),
                          // Currency symbol in grey so user knows what they are picking
                          Text(
                            '(${country.currencySymbol})',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (CountryData? selected) {
                    // When user picks a country, update _selectedCountry
                    // setState triggers rebuild which updates:
                    //   - _taxIdLabel and _taxIdHint for the tax field below
                    //   - helperText showing the currency and tax rate
                    if (selected != null) {
                      // setState(() => _selectedCountry = selected); // [kept from before]
                      setState(() {
                        _selectedCountry = selected;
                        // each country has its own usual fiscal year
                        _fiscalStartMonth =
                            _usualFiscalStart(selected.countryCode);
                      });
                    }
                  },
                ),
              ),
              const SizedBox(height: 20),

              // ── FISCAL YEAR (required) ────────────────────────────────────
              // Used for document numbers and yearly reports
              DropdownButtonFormField<int>(
                // new key per country, so the usual month is shown again
                key: ValueKey('fiscal-${_selectedCountry.countryCode}'),
                initialValue: _fiscalStartMonth,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Fiscal year starts in *',
                  helperText: 'Used for document numbers and yearly reports',
                  prefixIcon: Icon(Icons.calendar_month_outlined),
                ),
                items: [
                  for (var m = 1; m <= 12; m++)
                    DropdownMenuItem(value: m, child: Text(_months[m - 1])),
                ],
                validator: (m) =>
                    m == null ? 'Choose when your fiscal year starts' : null,
                onChanged: (m) {
                  if (m != null) setState(() => _fiscalStartMonth = m);
                },
              ),
              const SizedBox(height: 20),

              // ── TAX ID FIELD ──────────────────────────────────────────────
              // Label and hint change based on selected country (see _taxIdLabel getter)
              // India shows GSTIN with strict regex validation
              // UAE shows TRN, others show generic Tax ID

              TextFormField(
                controller: _taxIdCtrl,
                // Force uppercase for GSTIN (India) since it must be uppercase
                textCapitalization: _selectedCountry.countryCode == 'IN'
                    ? TextCapitalization.characters // GSTIN: all caps
                    : TextCapitalization.none,
                textInputAction: TextInputAction.next, // next field on keyboard
                // validator runs when Form.validate() is called
                validator: _validateTaxId,
                decoration: InputDecoration(
                  labelText: _taxIdLabel, // GSTIN / TRN / VAT Reg No
                  hintText: _taxIdHint, // example value
                  errorMaxLines: 3,
                  prefixIcon: const Icon(Icons.receipt_long_outlined),
                ),
              ),
              const SizedBox(height: 16),

              // ── PHONE ─────────────────────────────────────────────────────
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone, // shows phone keyboard
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Phone Number (optional)',
                  hintText: '+91 98765 43210',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                // No validator - phone is optional, any format accepted
              ),
              const SizedBox(height: 16),

              // ── ADDRESS ───────────────────────────────────────────────────
              TextFormField(
                controller: _addressCtrl,
                maxLines: 3, // multi-line address box
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Street Address (optional)',
                  hintText: 'Building / Street / Area',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  alignLabelWithHint: true, // label aligns to top of multi-line
                ),
              ),
              const SizedBox(height: 16),

              // ── CITY, STATE, PIN ──────────────────────────────────────────
              // Two per row on wide screens, one per row on phones (R-41)
              ResponsiveFields(gap: 16, children: [
                TextFormField(
                  controller: _cityCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'City',
                    hintText: 'Bengaluru',
                  ),
                ),
                // India: type to search the state list (R-46)
                StateField(
                  controller: _stateCtrl,
                  india: _selectedCountry.countryCode == 'IN',
                  label: stateLabel(_selectedCountry.countryCode),
                ),
                TextFormField(
                  controller: _pincodeCtrl,
                  keyboardType: _selectedCountry.countryCode == 'IN'
                      ? TextInputType.number
                      : TextInputType.text,
                  textInputAction: TextInputAction.done,
                  validator: (v) =>
                      checkPostalCode(_selectedCountry.countryCode, v),
                  decoration: InputDecoration(
                    labelText:
                        '${postalCodeLabel(_selectedCountry.countryCode)} (optional)',
                    hintText:
                        _selectedCountry.countryCode == 'IN' ? '400001' : null,
                    prefixIcon: const Icon(Icons.markunread_mailbox_outlined),
                  ),
                ),
              ]),
              const SizedBox(height: 32),

              // ↓↓ [kept from before] old city / state / PIN fields
              // // ── CITY + STATE ROW ──────────────────────────────────────────
              // // Two fields side by side using Row + Expanded
              // Row(
              //   crossAxisAlignment: CrossAxisAlignment.start,
              //   children: [
              //     // City field - takes half the row
              //     Expanded(
              //       child: TextFormField(
              //         controller: _cityCtrl,
              //         textCapitalization:
              //             TextCapitalization.words, // Title Case
              //         textInputAction: TextInputAction.next,
              //         decoration: const InputDecoration(
              //           labelText: 'City',
              //           hintText: 'Bengaluru',
              //         ),
              //       ),
              //     ),
              //     const SizedBox(width: 12), // gap between the two fields
              //     // State/Province field - takes other half
              //     Expanded(
              //       child: TextFormField(
              //         controller: _stateCtrl,
              //         textCapitalization: TextCapitalization.words,
              //         textInputAction: TextInputAction.next,
              //         decoration: InputDecoration(
              //           // Label adapts to country: 'State' for India, 'Province' etc.
              //           labelText: _selectedCountry.countryCode == 'AE' ||
              //                   _selectedCountry.countryCode == 'SA'
              //               ? 'Emirate / Region' // UAE and Saudi use Emirate
              //               : 'State / Province', // everyone else
              //           hintText: _selectedCountry.countryCode == 'IN'
              //               ? 'Karnataka' // India hint
              //               : _selectedCountry.countryCode == 'AE'
              //                   ? 'Dubai' // UAE hint
              //                   : 'State', // fallback hint
              //         ),
              //       ),
              //     ),
              //   ],
              // ),
              // const SizedBox(height: 16),
              //
              // // ── PINCODE ROW ───────────────────────────────────────────────
              // // Full width for pincode (simpler layout on smaller screens)
              // TextFormField(
              //   controller: _pincodeCtrl,
              //   keyboardType: TextInputType.number, // numeric keyboard
              //   textInputAction:
              //       TextInputAction.done, // 'Done' button on keyboard
              //   decoration: InputDecoration(
              //     // Label adapts to country
              //     labelText: switch (_selectedCountry.countryCode) {
              //       'IN' => 'PIN Code (optional)', // India uses PIN code
              //       'AE' => 'P.O. Box (optional)', // UAE uses P.O. Box
              //       'NG' => 'Postal Code (optional)',
              //       _ => 'ZIP / Postal Code (optional)',
              //     },
              //     hintText: _selectedCountry.countryCode == 'IN'
              //         ? '400001' // India: 6-digit PIN
              //         : '00000', // generic hint
              //     prefixIcon: const Icon(Icons.markunread_mailbox_outlined),
              //   ),
              // ),
              // const SizedBox(height: 32),
              // ↑↑ end

              // ── CURRENCY SUMMARY CARD ─────────────────────────────────────
              // Shows the user what they are committing to before saving
              // Helps them confirm the country selection is correct
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  // Light primary tint background
                  color: AppColors.primary.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your Invoice Settings',
                      style: AppTextStyles.labelMedium.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Show each i18n setting derived from selected country
                    _SettingRow(
                      label: 'Currency',
                      // Shows both symbol and ISO code e.g. 'Rs. (INR)'
                      value: '${_selectedCountry.currencySymbol}'
                          ' (${_selectedCountry.currencyCode})',
                    ),
                    _SettingRow(
                      label: 'Tax Label',
                      value: _selectedCountry.taxLabel, // GST / VAT / Tax
                    ),
                    _SettingRow(
                      label: 'Default Tax Rate',
                      // toStringAsFixed(1) shows one decimal e.g. '18.0%'
                      value:
                          '${_selectedCountry.defaultTaxRate.toStringAsFixed(1)}%',
                    ),
                    _SettingRow(
                      label: 'Number Format',
                      // Show example of how large numbers will be formatted
                      value: _selectedCountry.useLakhFormat
                          ? '1,00,000 (Lakh)' // India/Bangladesh
                          : '100,000 (Standard)', // all others
                    ),
                    const SizedBox(height: 4),
                    // Reassurance text that settings can be changed later
                    Text(
                      'These can be changed in Settings > Business Profile anytime.',
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // ── SAVE BUTTON ───────────────────────────────────────────────
              SizedBox(
                width: double.infinity, // full-width button
                child: ElevatedButton(
                  // Disable button while save is in progress
                  onPressed: _saving ? null : _onSave,
                  child: _saving
                      // Show spinner while Supabase update is in progress
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      // Normal button label
                      : const Text('Save and Continue'),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                  onPressed: () => context.push(AppRoutes.joinBusiness),
                  child: const Text(
                      'Have an invite code? Join a business instead')),

              const SizedBox(height: 12),

              // ── SKIP LINK (duplicate at bottom for visibility) ─────────────
              // Center(
              //   child: TextButton(
              //     onPressed: _onSkip,
              //     child: Text(
              //       'Skip for now',
              //       style: TextStyle(color: Colors.grey.shade600),
              //     ),
              //   ),
              // ),
              const SizedBox(height: 32), // bottom padding for scroll
            ],
          ),
        ),
      ),
    );
  }
}

// ── HELPER WIDGET ──────────────────────────────────────────────────────────────

// _SettingRow displays one label + value pair in the currency summary card
// Used to show currency, tax label, tax rate, number format
class _SettingRow extends StatelessWidget {
  final String label; // left side: e.g. 'Currency'
  final String value; // right side: e.g. 'Rs. (INR)'

  const _SettingRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          // Label in grey - min width so values line up
          SizedBox(
            width: 130,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ),
          // Value in dark text - bold for prominence
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// import 'package:flutter/material.dart';
// import 'package:go_router/go_router.dart';

// class OnboardingScreen extends StatelessWidget {
//   const OnboardingScreen({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('Business Setup'),
//       ),
//       body: Center(
//         child: ElevatedButton(
//             onPressed: () => context.go('/dashboard'),
//             child: const Text('Continue')),
//       ),
//     );
//   }
// }
