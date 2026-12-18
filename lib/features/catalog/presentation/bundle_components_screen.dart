// Components of a bundle / combo (BOM).
// Add items (goods or services), quantity, "free" (e.g. free installation),
// and the bundle discount %. The bundle price = sum of components − discount.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/product.dart';
import '../../../shared/widgets/responsive_body.dart';
import '../../business/application/business_providers.dart';
import '../../invoices/presentation/widgets/product_picker_sheet.dart';
import '../data/bundle_repository.dart';

class BundleComponentsScreen extends ConsumerStatefulWidget {
  final Product bundle;
  const BundleComponentsScreen({super.key, required this.bundle});
  @override
  ConsumerState<BundleComponentsScreen> createState() =>
      _BundleComponentsScreenState();
}

class _BundleComponentsScreenState
    extends ConsumerState<BundleComponentsScreen> {
  List<BundleComponent> _items = [];
  late final TextEditingController _discCtrl;
  // GST of the bundle (method, principal/charged item, custom rate + HSN)
  BundleSettings _tax = const BundleSettings();
  final _rateCtrl = TextEditingController();
  final _hsnCtrl = TextEditingController();
  bool _loading = true, _saving = false;

  @override
  void initState() {
    super.initState();
    _discCtrl = TextEditingController(
        text: widget.bundle.bundleDiscountPct == 0
            ? ''
            : widget.bundle.bundleDiscountPct.toString());
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // BundleRepository().getComponents(widget.bundle.id).then((list) {
    //   if (mounted) setState(() {
    //     _items = list;
    //     _loading = false;
    //   });
    // }).catchError((e) {
    // ↑↑ [kept from before] end
    // Load the items and the bundle's GST settings together
    Future.wait([
      BundleRepository().getComponents(widget.bundle.id),
      BundleRepository().getSettings(widget.bundle.id),
    ]).then((r) {
      if (!mounted) return;
      final s = r[1] as BundleSettings;
      setState(() {
        _items = r[0] as List<BundleComponent>;
        _tax = s;
        _rateCtrl.text = s.customRate == null
            ? ''
            : s.customRate!.toStringAsFixed(
                s.customRate == s.customRate!.roundToDouble() ? 0 : 2);
        _hsnCtrl.text = s.customHsn ?? '';
        _loading = false;
      });
    }).catchError((e) {
      if (mounted) {
        setState(() => _loading = false);
        _snack('Could not load components: $e', error: true);
      }
    });
  }

  @override
  void dispose() {
    _discCtrl.dispose();
    _rateCtrl.dispose();
    _hsnCtrl.dispose();
    super.dispose();
  }

  void _snack(String m, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m),
          backgroundColor: error ? AppColors.error : AppColors.success));

  double get _discount =>
      (double.tryParse(_discCtrl.text) ?? 0).clamp(0, 100).toDouble();

  Future<void> _add() async {
    await ProductPickerSheet.show(
      context: context,
      bizId: widget.bundle.businessId,
      onSelect: (p) {
        if (p.id == widget.bundle.id) {
          _snack('A bundle cannot contain itself', error: true);
          return;
        }
        if (p.isBundle) {
          _snack(
              'Add the items of "${p.name}" one by one (no bundle inside a bundle)',
              error: true);
          return;
        }
        final i = _items.indexWhere((c) => c.product.id == p.id);
        setState(() {
          if (i >= 0) {
            _items[i] = _items[i].copyWith(qty: _items[i].qty + 1);
          } else {
            _items = [..._items, BundleComponent(product: p)];
          }
        });
      },
    );
  }

  Future<void> _save() async {
    // Custom GST needs a rate
    if (_tax.method == kBundleMethodCustom &&
        double.tryParse(_rateCtrl.text.trim()) == null) {
      _snack('Enter the GST rate for this bundle', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await BundleRepository()
          .saveComponents(widget.bundle.businessId, widget.bundle.id, _items);
      // Discount % and the shown price live on the bundle product
      final price = BundleRepository.bundlePrice(_items, _discount);
      await supabase.from('products').update({
        'bundle_discount_pct': _discount,
        'selling_price': price,
      }).eq('id', widget.bundle.id);
      // GST method of the bundle (picked item must still be in the bundle)
      final mainStillIn = _items.any((c) => c.product.id == _tax.mainProductId);
      await BundleRepository().saveSettings(
          widget.bundle.id,
          BundleSettings(
            method: _tax.method,
            mainProductId: mainStillIn ? _tax.mainProductId : null,
            customRate: double.tryParse(_rateCtrl.text.trim()),
            customHsn: _hsnCtrl.text.trim(),
          ));
      if (!mounted) return;
      _snack('Bundle saved');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack('Could not save: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    String fmt(int p) => CurrencyFormatter.format(p,
        sym: biz?.currencySymbol ?? '', lakh: biz?.useLakhFormat ?? true);
    final gross = _items.fold<double>(
        0, (s, c) => s + (c.isFree ? 0 : c.product.sellingPrice * c.qty));
    final price = BundleRepository.bundlePrice(_items, _discount);

    return Scaffold(
      appBar: CustomAppBar(title: 'Bundle · ${widget.bundle.name}', actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilledButton(
              onPressed: _saving ? null : _save, child: const Text('Save')),
        ),
      ]),
      body: ResponsiveBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                children: [
                  ResponsiveRow(children: [
                    TextField(
                      controller: _discCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'^\d{0,3}\.?\d{0,2}'))
                      ],
                      decoration: const InputDecoration(
                          labelText: 'Bundle discount %',
                          hintText: 'e.g. 10',
                          border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                    OutlinedButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Add item'),
                        onPressed: _add),
                  ]),
                  const SizedBox(height: 12),
                  if (_items.isEmpty)
                    const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                            child: Text('No items yet. Tap "Add item".')))
                  else
                    for (var i = 0; i < _items.length; i++)
                      Card(
                        child: ListTile(
                          title: Text(_items[i].product.name),
                          subtitle: Text(_items[i].isFree
                              ? 'Free'
                              : '${fmt(_items[i].product.sellingPrice)} each'),
                          trailing: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                IconButton(
                                    tooltip: 'Less',
                                    icon:
                                        const Icon(Icons.remove_circle_outline),
                                    onPressed: () => setState(() {
                                          final q = _items[i].qty - 1;
                                          if (q <= 0) {
                                            _items = [..._items]..removeAt(i);
                                          } else {
                                            _items[i] =
                                                _items[i].copyWith(qty: q);
                                          }
                                        })),
                                Text(_items[i].qty ==
                                        _items[i].qty.roundToDouble()
                                    ? _items[i].qty.toStringAsFixed(0)
                                    : _items[i].qty.toString()),
                                IconButton(
                                    tooltip: 'More',
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () => setState(() => _items[i] =
                                        _items[i]
                                            .copyWith(qty: _items[i].qty + 1))),
                                FilterChip(
                                    label: const Text('Free'),
                                    selected: _items[i].isFree,
                                    onSelected: (v) => setState(() =>
                                        _items[i] =
                                            _items[i].copyWith(isFree: v))),
                              ]),
                        ),
                      ),
                  const Divider(height: 32),
                  _row('Items total', fmt(gross.round())),
                  _row(
                      'Discount ${_discount.toStringAsFixed(_discount == _discount.roundToDouble() ? 0 : 2)}%',
                      '- ${fmt((gross - price).round())}'),
                  _row('Bundle price', fmt(price), bold: true),
                  const SizedBox(height: 8),
                  // ↓↓ [kept from before] old note, replaced below
                  // const Text(
                  //     'On the bill the bundle becomes its items, each with its own GST rate; the discount is applied to each line. Check the GST treatment of combos with your CA.',
                  //     style: TextStyle(color: Colors.grey, fontSize: 12)),
                  // ↑↑ [kept from before] end
                  const Divider(height: 32),
                  _gstSection(fmt, price),
                ],
              ),
      ),
    );
  }

  // ── GST of the bundle ────────────────────────────────────────────────
  Widget _gstSection(String Function(int) fmt, int price) {
    final method = bundleTaxMethodFor(_tax.method);
    final mainId = _items.any((c) => c.product.id == _tax.mainProductId)
        ? _tax.mainProductId
        : null; // null = highest-priced item
    // What the bill will show (same logic as on the invoice)
    final preview = _items.isEmpty
        ? null
        : BundleSettings(
            method: _tax.method,
            mainProductId: mainId,
            customRate: double.tryParse(_rateCtrl.text.trim()),
            customHsn: _hsnCtrl.text.trim(),
          ).resolve(widget.bundle, _items);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('GST on this bundle',
          style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      ButtonTheme(
        alignedDropdown: true,
        child: DropdownButtonFormField<String>(
          borderRadius: BorderRadius.circular(12.0),
          // isExpanded: true,
          initialValue: method.key,
          decoration: const InputDecoration(
              labelText: 'How GST is charged', border: OutlineInputBorder()),
          items: [
            for (final m in kBundleTaxMethods)
              DropdownMenuItem(value: m.key, child: Text(m.label)),
          ],
          onChanged: (v) =>
              setState(() => _tax = _tax.copyWith(method: v ?? method.key)),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(method.help,
            style: const TextStyle(color: Colors.grey, fontSize: 12)),
      ),
      // Principal item (option 1) / charged item (option 3)
      if (method.needsMainItem && _items.isNotEmpty)
        ButtonTheme(
          alignedDropdown: true,
          child: DropdownButtonFormField<String>(
            borderRadius: BorderRadius.circular(12.0),
            // isExpanded: true,
            initialValue: mainId ?? '',
            decoration: InputDecoration(
                labelText: method.key == kBundleMethodCharged
                    ? 'Charged item'
                    : 'Principal item',
                border: const OutlineInputBorder()),
            items: [
              const DropdownMenuItem(
                  value: '', child: Text('Highest-priced item (automatic)')),
              for (final c in _items)
                DropdownMenuItem(
                    value: c.product.id,
                    child: Text(
                        '${c.product.name} · ${c.product.taxRate.toStringAsFixed(c.product.taxRate == c.product.taxRate.roundToDouble() ? 0 : 2)}% GST',
                        overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _tax = (v == null || v.isEmpty)
                ? _tax.copyWith(clearMain: true)
                : _tax.copyWith(mainProductId: v)),
          ),
        ),
      // Custom rate + HSN
      if (method.key == kBundleMethodCustom)
        ResponsiveRow(children: [
          TextField(
            controller: _rateCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d{0,3}\.?\d{0,2}'))
            ],
            decoration: const InputDecoration(
                labelText: 'GST rate % *',
                hintText: 'e.g. 5 or 18',
                border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _hsnCtrl,
            decoration: const InputDecoration(
                labelText: 'HSN / SAC (optional)',
                border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
        ]),
      if (preview != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(8)),
          child: Text(
            'On the bill: "${preview.lineName}" ${fmt(price)} at '
            '${preview.rate.toStringAsFixed(preview.rate == preview.rate.roundToDouble() ? 0 : 2)}% GST'
            '${(preview.hsn ?? '').isEmpty ? '' : ' (HSN ${preview.hsn})'}.\n'
            'Its items are listed at ${fmt(0)} (can be hidden in Printer settings). '
            'Price ${widget.bundle.taxInclusive ? 'includes' : 'excludes'} GST, '
            'as set on the bundle product.',
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ],
      const SizedBox(height: 8),
      const Text('Check the GST treatment of combos with your CA.',
          style: TextStyle(color: Colors.grey, fontSize: 12)),
    ]);
  }

  Widget _row(String l, String r, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
              child: Text(l,
                  style: TextStyle(
                      fontWeight: bold ? FontWeight.bold : FontWeight.normal))),
          Text(r,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        ]),
      );
}
