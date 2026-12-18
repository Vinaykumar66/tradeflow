import 'package:tradeflow/shared/widgets/responsive_body.dart';
// Admin → Roles: owner/admin create roles for ANY business type
// (waiter, cashier, store keeper, technician, …), rename or delete them.
// What each role may do is set in Permission Settings.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../business/application/business_providers.dart';
import '../application/team_setup_providers.dart';
import '../data/business_role_repository.dart';

class RolesScreen extends ConsumerWidget {
  const RolesScreen({super.key});

  void _snack(BuildContext context, String msg, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(msg),
          backgroundColor: error ? AppColors.error : AppColors.success));

  // Dialog with one text field; returns the text or null
  Future<String?> _askName(BuildContext context,
      {required String title, String initial = ''}) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
              hintText: 'e.g. Waiter, Cashier, Store keeper'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
  }

  Future<void> _add(
      BuildContext context, WidgetRef ref, List<BusinessRole> roles) async {
    final bizId = ref.read(activeBusinessProvider).asData?.value?.id;
    if (bizId == null) return;
    final name = await _askName(context, title: 'New role');
    if (name == null || name.isEmpty || !context.mounted) return;
    try {
      await ref.read(businessRoleRepositoryProvider).addRole(
          businessId: bizId,
          label: name,
          // new roles go to the end of the list
          sortOrder: roles.isEmpty ? 10 : roles.last.sortOrder + 1);
      if (context.mounted) {
        _snack(context,
            'Role "$name" added. Set what it can do in Permission Settings.');
      }
    } catch (e) {
      if (context.mounted) _snack(context, '$e', error: true);
    }
  }

  Future<void> _rename(
      BuildContext context, WidgetRef ref, BusinessRole role) async {
    final name =
        await _askName(context, title: 'Rename role', initial: role.label);
    if (name == null || name.isEmpty || !context.mounted) return;
    try {
      await ref.read(businessRoleRepositoryProvider).renameRole(role, name);
    } catch (e) {
      if (context.mounted) _snack(context, 'Could not rename: $e', error: true);
    }
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, BusinessRole role) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${role.label}"?'),
        content: const Text(
            'Its permission settings are removed too. A role still given to a member cannot be deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(businessRoleRepositoryProvider).deleteRole(role);
      if (context.mounted) _snack(context, 'Role deleted');
    } catch (e) {
      if (context.mounted) _snack(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rolesAsync = ref.watch(businessRolesProvider);
    final roles = rolesAsync.asData?.value ?? const <BusinessRole>[];

    return Scaffold(
      appBar: const CustomAppBar(title: 'Roles'),
      body: ResponsiveBody(
          maxWidth: 760,
          child: DraggableFabArea(
        fab: FloatingActionButton.extended(
            onPressed: () => _add(context, ref, roles),
            icon: const Icon(Icons.add),
            label: const Text('Add role')),
        child: rolesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (_) => ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                    'Owner and Admin always have full access. Other roles see only what you allow in Permission Settings.',
                    style: TextStyle(color: Colors.grey)),
              ),
              for (final r in roles)
                ListTile(
                  leading: Icon(r.isSystem
                      ? Icons.verified_user_outlined
                      : Icons.badge_outlined),
                  title: Text(r.label),
                  subtitle: Text(r.isSystem ? 'Full access' : r.roleValue),
                  trailing: r.isSystem
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (v) => switch (v) {
                            'rename' => _rename(context, ref, r),
                            'perms' =>
                              context.push(AppRoutes.permissionSettings),
                            _ => _delete(context, ref, r),
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'perms',
                                child: Text('Permission settings')),
                            PopupMenuItem(
                                value: 'rename', child: Text('Rename')),
                            PopupMenuItem(
                                value: 'delete', child: Text('Delete')),
                          ],
                        ),
                ),
            ],
          ),
        ),
      )),
    );
  }
}
