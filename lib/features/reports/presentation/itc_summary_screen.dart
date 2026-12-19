import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../features/business/application/business_providers.dart';
import '../../purchases/data/purchase_bill_repository.dart';
import '../application/gst_report_providers.dart';
import '../presentation/widget/gst_period_picker.dart';
import '../../purchase_orders/application/purchase_order_providers.dart';
import '../../purchase_orders/domain/purchase_order_models.dart';

class ItcSummaryScreen extends ConsumerWidget {
  const ItcSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(gstReportPeriodNotifierProvider);
    final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;

    return Scaffold(
      appBar: AppBar(title: const Text('Input Tax Credit')),
      body: bizId == null
          ? const SizedBox.shrink()
          : StreamBuilder(
              stream: PurchaseBillRepository()
                  .streamForPeriod(bizId, period.start, period.end),
              builder: (context, snapshot) {
                final bills = snapshot.data ?? [];
                var cgst = 0, sgst = 0, igst = 0, ugst = 0;
                for (final b in bills) {
                  cgst += b.cgstTotal;
                  sgst += b.sgstTotal;
                  igst += b.igstTotal;
                  ugst += b.ugstTotal;
                }
                // ↓↓ [kept from before] old code, replaced below – safe to delete later
                // [kept from before] final totalItc = cgst + sgst + igst + ugst;
                // ↑↑ [kept from before] end
                // D-46: tax on non-deductible lines is shown but not claimed
                final blocked = ref
                        .watch(itcBlockedProvider((
                          bizId: bizId,
                          start: period.start,
                          end: period.end
                        )))
                        .asData
                        ?.value ??
                    ItcBlocked.zero;
                final purchaseTax = cgst + sgst + igst + ugst;
                cgst -= blocked.cgst;
                sgst -= blocked.sgst;
                igst -= blocked.igst;
                ugst -= blocked.ugst;
                final totalItc = cgst + sgst + igst + ugst;

                // Step 5: business cannot claim ITC (Billing options)
                final itcAllowed = ref
                        .watch(activeBusinessProvider)
                        .asData
                        ?.value
                        ?.itcEligible ??
                    true;
                return ListView(padding: const EdgeInsets.all(16), children: [
                  if (!itcAllowed)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          border: Border.all(color: Colors.orange.shade300),
                          borderRadius: BorderRadius.circular(8)),
                      child: const Text(
                          'Input tax credit is OFF for this business (Admin → Billing options). '
                          'The tax below is for your records only and is not deducted in GSTR-3B.'),
                    ),
                  GstPeriodPicker(
                      label: period.label,
                      onPrevious: () => ref
                          .read(gstReportPeriodNotifierProvider.notifier)
                          .previous(),
                      onNext: () => ref
                          .read(gstReportPeriodNotifierProvider.notifier)
                          .next()),
                  const SizedBox(height: 20),
                  _row('Purchase Bills', '${bills.length}'),
                  const Divider(),
                  _row('CGST Credit', 'Rs.${(cgst / 100).toStringAsFixed(2)}'),
                  _row('SGST Credit', 'Rs.${(sgst / 100).toStringAsFixed(2)}'),
                  _row('IGST Credit', 'Rs.${(igst / 100).toStringAsFixed(2)}'),
                  _row('UGST Credit', 'Rs.${(ugst / 100).toStringAsFixed(2)}'),
                  const Divider(),
                  // D-46: purchase tax split into claimable / not claimable
                  _row('GST on purchase bills',
                      'Rs.${(purchaseTax / 100).toStringAsFixed(2)}'),
                  _row('Less: non-deductible GST',
                      '-Rs.${(blocked.total / 100).toStringAsFixed(2)}'),
                  _row('Total Input Tax Credit',
                      'Rs.${(totalItc / 100).toStringAsFixed(2)}',
                      bold: true),
                ]);
              }),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Text(label,
            style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
        const Spacer(),
        Text(value,
            style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: bold ? 16 : 14)),
      ]));
}
