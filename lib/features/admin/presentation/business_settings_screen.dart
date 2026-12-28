// import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tradeflow/core/di/repository_providers.dart';
import 'package:tradeflow/core/router/app_router.dart';
import 'package:tradeflow/features/admin/data/backup_export_service.dart';
import 'package:tradeflow/shared/models/business.dart';
import 'package:tradeflow/shared/models/license_tier.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/config/app_config.dart';
import '../../../core/config/country_tax_config.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/widgets/storage_guard.dart';
import '../../../core/utils/upi_qr_builder.dart';
import '../../../core/utils/fiscal_calendar.dart';
import '../../auth/application/auth_providers.dart';
import '../application/permission_providers.dart';
import 'widgets/business_edit_dialogs.dart';

class BusinessSettingsScreen extends ConsumerStatefulWidget {
  const BusinessSettingsScreen({super.key});
  @override
  ConsumerState<BusinessSettingsScreen> createState() =>
      _BusinessSettingsScreenState();
}

class _BusinessSettingsScreenState
    extends ConsumerState<BusinessSettingsScreen> {
  XFile? _pickedLogo;
  bool _uploading = false;
  bool _exporting = false;
  Future<void> _pickAndUploadLogo() async {
    final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 90);
    if (picked == null) return;

    // else if (fileName.endsWith('.gif')) {
    //   resolvedMimeType = 'image/gif';
    // } else if (fileName.endsWith('.heic')) {
    //   resolvedMimeType = 'image/heic';
    // }
    final biz = ref.read(activeBusinessProvider).asData?.value;

    if (biz == null) return;
    setState(() {
      _pickedLogo = XFile(picked.path);
      _uploading = true;
    });
    try {
      final bytes = await _pickedLogo!.readAsBytes();
      final String fileName = picked.name.toLowerCase();
      String resolvedMimeType = 'image/jpeg';
      if (fileName.endsWith('.png')) {
        resolvedMimeType = 'image/png';
      } else if (fileName.endsWith('.jpg')) {
        resolvedMimeType = 'image/jpg';
      }
      final ok = await ref.read(storageTrackingServiceProvider).hasQuota(
          businessId: biz.id,
          limitBytes: biz.licenseTier.storageLimitBytes,
          newFileSizeBytes: bytes.length);
      if (!ok) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Storage full. Upgrade to upload a logo.')));
        return;
      }
      final result = await ref.read(storageServiceProvider).uploadFile(
          bucket: AppConfig.bucketBusinessLogos,
          bytes: bytes,
          // mimeType: 'image/png');
          mimeType: resolvedMimeType);
      await ref.read(storageTrackingServiceProvider).recordUpload(
          businessId: biz.id,
          uploadedBy: biz.ownerUid ?? '',
          bucket: AppConfig.bucketBusinessLogos,
          filePath: result.url.split('/').last,
          // fileName: 'business_logo.png',
          fileName: 'scaled_shiva wallpaper.png',
          fileSizeBytes: result.fileSizeBytes,
          fileType: 'image',
          entityType: 'business_logo');

      await ref
          .read(updateBusinessNotifierProvider.notifier)
          .update(biz.copyWith(logoUrl: result.url));
    } catch (e) {
      debugPrint(e.toString());
    } finally {
      if (mounted)
        setState(() {
          _uploading = false;
        });
    }
  }

  Future<void> _editUpiId(Business biz) async {
    final ctrl = TextEditingController(text: biz.upiId ?? '');
    String? error;
    final result = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setState) => AlertDialog(
                    title: const Text('UPI ID'),
                    content: TextField(
                        controller: ctrl,
                        autocorrect: false,
                        decoration: InputDecoration(
                            hintText: 'yourname@bank', errorText: error)),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel')),
                      ElevatedButton(
                          onPressed: () {
                            final v = ctrl.text.trim();
                            if (v.isNotEmpty && !UpiQrBuilder.isValidVpa(v)) {
                              setState(() => error =
                                  'Enter a valid UPI ID, e.g. name@bank');
                              return;
                            }
                            Navigator.pop(ctx, v);
                          },
                          child: const Text('Save')),
                    ])));
    if (result == null) return;
    // An empty string clears the UPI ID
    await ref
        .read(updateBusinessNotifierProvider.notifier)
        .update(biz.copyWith(upiId: result.isEmpty ? null : result));
  }

  /// Saves the changed business and shows whether it worked.
  Future<void> _saveBusiness(Business changed) async {
    await ref.read(updateBusinessNotifierProvider.notifier).update(changed);
    if (!mounted) return;
    // update() keeps errors in its state instead of throwing them
    final result = ref.read(updateBusinessNotifierProvider);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            result.hasError ? 'Could not save: ${result.error}' : 'Saved'),
        backgroundColor: result.hasError ? Colors.red : null));
  }

  Future<void> _editName(Business biz) async {
    final changed = await showEditNameDialog(context, biz);
    if (changed == null || changed.name == biz.name) return;
    await _saveBusiness(changed);
    // the Switch Business list shows the name too
    if (mounted) ref.invalidate(userBusinessListProvider);
  }

  Future<void> _editAddress(Business biz) async {
    final changed = await showEditAddressDialog(context, biz);
    if (changed != null) await _saveBusiness(changed);
  }

  Future<void> _editTaxId(Business biz, String label) async {
    final changed = await showEditTaxIdDialog(context, biz, label);
    if (changed != null) await _saveBusiness(changed);
  }

  /// Address in one text: street, city, state, PIN, country
  String _addressText(Business? biz) {
    if (biz == null) return 'Not set';
    final parts = [biz.address, biz.city, biz.state, biz.pincode]
        .map((p) => (p ?? '').trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'Not set';
    final country = (biz.country ?? '').trim();
    if (country.isNotEmpty) parts.add(country);
    return parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    // Keeps the save result (and its error) available after saving
    ref.listen(updateBusinessNotifierProvider, (_, __) {});
    final taxCfg = CountryTaxRegistry.forCountry(biz?.countryCode);
    // Only owner and admin may change the business or add a new one (D-28).
    // A waiter/cashier who reaches this screen (old link, typed route) sees
    // a message instead of the settings.
    final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;
    if (role != null && !isFullAccessRole(role)) {
      return const Scaffold(
        appBar: CustomAppBar(title: 'Business Settings'),
        body: Center(
            child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                    'Only the owner or an admin can manage businesses.',
                    textAlign: TextAlign.center))),
      );
    }
    // ref.watch(supabaseAuthStateProvider);

    // final currentUser = supabase.auth.currentUser;
    return Scaffold(
      appBar: CustomAppBar(
        title: 'Business Settings',
        actions: [
          IconButton(
              icon: const Icon(Icons.add_business_rounded),
              tooltip: 'Add Business',
              // onPressed: () => context.go(AppRoutes.onboarding)), // [kept from before]
              // push (not go) keeps this screen underneath, so Back returns here
              onPressed: () => context.push(AppRoutes.onboarding)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Business name', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.storefront_outlined),
            title: Text(biz?.name ?? ''),
            trailing: const Icon(Icons.edit_outlined),
            onTap: biz == null ? null : () => _editName(biz),
          ),
          const SizedBox(height: 24),
          Text('Business Logo', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          StorageGuard(
              child: GestureDetector(
                  onTap: _uploading ? null : _pickAndUploadLogo,
                  child: Container(
                      height: 140,
                      width: 140,
                      decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border)),
                      clipBehavior: Clip.antiAlias,
                      child: _uploading
                          ? const Center(child: CircularProgressIndicator())
                          : (biz?.logoUrl != null)
                              ? Image.network(biz!.logoUrl!, fit: BoxFit.cover)
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                      Icon(
                                        Icons.add_photo_alternate_outlined,
                                        size: 36,
                                        color: Colors.grey,
                                      ),
                                      Text('Add Logo',
                                          style: TextStyle(color: Colors.grey)),
                                    ])))),
          // ── Address (request 2026-12-28) ──────────────────────────────────
          const SizedBox(height: 24),
          Text('Address', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: const Text('Business address'),
            subtitle: Text(_addressText(biz)),
            trailing: const Icon(Icons.edit_outlined),
            onTap: biz == null ? null : () => _editAddress(biz),
          ),
          if (biz != null &&
              biz.countryCode == 'IN' &&
              (biz.state ?? '').trim().isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                  'Add the state: it decides between CGST+SGST and IGST '
                  'on invoices.',
                  style: TextStyle(fontSize: 12, color: Colors.orange)),
            ),
          const SizedBox(height: 24),
          Text('Tax Identification',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ListTile(
            title: Text(taxCfg.taxIdLabel),
            // ↓↓ [kept from before] opened the Tax codes screen
            // subtitle: Text(biz?.gstin ?? 'Not set'),
            // trailing: const Icon(Icons.chevron_right),
            // onTap: () => context.push(AppRoutes.taxCodes),
            // ↑↑ end
            // India: gstin column, other countries: tax_number
            subtitle: Text((biz?.countryCode == 'IN'
                    ? biz?.gstin
                    : biz?.taxNumber) ??
                'Not set'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: biz == null
                ? null
                : () => _editTaxId(biz, taxCfg.taxIdLabel),
          ),
          // ── Fiscal year (request 2026-12-21): drives document numbering
          // (Admin → Number Ranges, {FY} in numbers, yearly reset) and reports
          const SizedBox(height: 24),
          Text('Fiscal year', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (biz != null)
            Builder(builder: (context) {
              final fc = FiscalCalendar(biz.fiscalYearStartMonth.clamp(1, 12));
              final suggested =
                  FiscalCalendar.suggestedStartMonth(biz.countryCode);
              const months = [
                'January', 'February', 'March', 'April', 'May', 'June',
                'July', 'August', 'September', 'October', 'November',
                'December'
              ];
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<int>(
                        value: biz.fiscalYearStartMonth.clamp(1, 12),
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Fiscal year starts in'),
                        items: [
                          for (var m = 1; m <= 12; m++)
                            DropdownMenuItem(
                                value: m,
                                child: Text(m == suggested
                                    ? '${months[m - 1]} (usual for your country)'
                                    : months[m - 1])),
                        ],
                        onChanged: (m) async {
                          if (m == null || m == biz.fiscalYearStartMonth) {
                            return;
                          }
                          final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                      title: const Text('Change fiscal year?'),
                                      content: const Text(
                                          'Documents that restart every fiscal year '
                                          'start a new series from the next document. '
                                          'Numbers already given do not change.'),
                                      actions: [
                                        TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: const Text('Cancel')),
                                        TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: const Text('Change')),
                                      ]));
                          if (ok != true) return;
                          await ref
                              .read(updateBusinessNotifierProvider.notifier)
                              .update(biz.copyWith(fiscalYearStartMonth: m));
                        }),
                    const SizedBox(height: 4),
                    Text(
                        'Current fiscal year: ${fc.label(DateTime.now(), long: true)} '
                        '(${fc.startOf(DateTime.now()).day}/${fc.startOf(DateTime.now()).month}/${fc.startOf(DateTime.now()).year} – '
                        '${fc.endOf(DateTime.now()).day}/${fc.endOf(DateTime.now()).month}/${fc.endOf(DateTime.now()).year}). '
                        'Document number formats: Admin → Number Ranges.',
                        style:
                            const TextStyle(fontSize: 12, color: Colors.grey)),
                  ]);
            }),
          const SizedBox(height: 24),
          Text('Compliance', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          SwitchListTile(
              title: const Text('E-invoicing (IRN)'),
              subtitle: const Text('Requires a GSP account to go live'),
              value: biz?.einvoiceEnabled ?? false,
              // ↓↓ [kept from before] bug: this turned on the e-way bill
              // onChanged: (v) => ref
              //     .read(updateBusinessNotifierProvider.notifier)
              //     .update(biz!.copyWith(ewayBillEnabled: v))),
              // ↑↑ end
              onChanged: biz == null
                  ? null
                  : (v) => _saveBusiness(biz.copyWith(einvoiceEnabled: v))),
          // Own switch; until now the E-invoicing switch controlled this
          SwitchListTile(
              title: const Text('E-way bill'),
              subtitle: const Text('Requires a GSP account to go live'),
              value: biz?.ewayBillEnabled ?? false,
              onChanged: biz == null
                  ? null
                  : (v) => _saveBusiness(biz.copyWith(ewayBillEnabled: v))),
          if (biz?.ewayBillEnabled == true)
            ListTile(
              title: const Text('E-way Bill Threshold'),
              subtitle: Text(
                  'Rs.${((biz?.ewayBillThreshold ?? 5000000) / 100).toStringAsFixed(0)}'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () async {
                final ctrl = TextEditingController(
                    text: ((biz?.ewayBillThreshold ?? 5000000) / 100)
                        .toStringAsFixed(0));
                final result = await showDialog<String>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                            title: const Text('E-Way Bill Threshold (Rs.)'),
                            content: TextField(
                                controller: ctrl,
                                keyboardType: TextInputType.number),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Cancel')),
                              ElevatedButton(
                                  onPressed: () =>
                                      Navigator.pop(ctx, ctrl.text),
                                  child: const Text('Save')),
                            ]));

                if (result != null && biz != null) {
                  final paise =
                      ((double.tryParse(result) ?? 500) * 100).round();
                  ref
                      .read(updateBusinessNotifierProvider.notifier)
                      .update(biz.copyWith(ewayBillThreshold: paise));
                }
              },
            ),
          if (biz?.countryCode == 'IN') ...[
            const SizedBox(height: 24),
            Text('Payments(UPI)',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('UPI ID'),
                subtitle: Text(biz?.upiId ?? 'Not set'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editUpiId(biz!)),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show payment QR on invoices'),
                value: biz?.showUpiQr ?? true,
                onChanged: biz?.upiId == null
                    ? null
                    : (v) => ref
                        .read(updateBusinessNotifierProvider.notifier)
                        .update(biz!.copyWith(showUpiQr: v)))
          ],
          const SizedBox(height: 24),
          Text('Data', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.download_outlined),
              title: const Text('Export All Data'),
              subtitle: const Text('Download a complete backup as JSON file'),
              trailing: _exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.chevron_right),
              onTap: _exporting
                  ? null
                  : () async {
                      setState(() {
                        _exporting = true;
                      });
                      try {
                        await BackupExportService.exportAll(biz!.id, biz.name);
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('Export failed: $e'),
                              backgroundColor: Colors.red));
                        }
                      } finally {
                        if (mounted)
                          setState(() {
                            _exporting = false;
                          });
                      }
                    }),
        ],
      ),
    );
  }
}
