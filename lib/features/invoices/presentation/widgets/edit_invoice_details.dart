import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/core/supabase/supabase_client.dart';
import 'package:tradeflow/features/invoices/application/invoice_providers.dart'; // invoiceDetailProvider
import 'package:tradeflow/shared/models/invoice.dart';
import 'extra_fields_editor.dart';

Future<void> showEditInvoiceDetails(
    BuildContext context, WidgetRef ref, Invoice invoice) async {
  void say(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  // An e-invoiced bill is locked, because its details were already reported
  if (invoice.irn != null) {
    say('This invoice already has an IRN, so its details are locked.');
    return;
  }

  final values = Map<String, dynamic>.from(invoice.extraFields);
  final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: const Text('Dispatch & reference details'),
              content: SizedBox(
                  width: 400,
                  child: SingleChildScrollView(
                      child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: ExtraFieldsEditor(
                        keys: kDefaultReferenceFields,
                        values: values,
                        initiallyExpanded: true,
                        onChanged: (k, v) {
                          if (v.isEmpty) {
                            values.remove(k);
                          } else {
                            values[k] = v;
                          }
                        }),
                  ))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Save')),
              ]));
  if (save != true) return;

  try {
    // .select() returns the changed rows, so a silently blocked update is noticed
    final rows = await supabase
        .from('invoices')
        .update({'extra_fields': values})
        .eq('id', invoice.id)
        .select();
    if (rows.isEmpty) throw Exception('Not saved. Check your permission.');
    ref.invalidate(invoiceDetailProvider(invoice.id));
    say('Details saved.');
  } catch (e) {
    say('Could not save: $e');
  }
}
