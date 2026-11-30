import 'package:flutter/material.dart';
import 'package:tradeflow/shared/models/purchase_bill.dart';

Map<String, double> stockDelta(
    List<PurchaseBillItem> before, List<PurchaseBillItem> after) {
  final d = <String, double>{};
  for (final i in before) {
    if (i.productId != null)
      d[i.productId!] = (d[i.productId!] ?? 0) - i.quantity;
  }
  for (final i in after) {
    if (i.productId != null)
      d[i.productId!] = (d[i.productId!] ?? 0) + i.quantity;
  }
  return d;
}

/// verb: 'edit' or 'delete'. A plain edit with no risk saves without asking.
Future<bool> confirmBillChange(BuildContext context,
    {required String verb,
    required List<String> negative,
    required DateTime billDate}) async {
  final now = DateTime.now();
  final past = billDate.year < now.year ||
      (billDate.year == now.year && billDate.month < now.month);
  if (verb == 'edit' && negative.isEmpty && !past) return true;

  final isDelete = verb == 'delete';
  final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: Text(isDelete
                  ? 'Delete this bill?'
                  : 'Save changes to this bill?'),
              content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isDelete)
                      const Text(
                          'The stock this bill added will be removed and the vendor balance reduced. This cannot be undone.'),
                    if (negative.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                              'Stock would go below zero for: ${negative.join(', ')}. '
                              'These goods may already have been sold.')),
                    if (past)
                      const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                              'This bill is from an earlier month. If you have already filed GST for that month, '
                              'changing it alters your input tax credit there. Check with your CA first.')),
                  ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                ElevatedButton(
                    style: isDelete
                        ? ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white)
                        : null,
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(isDelete ? 'Delete' : 'Save')),
              ]));
  return ok == true;
}
