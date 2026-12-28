// Edit dialogs opened from Business Settings: name, address and tax number.
// Each returns the changed Business, or null when the user cancels.
// Business Settings does the saving.

import 'package:flutter/material.dart';

import '../../../../core/utils/business_field_rules.dart';
import '../../../../shared/models/business.dart';
import '../../../../shared/widgets/responsive_fields.dart';
import '../../../../shared/widgets/state_field.dart';

Future<Business?> showEditNameDialog(BuildContext context, Business biz) =>
    showDialog<Business>(
        context: context, builder: (_) => _EditNameDialog(biz: biz));

Future<Business?> showEditAddressDialog(BuildContext context, Business biz) =>
    showDialog<Business>(
        context: context, builder: (_) => _EditAddressDialog(biz: biz));

Future<Business?> showEditTaxIdDialog(
        BuildContext context, Business biz, String label) =>
    showDialog<Business>(
        context: context,
        builder: (_) => _EditTaxIdDialog(biz: biz, label: label));

/// Empty text is stored as null
String? _textOrNull(TextEditingController c) {
  final t = c.text.trim();
  return t.isEmpty ? null : t;
}

// ── NAME ─────────────────────────────────────────────────────────────────────
class _EditNameDialog extends StatefulWidget {
  final Business biz;
  const _EditNameDialog({required this.biz});
  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final _ctrl = TextEditingController(text: widget.biz.name);
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final name = _ctrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter your business name');
      return;
    }
    Navigator.pop(context, widget.biz.copyWith(name: name));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Business name'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          helperText: 'Use the name on your tax registration',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: _save,
            child: const Text('Save')),
      ],
    );
  }
}

// ── ADDRESS ──────────────────────────────────────────────────────────────────
class _EditAddressDialog extends StatefulWidget {
  final Business biz;
  const _EditAddressDialog({required this.biz});
  @override
  State<_EditAddressDialog> createState() => _EditAddressDialogState();
}

class _EditAddressDialogState extends State<_EditAddressDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _streetCtrl = TextEditingController(text: widget.biz.address);
  late final _cityCtrl = TextEditingController(text: widget.biz.city);
  late final _stateCtrl = TextEditingController(text: widget.biz.state);
  late final _pinCtrl = TextEditingController(text: widget.biz.pincode);
  String? _stateError; // GSTIN and state do not match

  @override
  void initState() {
    super.initState();
    // No state yet: take it from the GSTIN
    if (_stateCtrl.text.trim().isEmpty) {
      _stateCtrl.text =
          stateOfTaxId(widget.biz.countryCode, widget.biz.gstin) ?? '';
    }
  }

  @override
  void dispose() {
    _streetCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final biz = widget.biz;
    if (!_formKey.currentState!.validate()) return;
    final error =
        checkTaxIdMatchesState(biz.countryCode, biz.gstin, _stateCtrl.text);
    if (error != null) {
      setState(() => _stateError = error);
      return;
    }
    Navigator.pop(
        context,
        biz.copyWith(
          address: _textOrNull(_streetCtrl),
          city: _textOrNull(_cityCtrl),
          state: cleanState(biz.countryCode, _stateCtrl.text),
          pincode: _textOrNull(_pinCtrl),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final country = widget.biz.countryCode;
    return AlertDialog(
      title: const Text('Business address'),
      content: SizedBox(
        width: 640, // wide screens: two fields per row; phones shrink it
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 8), // room for the first label
              ResponsiveFields(children: [
                FullWidthField(
                  child: TextFormField(
                    controller: _streetCtrl,
                    maxLines: 2,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                        labelText: 'Street address',
                        hintText: 'Building / Street / Area'),
                  ),
                ),
                TextFormField(
                  controller: _cityCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'City'),
                ),
                StateField(
                  controller: _stateCtrl,
                  india: country == 'IN',
                  label: stateLabel(country),
                ),
                TextFormField(
                  controller: _pinCtrl,
                  keyboardType: country == 'IN'
                      ? TextInputType.number
                      : TextInputType.text,
                  validator: (v) => checkPostalCode(country, v),
                  decoration:
                      InputDecoration(labelText: postalCodeLabel(country)),
                ),
              ]),
              if (_stateError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_stateError!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        ElevatedButton(
            // the app theme makes buttons full width, so set a size here (R-41)
            style: ElevatedButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: _save,
            child: const Text('Save')),
      ],
    );
  }
}

// ── TAX NUMBER (GSTIN in India) ──────────────────────────────────────────────
class _EditTaxIdDialog extends StatefulWidget {
  final Business biz;
  final String label;
  const _EditTaxIdDialog({required this.biz, required this.label});
  @override
  State<_EditTaxIdDialog> createState() => _EditTaxIdDialogState();
}

class _EditTaxIdDialogState extends State<_EditTaxIdDialog> {
  // India uses the gstin column, other countries use tax_number
  bool get _isIndia => widget.biz.countryCode == 'IN';
  late final _ctrl = TextEditingController(
      text: _isIndia ? widget.biz.gstin : widget.biz.taxNumber);
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final biz = widget.biz;
    final country = biz.countryCode;
    final error = checkTaxId(country, _ctrl.text) ??
        checkTaxIdMatchesState(country, _ctrl.text, biz.state);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final taxId = cleanTaxId(country, _ctrl.text);
    if (!_isIndia) {
      Navigator.pop(context, biz.copyWith(taxNumber: taxId));
      return;
    }
    // No state in the address yet: take it from the GSTIN
    final noState = (biz.state ?? '').trim().isEmpty;
    Navigator.pop(
        context,
        biz.copyWith(
          gstin: taxId,
          state: noState ? stateOfTaxId(country, taxId) : biz.state,
        ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        autocorrect: false,
        textCapitalization: _isIndia
            ? TextCapitalization.characters
            : TextCapitalization.none,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          hintText: _isIndia ? '29AAAAA0000A1Z5' : null,
          helperText: 'Leave empty if not registered',
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: _save,
            child: const Text('Save')),
      ],
    );
  }
}
