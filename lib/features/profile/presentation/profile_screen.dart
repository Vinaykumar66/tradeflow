import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import '../../../core/preferences/shell_layout_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../features/auth/application/auth_providers.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/utils/session_actions.dart';
import '../../../shared/widgets/rearrange_tabs_dialog.dart';
import '../../../shared/widgets/responsive_fields.dart';
import '../application/profile_providers.dart';

String _initials(ProfileData p) {
  final src = (p.name?.trim().isNotEmpty ?? false) ? p.name!.trim() : p.email;
  final parts =
      src.split(RegExp(r'[\s@.]+')).where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return parts.take(2).map((s) => s[0].toUpperCase()).join();
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  void _snack(BuildContext context, String msg, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(msg), backgroundColor: error ? Colors.red : null));

  Widget _section(BuildContext context, String t) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(t,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(color: Colors.grey)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final biz = ref.watch(activeBusinessProvider).asData?.value;
    final menuStyle = ref.watch(shellLayoutProvider);
    final useNewNav = ref.watch(useNewNavProvider);

    return Scaffold(
      appBar: const CustomAppBar(title: 'Profile', showBackButton: true),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load profile: $e')),
        data: (p) {
          if (p == null) return const Center(child: Text('Not signed in'));
          return ListView(padding: const EdgeInsets.all(16), children: [
            Column(children: [
              CircleAvatar(
                  radius: 36,
                  backgroundColor: AppColors.primary,
                  child: Text(_initials(p),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold))),
              const SizedBox(height: 12),
              Text(p.name?.isNotEmpty == true ? p.name! : 'Add your name',
                  style: Theme.of(context).textTheme.titleLarge),
              Text(p.email, style: const TextStyle(color: Colors.grey)),
            ]),
            const SizedBox(height: 24),
            _section(context, 'Personal details'),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_outline),
                title: const Text('Name'),
                subtitle: Text(p.name ?? 'Not set'),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () => _editDetails(context, ref, p)),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.phone_outlined),
                title: const Text('Phone'),
                subtitle: Text(p.phone ?? 'Not set'),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () => _editDetails(context, ref, p)),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.email_outlined),
                title: const Text('Email'),
                subtitle: Text(p.email)),
            const Divider(height: 32),
            _section(context, 'Business'),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.storefront_outlined),
                title: Text(biz?.name ?? '-'),
                subtitle: Text(p.role == null
                    ? 'No role found'
                    : 'Role: ${_cap(p.role!)}')),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.group_add_outlined),
                title: const Text('Join another business'),
                subtitle: const Text('Enter an invite code'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.joinBusiness)),
            // ── Display (request 2026-12-28), saved on this device ──────────
            const Divider(height: 32),
            _section(context, 'Display'),
            const SizedBox(height: 8),
            ResponsiveFields(children: [
              // DropdownButtonFormField<bool>(
              //   key: ValueKey('design-$useNewNav'),
              //   initialValue: useNewNav,
              //   isExpanded: true,
              //   decoration: const InputDecoration(
              //       labelText: 'Design',
              //       helperText: 'New: page search and collapsible menu'),
              //   items: const [
              //     DropdownMenuItem(value: true, child: Text('New')),
              //     DropdownMenuItem(value: false, child: Text('Classic')),
              //   ],
              //   onChanged: (v) {
              //     if (v != null) ref.read(useNewNavProvider.notifier).set(v);
              //   },
              // ),

              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('New design'),
                subtitle: Text(useNewNav
                    ? 'On: page search and collapsible menu'
                    : 'Off: classic look'),
                value: useNewNav,
                onChanged: (v) => ref.read(useNewNavProvider.notifier).set(v),
              ),

              DropdownButtonFormField<ShellLayoutMode>(
                // new key when it changes elsewhere (app bar button)
                key: ValueKey(menuStyle),
                initialValue: menuStyle,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Menu style',
                    helperText: 'Automatic: side menu on web and wide '
                        'screens, bottom tabs on phones',
                    helperMaxLines: 2),
                items:
                    // const [
                    //   DropdownMenuItem(
                    //       value: ShellLayoutMode.auto, child: Text('Automatic')),
                    //   DropdownMenuItem(
                    //       value: ShellLayoutMode.sidebar, child: Text('Side menu')),
                    //   DropdownMenuItem(
                    //       value: ShellLayoutMode.bottomTabs,
                    //       child: Text('Bottom tabs')),
                    // ],
                    [
                  for (final m in ShellLayoutMode.values)
                    DropdownMenuItem(
                        value: m,
                        child: Text(switch (m) {
                          ShellLayoutMode.auto => 'Automatic',
                          ShellLayoutMode.sidebar => 'Side menu',
                          ShellLayoutMode.bottomTabs => 'Bottom tabs',
                        })),
                ],
                onChanged: (m) {
                  if (m != null) ref.read(shellLayoutProvider.notifier).set(m);
                },
              ),
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.swap_vert),
                  title: const Text('Rearrange tabs'),
                  subtitle: const Text('Drag the tabs into your own order'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showRearrangeTabsDialog(context)),
            ]),
            if (p.canChangePassword) ...[
              const Divider(height: 32),
              _section(context, 'Security'),
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Change password'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _changePassword(context)),
            ],
            const SizedBox(height: 32),
            OutlinedButton.icon(
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
                onPressed: () => signOutWithAudit(ref)),
            const SizedBox(height: 24),
          ]);
        },
      ),
    );
  }

  Future<void> _editDetails(
      BuildContext context, WidgetRef ref, ProfileData p) async {
    final nameCtrl = TextEditingController(text: p.name ?? '');
    final phoneCtrl = TextEditingController(text: p.phone ?? '');

    final result = await showDialog<(String, String)>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Edit details'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration:
                          const InputDecoration(labelText: 'Full name')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration:
                          const InputDecoration(labelText: 'Phone (optional)')),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(
                          ctx, (nameCtrl.text.trim(), phoneCtrl.text.trim())),
                      child: const Text('Save')),
                ]));
    if (result == null) return;

    final (name, phone) = result;
    if (name.isEmpty) {
      if (context.mounted) _snack(context, 'Name cannot be empty', error: true);
      return;
    }

    try {
      // .select() returns the updated rows. An empty list means the
      // policy blocked the write, which would otherwise fail silently.
      final saved = await supabase
          .from('users')
          .update({'full_name': name, 'phone': phone.isEmpty ? null : phone})
          .eq('id', p.id)
          .select();
      if (saved.isEmpty) {
        throw Exception('Not saved. Check the users table update policy.');
      }
      ref.invalidate(profileProvider);
      ref.invalidate(
          currentAppUserProvider); // keeps the audit-log name current
      if (context.mounted) _snack(context, 'Profile updated');
    } catch (e) {
      if (context.mounted) _snack(context, 'Could not save: $e', error: true);
    }
  }

  Future<void> _changePassword(BuildContext context) async {
    final pwCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;

    final newPw = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setState) => AlertDialog(
                    title: const Text('Change password'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          controller: pwCtrl,
                          obscureText: true,
                          decoration:
                              const InputDecoration(labelText: 'New password')),
                      const SizedBox(height: 12),
                      TextField(
                          controller: confirmCtrl,
                          obscureText: true,
                          decoration: InputDecoration(
                              labelText: 'Confirm password', errorText: error)),
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel')),
                      ElevatedButton(
                          onPressed: () {
                            if (pwCtrl.text.length < 8) {
                              setState(
                                  () => error = 'Use at least 8 characters');
                              return;
                            }
                            if (pwCtrl.text != confirmCtrl.text) {
                              setState(() => error = 'Passwords do not match');
                              return;
                            }
                            Navigator.pop(ctx, pwCtrl.text);
                          },
                          child: const Text('Update')),
                    ])));
    if (newPw == null) return;

    try {
      await supabase.auth.updateUser(UserAttributes(password: newPw));
      if (context.mounted) _snack(context, 'Password updated');
    } on AuthException catch (e) {
      // e.g. the project's password rules, or a "sign in again" requirement
      if (context.mounted) _snack(context, e.message, error: true);
    } catch (e) {
      if (context.mounted) _snack(context, 'Could not update: $e', error: true);
    }
  }
}
