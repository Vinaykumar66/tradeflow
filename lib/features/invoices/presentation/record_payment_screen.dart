import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../shared/models/invoice.dart';
import '../../../features/auth/application/auth_providers.dart';
import '../../../shared/utils/appbar_helper.dart';
// 2026-12-21: UPI QR on this screen (partial amounts too) + responsive fields
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/utils/upi_qr_builder.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/widgets/responsive_fields.dart';

class RecordPaymentScreen extends ConsumerStatefulWidget {
  final Invoice invoice;
  const RecordPaymentScreen({super.key, required this.invoice});
  @override
  ConsumerState<RecordPaymentScreen> createState() =>
      _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends ConsumerState<RecordPaymentScreen> {
  final _amtCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _method = 'cash';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Default to full balance due
    final balance = widget.invoice.balanceDue;
    _amtCtrl.text = (balance / 100).toStringAsFixed(2);
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  /// Amount typed in the box, in paise (0 when empty or wrong)
  int get _amountPaise =>
      ((double.tryParse(_amtCtrl.text.trim()) ?? 0) * 100).round();

  /// Problem with the amount, or null when it can be saved
  String? get _amountProblem {
    final a = _amountPaise;
    if (a <= 0) return 'Enter the amount received.';
    if (a > widget.invoice.balanceDue) {
      return 'More than the balance due.';
    }
    return null;
  }

  Future<void> _save() async {
    final amount = ((double.tryParse(_amtCtrl.text) ?? 0) * 100).round();
    // [kept from before] if (amount <= 0) return;
    final problem = _amountProblem;
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(showCloseIcon: true, content: Text(problem)));
      return;
    }
    setState(() => _saving = true);
    try {
      final inv = widget.invoice;
      final uid = ref.read(currentSupabaseUserProvider)?.id;
      // Insert into payments table
      await supabase.from('payments').insert({
        'business_id': inv.businessId,
        'invoice_id': inv.id,
        'customer_id': inv.customerId,
        'amount': amount,
        'method': _method,
        'reference': _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text,
        'paid_at': DateTime.now().toIso8601String(),
        'created_by': uid,
      });
      // Update invoice amount_paid and status
      final newPaid = inv.amountPaid + amount;
      final newStatus = newPaid >= inv.total ? kStatusPaid : kStatusPartial;
      await supabase.from('invoices').update({
        'amount_paid': newPaid,
        'status': newStatus,
      }).eq('id', inv.id);
      if (mounted) {
        // ↓↓ [kept from before] message + page change in the same moment
        // ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        //     content: Text(newStatus == kStatusPaid
        //         ? '${inv.invoiceNumber} fully paid.'
        //         : 'Part payment recorded on ${inv.invoiceNumber}.')));
        // context.pop();
        // ↑↑ [kept from before] end
        // FIX (R-33): go back first, show the message one frame later
        final messenger = ScaffoldMessenger.of(context);
        final message = newStatus == kStatusPaid
            ? '${inv.invoiceNumber} fully paid.'
            : 'Part payment recorded on ${inv.invoiceNumber}.';
        context.pop();
        WidgetsBinding.instance.addPostFrameCallback(
            (_) => messenger.showSnackBar(SnackBar(content: Text(message))));
      }
    } catch (e) {
      // before: an error was swallowed and nothing told the user
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            showCloseIcon: true,
            backgroundColor: Colors.red,
            content: Text('Could not record the payment: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// UPI QR for the typed amount, using the same builder as Invoice detail.
  /// The builder takes the balance due as the amount, so we pass a copy of
  /// the invoice whose balance due = the amount typed.
  Widget _upiQrCard(Invoice inv) {
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final amount = _amountPaise;
    if (biz == null || !UpiQrBuilder.shouldShow(biz, inv)) {
      return const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(
              'No UPI QR: add the business UPI ID in Business settings '
              '(UPI QR is for INR invoices).',
              style: TextStyle(color: Colors.grey, fontSize: 12)));
    }
    if (_amountProblem != null) return const SizedBox.shrink();
    final data = UpiQrBuilder.forInvoice(
        biz, inv.copyWith(amountPaid: inv.total - amount));
    if (data == null) return const SizedBox.shrink();
    final fmt = CurrencyFormatter.format(amount,
        sym: inv.currencySymbol, lakh: inv.useLakhFormat);
    return Card(
        margin: const EdgeInsets.only(top: 16),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              const Text('Scan to pay',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              SizedBox(
                  width: 220,
                  height: 220,
                  child: QrImageView(data: data, backgroundColor: Colors.white)),
              const SizedBox(height: 8),
              Text(fmt,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 18)),
              Text(biz.upiId ?? '',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 4),
              const Text(
                  'After the customer pays, tap Record Payment below.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Colors.grey)),
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoice;
    final fmt = (int v) => CurrencyFormatter.format(v,
        sym: inv.currencySymbol, lakh: inv.useLakhFormat);
    return Scaffold(
      appBar: const CustomAppBar(title: 'Record Payment'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        // Balance info
        Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Invoice Total'),
                        Text(fmt(inv.total),
                            style: const TextStyle(fontWeight: FontWeight.bold))
                      ]),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Amount Paid'),
                        Text(fmt(inv.amountPaid))
                      ]),
                  const Divider(),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Balance Due',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                        Text(fmt(inv.balanceDue),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.orange))
                      ]),
                ]))),
        const SizedBox(height: 20),
        // [kept from before] // Payment amount
        // [kept from before] TextFormField(
        // [kept from before] controller: _amtCtrl,
        // [kept from before] keyboardType: TextInputType.number,
        // [kept from before] decoration: InputDecoration(
        // [kept from before] labelText: 'Payment Amount (${inv.currencyCode})',
        // [kept from before] prefixText: '${inv.currencySymbol} ')),
        // [kept from before] const SizedBox(height: 16),
        // [kept from before] // Payment method
        // [kept from before] ButtonTheme(
        // [kept from before] alignedDropdown: true,
        // [kept from before] child: DropdownButtonFormField<String>(
        // [kept from before] initialValue: _method,
        // [kept from before] decoration: const InputDecoration(labelText: 'Payment Method'),
        // [kept from before] borderRadius: BorderRadius.circular(12.0),
        // [kept from before] items: const [
        // [kept from before] DropdownMenuItem(value: 'cash', child: Text('Cash')),
        // [kept from before] DropdownMenuItem(value: 'upi', child: Text('UPI')),
        // [kept from before] DropdownMenuItem(value: 'bank', child: Text('Bank Transfer')),
        // [kept from before] DropdownMenuItem(value: 'card', child: Text('Card')),
        // [kept from before] DropdownMenuItem(value: 'cheque', child: Text('Cheque')),
        // [kept from before] ],
        // [kept from before] onChanged: (v) => setState(() => _method = v ?? _method)),
        // [kept from before] ),
        // Amount + method: two per row on wide screens, one on phones (R-41)
        ResponsiveFields(children: [
          TextFormField(
              controller: _amtCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))
              ],
              onChanged: (_) => setState(() {}), // refresh QR + checks
              decoration: InputDecoration(
                  labelText: 'Payment Amount (${inv.currencyCode})',
                  prefixText: '${inv.currencySymbol} ',
                  helperText: 'Change it for a part payment',
                  errorText: _amtCtrl.text.isEmpty ? null : _amountProblem)),
          ButtonTheme(
            alignedDropdown: true,
            child: DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: const InputDecoration(labelText: 'Payment Method'),
                borderRadius: BorderRadius.circular(12.0),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Cash')),
                  DropdownMenuItem(value: 'upi', child: Text('UPI')),
                  DropdownMenuItem(value: 'bank', child: Text('Bank Transfer')),
                  DropdownMenuItem(value: 'card', child: Text('Card')),
                  DropdownMenuItem(value: 'cheque', child: Text('Cheque')),
                ],
                onChanged: (v) => setState(() => _method = v ?? _method)),
          ),
        ]),
        // Quick amounts
        Wrap(spacing: 8, children: [
          ActionChip(
              label: const Text('Full balance'),
              onPressed: () => setState(() => _amtCtrl.text =
                  (inv.balanceDue / 100).toStringAsFixed(2))),
          ActionChip(
              label: const Text('Half'),
              onPressed: () => setState(() => _amtCtrl.text =
                  (inv.balanceDue / 200).toStringAsFixed(2))),
        ]),
        // UPI: QR for exactly the amount typed (scan, then Record Payment)
        if (_method == 'upi') _upiQrCard(inv),
        const SizedBox(height: 16),
        TextFormField(
            controller: _noteCtrl,
            decoration:
                // [kept from before] const InputDecoration(labelText: 'Reference (optional)')),
                InputDecoration(
                    labelText: switch (_method) {
                  'cheque' => 'Cheque no. / bank (optional)',
                  'upi' => 'UPI transaction ID (optional)',
                  'bank' => 'UTR / reference (optional)',
                  _ => 'Reference (optional)',
                })),
        const SizedBox(height: 24),
        SizedBox(
            width: double.infinity,
            child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Record Payment'))),
      ]),
    );
  }
}
