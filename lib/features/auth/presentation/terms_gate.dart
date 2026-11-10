import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/features/auth/application/terms_providers.dart';
import 'package:tradeflow/shared/utils/session_actions.dart';
import 'terms_acceptance_screen.dart';

class TermsGate extends ConsumerWidget {
  final Widget child;
  const TermsGate({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(termsAcceptedProvider);
    if (!t.hasValue && t.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!t.hasValue && t.hasError) {
      // on a load error, never skip the terms
      return Scaffold(
          body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Could not check your account.\n${t.error}',
            textAlign: TextAlign.center),
        const SizedBox(height: 12),
        ElevatedButton(
            onPressed: () => ref.invalidate(termsAcceptedProvider),
            child: const Text('Retry')),
        TextButton(
            onPressed: () => signOutWithAudit(ref),
            child: const Text('Sign out')),
      ])));
    }
    return t.value == true ? child : const TermsAcceptanceScreen();
  }
}
