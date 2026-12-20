// Who may open which report (Permission Settings).
//
// The REPORTS switch only opens the Reports tab. Each report group has its
// own switch, so a hotel steward can be given one report without the GST
// reports:
//   AppScreenKeys.reportsGst   → GST Compliance (GSTR-1, HSN, GSTR-3B, ITC)
//   AppScreenKeys.reportsStaff → Staff orders report (hotels)
// Owner and admin always see every report (D-28).
// A role whose saved settings have no entry for a group does NOT see it
// (old settings: GST and Staff reports stay off until switched on).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/models/permission.dart';
import '../../../core/constants/permission_keys.dart';
import '../../admin/application/permission_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../business/application/business_providers.dart';

/// true = the logged-in role may open this report group
final reportAccessProvider = Provider.family<bool, String>((ref, reportKey) {
  final role = ref.watch(currentMemberProvider).asData?.value?.roleValue;
  if (isFullAccessRole(role)) return true; // owner / admin

  final perms = effectivePermissions(
      ref.watch(currentRolePermissionsProvider).asData?.value,
      ref.watch(activeBusinessProvider).asData?.value?.id,
      role);
  if (perms == null) return false;

  // Needs the Reports tab AND its own group switch (missing entry = no)
  final tab = perms.screen(AppScreenKeys.reports);
  final group = perms.screen(reportKey);
  return (tab?.canView ?? false) && (group?.canView ?? false);
});

/// Wrap a report page: shows "No access" when the role may not open it
/// (also covers a typed link).
class RequireReportAccess extends ConsumerWidget {
  final String reportKey;
  final Widget child;
  const RequireReportAccess(
      {super.key, required this.reportKey, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Wait until the role is known, so owners don't see a flash of "No access"
    final member = ref.watch(currentMemberProvider);
    if (member.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (ref.watch(reportAccessProvider(reportKey))) return child;
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No access to this report.\n'
            'Ask the owner or admin to allow it in Permission Settings.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
