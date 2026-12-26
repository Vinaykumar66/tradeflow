// State field for addresses (customers, vendors).
//  • India: a dropdown of states / Union Territories (kIndianStates), so the
//    name always matches and the CGST+SGST / IGST split works
//  • other countries: a normal text box
// The value lives in [controller] (so the GSTIN can fill it in from code).
// A saved value that is not in the list (old free text) is kept as an extra
// choice, so it is never lost.

import 'package:flutter/material.dart';
import '../../core/constants/indian_states.dart';

class StateField extends StatelessWidget {
  final TextEditingController controller;
  final bool india;
  final String label;
  const StateField({
    super.key,
    required this.controller,
    this.india = true,
    this.label = 'State',
  });

  @override
  Widget build(BuildContext context) {
    if (!india) {
      return TextFormField(
          controller: controller,
          decoration: InputDecoration(labelText: label));
    }
    // rebuilds when the GSTIN fills in the state
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final current = controller.text.trim();
        final inList = matchIndianState(current);
        final extra = current.isNotEmpty && inList == null ? current : null;
        return ButtonTheme(
          alignedDropdown: true,
          child: DropdownButtonFormField<String>(
            // a new key when the value changes from outside (GSTIN)
            key: ValueKey('state-${inList ?? extra ?? ''}'),
            initialValue: inList ?? extra,
            isExpanded: true,
            borderRadius: BorderRadius.circular(12.0),
            decoration: InputDecoration(labelText: label),
            items: [
              if (extra != null)
                DropdownMenuItem(
                    value: extra, child: Text('$extra (not in the list)')),
              for (final s in kIndianStates)
                DropdownMenuItem(
                    value: s.name,
                    child: Text('${s.name}  (${s.code})',
                        overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => controller.text = v ?? '',
          ),
        );
      },
    );
  }
}
