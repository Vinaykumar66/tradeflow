import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:tradeflow/core/supabase/supabase_client.dart';
import 'package:tradeflow/features/auth/application/terms_providers.dart';
import 'package:tradeflow/shared/utils/session_actions.dart';

class TermsAcceptanceScreen extends ConsumerStatefulWidget {
  const TermsAcceptanceScreen({super.key});
  @override
  ConsumerState<TermsAcceptanceScreen> createState() =>
      _TermsAcceptanceScreenState();
}

class _TermsAcceptanceScreenState extends ConsumerState<TermsAcceptanceScreen> {
  bool _agreed = false, _saving = false;
  // Replace with your real hosted pages
  static const _termsUrl = 'https://yourbusinessdomain.com/terms';
  static const _privacyUrl = 'https://yourbusinessdomain.com/privacy';

  void _snack(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m), backgroundColor: Colors.red));

  Future<void> _open(String url) async {
    if (!await launchUrl(Uri.parse(url),
            mode: LaunchMode.externalApplication) &&
        mounted) {
      _snack('Could not open the page.');
    }
  }

  Future<void> _accept() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    setState(() => _saving = true);
    try {
      final saved = await supabase
          .from('users')
          .update(
              {'terms_accepted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', uid)
          .select(); // .select() shows a silently blocked update
      if (saved.isEmpty)
        throw Exception(
            'Not saved. Check the update policy on the users table.');
      ref.invalidate(termsAcceptedProvider); // the gate re-checks and moves on
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack('Could not save: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.description_outlined,
                            size: 56, color: Colors.grey),
                        const SizedBox(height: 16),
                        const Text('Before you continue',
                            style: TextStyle(
                                fontSize: 20, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        TextButton(
                            onPressed: () => _open(_termsUrl),
                            child: const Text('Read the Terms of Service')),
                        TextButton(
                            onPressed: () => _open(_privacyUrl),
                            child: const Text('Read the Privacy Policy')),
                        CheckboxListTile(
                            value: _agreed,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: _saving
                                ? null
                                : (v) => setState(() => _agreed = v ?? false),
                            title: const Text(
                                'I have read and agree to the Terms of Service and Privacy Policy')),
                        const SizedBox(height: 12),
                        SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                                onPressed:
                                    (_agreed && !_saving) ? _accept : null,
                                child: _saving
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white))
                                    : const Text('Continue'))),
                        TextButton(
                            onPressed:
                                _saving ? null : () => signOutWithAudit(ref),
                            child: const Text('I do not agree, sign out')),
                      ]))))));
}
