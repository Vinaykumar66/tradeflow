// State field for addresses (customers, vendors).
//  • India (2026-12-26b): type to search – the list shows matching states /
//    Union Territories (kIndianStates) as you type; pick one, or type the
//    full name or GST code (29) and it is corrected to the list name when
//    you leave the field, so the CGST+SGST / IGST split works
//  • other countries: a normal text box
// The value lives in [controller] (so the GSTIN can fill it in from code).
// A saved value that is not in the list (old free text) is shown as it is,
// but Save asks to pick a state from the list (wrong names break the GST
// split). Empty is allowed.

import 'package:flutter/material.dart';
import '../../core/constants/indian_states.dart';

class StateField extends StatefulWidget {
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
  State<StateField> createState() => _StateFieldState();
}

class _StateFieldState extends State<StateField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // leaving the field: "karnataka" / "29" -> "Karnataka"
    _focus.addListener(() {
      if (!_focus.hasFocus && widget.india) _fixToListName();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _fixToListName() {
    final match = matchIndianState(widget.controller.text);
    if (match != null && match != widget.controller.text) {
      widget.controller.text = match;
    }
  }

  /// States whose name or code contains the typed text (all when empty)
  Iterable<IndianState> _options(TextEditingValue value) {
    final q = value.text.trim().toLowerCase();
    if (q.isEmpty) return kIndianStates;
    return kIndianStates
        .where((s) => s.name.toLowerCase().contains(q) || s.code.startsWith(q));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.india) {
      return TextFormField(
          controller: widget.controller,
          decoration: InputDecoration(labelText: widget.label));
    }
    return Autocomplete<IndianState>(
      // the field uses our controller, so GSTIN fill-in shows here too
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: _options,
      displayStringForOption: (s) => s.name,
      onSelected: (s) => widget.controller.text = s.name,
      fieldViewBuilder: (context, controller, focusNode, onSubmit) =>
          TextFormField(
        controller: controller,
        focusNode: focusNode,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: 'Type to search, e.g. Karn',
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        onFieldSubmitted: (_) {
          onSubmit(); // picks the first match when the list is open
          _fixToListName();
        },
        // empty is allowed; anything else must be a state from the list
        validator: (v) {
          final t = (v ?? '').trim();
          if (t.isEmpty || matchIndianState(t) != null) return null;
          return 'Pick a state from the list';
        },
      ),
      // the drop-down list: same width as the field, scrolls, max ~6 rows
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(12.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280, maxWidth: 420),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (context, i) {
                final s = options.elementAt(i);
                return ListTile(
                  dense: true,
                  title: Text(s.name),
                  trailing: Text(s.code),
                  onTap: () => onSelected(s),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// [kept from before] dropdown version (no typing)
// class StateField extends StatelessWidget {
//   final TextEditingController controller;
//   final bool india;
//   final String label;
//   const StateField({
//     super.key,
//     required this.controller,
//     this.india = true,
//     this.label = 'State',
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     if (!india) {
//       return TextFormField(
//           controller: controller,
//           decoration: InputDecoration(labelText: label));
//     }
//     // rebuilds when the GSTIN fills in the state
//     return ListenableBuilder(
//       listenable: controller,
//       builder: (context, _) {
//         final current = controller.text.trim();
//         final inList = matchIndianState(current);
//         final extra = current.isNotEmpty && inList == null ? current : null;
//         return ButtonTheme(
//           alignedDropdown: true,
//           child: DropdownButtonFormField<String>(
//             // a new key when the value changes from outside (GSTIN)
//             key: ValueKey('state-${inList ?? extra ?? ''}'),
//             initialValue: inList ?? extra,
//             isExpanded: true,
//             borderRadius: BorderRadius.circular(12.0),
//             decoration: InputDecoration(labelText: label),
//             items: [
//               if (extra != null)
//                 DropdownMenuItem(
//                     value: extra, child: Text('$extra (not in the list)')),
//               for (final s in kIndianStates)
//                 DropdownMenuItem(
//                     value: s.name,
//                     child: Text('${s.name}  (${s.code})',
//                         overflow: TextOverflow.ellipsis)),
//             ],
//             onChanged: (v) => controller.text = v ?? '',
//           ),
//         );
//       },
//     );
//   }
// }
// [kept from before] end
