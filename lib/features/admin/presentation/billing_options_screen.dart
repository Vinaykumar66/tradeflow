// Admin → Billing options (owner/admin):
// type of business, tips, input tax credit, and for hotels/restaurants
// the GST option, KOT number reset and how the waiter is chosen.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/business.dart';
import '../../../shared/models/business_type.dart';
import '../../business/application/business_providers.dart';

class BillingOptionsScreen extends ConsumerStatefulWidget {
  const BillingOptionsScreen({super.key});
  @override
  ConsumerState<BillingOptionsScreen> createState() =>
      _BillingOptionsScreenState();
}

class _BillingOptionsScreenState extends ConsumerState<BillingOptionsScreen> {
  Business? _edit; // working copy; saved with the Save button
  bool _saving = false;

  static const _kotResets = {
    'daily': 'Every day',
    'monthly': 'Every month',
    'fiscal_year': 'Every financial year',
    'calendar_year': 'Every calendar year',
    'never': 'Never',
  };

  static const _gstOptions = {
    '5_no_itc': '5% without input tax credit (most restaurants)',
    '18_with_itc':
        '18% with input tax credit (hotel with room tariff above ₹7,500)',
    'not_set': 'Not decided yet',
  };

  void _set(Business b) => setState(() => _edit = b);

  Future<void> _save() async {
    if (_edit == null) return;
    setState(() => _saving = true);
    await ref.read(updateBusinessNotifierProvider.notifier).update(_edit!);
    final st = ref.read(updateBusinessNotifierProvider);
    if (!mounted) return;
    setState(() => _saving = false);
    if (st.hasError) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not save: ${st.error}'),
          backgroundColor: AppColors.error));
      return;
    }
    ref.invalidate(activeBusinessProvider); // screens pick up the new options
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Billing options saved'),
        backgroundColor: AppColors.success));
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.primary, fontWeight: FontWeight.bold)),
      );

  Widget _dropdown(String label, String value, Map<String, String> options,
          ValueChanged<String> onChanged) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: ButtonTheme(
          alignedDropdown: true,
          child: DropdownButtonFormField<String>(
            borderRadius: BorderRadius.circular(12.0),
            key: ValueKey('$label-$value'),
            isExpanded: true,
            initialValue: options.containsKey(value) ? value : null,
            decoration: InputDecoration(
                labelText: label, border: const OutlineInputBorder()),
            items: options.entries
                .map((e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value,
                        maxLines: 2, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bizAsync = ref.watch(activeBusinessProvider);
    final loaded = bizAsync.asData?.value;
    if (loaded == null) {
      return const Scaffold(
          appBar: CustomAppBar(title: 'Billing options'),
          body: Center(child: CircularProgressIndicator()));
    }
    final b = _edit ?? loaded;
    final restaurant = b.businessType == 'restaurant';

    return Scaffold(
      appBar: CustomAppBar(title: 'Billing options', actions: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextButton(
            onPressed: (_saving || _edit == null) ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save'),
          ),
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _heading('Business'),
          _dropdown(
              'Type of business',
              b.businessType,
              {for (final t in kBusinessTypes) t.value: t.label},
              (v) => _set(b.copyWith(businessType: v))),
          _heading('Bills'),
          SwitchListTile(
            title: const Text('Allow tips on bills'),
            subtitle: const Text(
                'Optional amount added at billing. Not taxed and not part of GST reports.'),
            value: b.tipsEnabled,
            onChanged: (v) => _set(b.copyWith(tipsEnabled: v)),
          ),
          SwitchListTile(
            title: const Text('Input tax credit (ITC) allowed'),
            subtitle: const Text(
                'Turn off if your business cannot claim ITC. GSTR-3B then ignores purchase tax.'),
            value: b.itcEligible,
            onChanged: (v) => _set(b.copyWith(itcEligible: v)),
          ),
          if (restaurant) ...[
            _heading('Hotel / restaurant'),
            _dropdown('GST on food', b.restaurantGstOption, _gstOptions, (v) {
              // 5% restaurants cannot claim ITC; 18% (specified premises) can
              _set(b.copyWith(
                  restaurantGstOption: v,
                  itcEligible: v == '5_no_itc'
                      ? false
                      : v == '18_with_itc'
                          ? true
                          : b.itcEligible));
            }),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                  'Confirm the rate with your CA. This also sets the ITC switch above.',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            ),
            _dropdown('KOT number starts again from 1', b.kotNumberingReset,
                _kotResets, (v) => _set(b.copyWith(kotNumberingReset: v))),
            _heading('Waiter on KOT'),
            RadioListTile<String>(
              value: 'login',
              groupValue: b.waiterPickMode,
              title: const Text('Logged-in member'),
              subtitle: const Text(
                  'Each waiter uses their own login; their code is added automatically.'),
              onChanged: (v) => _set(b.copyWith(waiterPickMode: v!)),
            ),
            RadioListTile<String>(
              value: 'dropdown',
              groupValue: b.waiterPickMode,
              title: const Text('Pick from a list'),
              subtitle: const Text(
                  'One shared device; choose the waiter (name + code) on each KOT.'),
              onChanged: (v) => _set(b.copyWith(waiterPickMode: v!)),
            ),
          ],
        ],
      ),
    );
  }
}
