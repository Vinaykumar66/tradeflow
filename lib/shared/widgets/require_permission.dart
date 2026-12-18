// Guards a whole screen (used in app_router.dart).
// If the logged-in member's role does not allow [action] on [screenKey]
// (Permission Settings), a "no access" page is shown instead of the screen.
// This catches every way into a screen: tabs, dashboard quick actions,
// "+ Add" buttons, barcode "add product", typed web URLs.
// Owner and admin always pass (D-28).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../core/constants/permission_keys.dart';
import '../../features/admin/application/permission_providers.dart';
import '../../features/auth/application/auth_providers.dart';

class RequirePermission extends ConsumerWidget {
  final String screenKey;
  final PermissionAction action;
  final Widget child;
  const RequirePermission({
    super.key,
    required this.screenKey,
    required this.action,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(currentMemberProvider);
    if (member.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final allowed = ref.watch(hasScreenPermissionProvider(screenKey, action));
    if (allowed) return child;
    return Scaffold(
      appBar: const CustomAppBar(title: 'No access'),
      // AppBar(title: const Text('No access')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_outline, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            const Text(
              'Your role does not allow this.\nAsk the owner or admin to change it in Permission Settings.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Back')),
          ]),
        ),
      ),
    );
  }
}
