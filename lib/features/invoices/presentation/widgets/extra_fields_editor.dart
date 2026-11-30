import 'package:flutter/material.dart';
import 'package:tradeflow/features/invoices/templates/template_config.dart'; // for kExtraFieldLabels

/// The 11 reference fields printed at the top right of a Vin-style bill.
const kDefaultReferenceFields = [
  'delivery_note',
  'mode_of_payment',
  'reference_no',
  'other_references',
  'buyer_order_no',
  'buyer_order_date',
  'dispatch_doc_no',
  'delivery_note_date',
  'dispatched_through',
  'destination',
  'terms_of_delivery',
];

/// A collapsible card with one text box per reference field.
class ExtraFieldsEditor extends StatelessWidget {
  final List<String> keys; // which fields to ask for
  final Map<String, dynamic> values; // what has been typed so far
  final void Function(String key, String value) onChanged;
  final bool initiallyExpanded;
  const ExtraFieldsEditor(
      {super.key,
      required this.keys,
      required this.values,
      required this.onChanged,
      this.initiallyExpanded = false});

  @override
  Widget build(BuildContext context) {
    if (keys.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: initiallyExpanded,
      title: const Text('Dispatch & reference details (optional)'),
      subtitle: const Text('Delivery note, order number, destination...'),
      children: [
        for (final k in keys)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: TextFormField(
              initialValue: '${values[k] ?? ''}',
              decoration: InputDecoration(
                  labelText: kExtraFieldLabels[k] ?? k,
                  isDense: true,
                  border: const OutlineInputBorder()),
              onChanged: (text) => onChanged(k, text.trim()),
            ),
          ),
      ],
    );
  }
}

// import 'package:flutter/material.dart';
// import 'package:tradeflow/features/invoices/templates/template_config.dart'; // kExtraFieldLabels

// /// The "Additional details" box on the invoice screen: one text box per reference field.
// class ExtraFieldsEditor extends StatelessWidget {
//   final List<String> keys; // which fields to ask for
//   final Map<String, dynamic> values; // what has been typed so far
//   final void Function(String key, String value) onChanged;
//   const ExtraFieldsEditor(
//       {super.key,
//       required this.keys,
//       required this.values,
//       required this.onChanged});

//   @override
//   Widget build(BuildContext context) {
//     if (keys.isEmpty) return const SizedBox.shrink();
//     return ExpansionTile(
//       tilePadding: EdgeInsets.zero,
//       title: const Text('Additional details (optional)'),
//       subtitle: const Text('Delivery note, order number, dispatch details...'),
//       children: [
//         for (final k in keys)
//           Padding(
//             padding: const EdgeInsets.only(bottom: 8),
//             child: TextFormField(
//               initialValue: '${values[k] ?? ''}',
//               decoration: InputDecoration(
//                   labelText: kExtraFieldLabels[k] ?? k,
//                   isDense: true,
//                   border: const OutlineInputBorder()),
//               onChanged: (text) => onChanged(k, text.trim()),
//             ),
//           ),
//       ],
//     );
//   }
// }
