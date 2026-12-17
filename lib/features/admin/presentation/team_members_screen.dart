// Team members: role, staff/waiter code (e.g. W01) and active switch.
// Owner and admin can change other members (database rule
// business_members_admin_update). The owner row cannot be changed here.
// Members are never deleted, only deactivated (R-13, D-15).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/shared/utils/appbar_helper.dart';
import 'package:tradeflow/shared/widgets/draggable_fab.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/theme/app_colors.dart';
import '../application/team_setup_providers.dart';
import '../data/business_role_repository.dart';
import 'invite_member_screen.dart';

class TeamMembersScreen extends ConsumerWidget {
  const TeamMembersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membersAsync = ref.watch(teamMembersProvider);
    final roles = ref.watch(businessRolesProvider).asData?.value ?? const [];

    return Scaffold(
      appBar: const CustomAppBar(title: 'Team Members'),
      body: DraggableFabArea(
        fab: FloatingActionButton.extended(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const InviteMemberScreen())),
            icon: const Icon(Icons.person_add_outlined),
            label: const Text('Invite')),
        child: membersAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (members) => members.isEmpty
              ? const Center(child: Text('No team members yet'))
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: members.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) =>
                      _MemberTile(member: members[i], roles: roles),
                ),
        ),
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  final Map<String, dynamic> member;
  final List<BusinessRole> roles;
  const _MemberTile({required this.member, required this.roles});

  String get _uid => member['uid'] as String;
  String get _bizId => member['business_id'] as String;
  String get _role => member['role_value'] as String? ?? '';
  bool get _isOwner => _role == 'owner';
  bool get _active => member['is_active'] as bool? ?? true;
  String? get _staffCode => member['staff_code'] as String?;

  String _roleLabel(String value) =>
      roles.where((r) => r.roleValue == value).firstOrNull?.label ?? value;

  // Update one member row; shows the real error if the database refuses
  Future<void> _update(BuildContext context, Map<String, dynamic> values,
      {String? duplicateMessage}) async {
    try {
      await supabase
          .from('business_members')
          .update(values)
          .eq('uid', _uid)
          .eq('business_id', _bizId);
    } catch (e) {
      if (!context.mounted) return;
      final dup = e.toString().contains('business_members_staff_code_uidx');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(dup && duplicateMessage != null
              ? duplicateMessage
              : 'Could not save: $e'),
          backgroundColor: AppColors.error));
    }
  }

  Future<void> _pickRole(BuildContext context) async {
    // Owner role is never handed out here
    final choices = roles.where((r) => r.roleValue != 'owner').toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const ListTile(
              title: Text('Change role',
                  style: TextStyle(fontWeight: FontWeight.bold))),
          for (final r in choices)
            RadioListTile<String>(
              value: r.roleValue,
              groupValue: _role,
              title: Text(r.label),
              subtitle: r.isSystem ? const Text('Full access') : null,
              onChanged: (v) => Navigator.pop(ctx, v),
            ),
        ]),
      ),
    );
    if (picked != null && picked != _role && context.mounted) {
      await _update(context, {'role_value': picked});
    }
  }

  Future<void> _editStaffCode(BuildContext context) async {
    final ctrl = TextEditingController(text: _staffCode ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Staff / waiter code'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(10),
          ],
          decoration: const InputDecoration(
              hintText: 'e.g. W01 (leave empty to remove)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('Save')),
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    final code = result.trim().toUpperCase();
    await _update(context, {'staff_code': code.isEmpty ? null : code},
        duplicateMessage: 'Code "$code" is already used by another member.');
  }

  @override
  Widget build(BuildContext context) {
    final name = (member['name'] as String?)?.trim();
    final email = member['email'] as String? ?? '';

    return ListTile(
      leading: CircleAvatar(
        // Shows the staff code (W01) or the first letter of the name
        child: Text(_staffCode ??
            ((name?.isNotEmpty ?? false) ? name![0].toUpperCase() : '?')),
      ),
      title: Text(name?.isNotEmpty == true ? name! : email,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Role chip (tap to change)
          ActionChip(
            avatar: const Icon(Icons.badge_outlined, size: 16),
            label: Text(_roleLabel(_role)),
            onPressed: _isOwner ? null : () => _pickRole(context),
          ),
          // Staff code chip (tap to set)
          ActionChip(
            avatar: const Icon(Icons.pin_outlined, size: 16),
            label: Text(_staffCode == null ? 'Set code' : 'Code $_staffCode'),
            onPressed: () => _editStaffCode(context),
          ),
          if (!_active)
            const Text('Inactive', style: TextStyle(color: Colors.grey)),
        ],
      ),
      isThreeLine: true,
      trailing: _isOwner
          ? const Tooltip(message: 'Owner', child: Icon(Icons.star_outline))
          : Switch(
              value: _active,
              onChanged: (v) => _update(context, {'is_active': v}),
            ),
    );
  }
}
