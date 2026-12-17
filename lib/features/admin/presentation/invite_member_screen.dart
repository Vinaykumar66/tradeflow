import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../features/auth/application/auth_providers.dart';
import '../../../features/business/application/business_providers.dart';
import '../../../shared/utils/appbar_helper.dart';
import '../data/invite_repository.dart';
import '../application/team_setup_providers.dart';

class InviteMemberScreen extends ConsumerStatefulWidget {
  const InviteMemberScreen({super.key});

  @override
  ConsumerState<InviteMemberScreen> createState() => _InviteMemberScreenState();
}

class _InviteMemberScreenState extends ConsumerState<InviteMemberScreen> {
  final _emailCtrl = TextEditingController();
  String _role = 'salesperson';
  bool _sending = false;
  Future<void> _sendInvite() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) return;

    final biz = ref.read(activeBusinessProvider).asData?.value;
    final uid = ref.read(currentSupabaseUserProvider)?.id;
    if (biz == null || uid == null) return;

    setState(() {
      _sending = true;
    });
    try {
      final invite = await InviteRepository().createInvite(
          businessId: biz.id,
          email: email,
          roleValue: _role,
          invitedByUid: uid);
      await supabase.functions.invoke('send-reminder-email', body: {
        'to': email,
        'subject': 'You have been invited to join ${biz.name} on TradeFlow',
        'body': 'You have been invited to join ${biz.name}.<br><br>'
            'Download TradeFlow, create and account then enter this invite code: <br><br>'
            '<b>${invite.inviteCode}</b><br><br>'
            'This code expires in 7 days.',
      });

      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Invite sent to $email')));
        _emailCtrl.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Failed to send invite: $e'),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted)
        setState(() {
          _sending = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Roles come from Admin → Roles (owner is never offered)
    final roles = (ref.watch(businessRolesProvider).asData?.value ?? const [])
        .where((r) => r.roleValue != 'owner')
        .toList();
    // Keep the selection valid if roles load later or a role was removed
    final selected = roles.any((r) => r.roleValue == _role)
        ? _role
        : (roles.isNotEmpty ? roles.first.roleValue : null);
    return Scaffold(
        appBar:
            // AppBar(title: const Text('Invite Team Member')),
            const CustomAppBar(title: 'Invite Team Member'),
        body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: 16),
              ButtonTheme(
                alignedDropdown: true,
                child: DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(12.0),
                  isExpanded: true,
                  // key: rebuild the field when the roles list changes
                  key: ValueKey('${roles.length}-$selected'),
                  initialValue: selected,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: [
                    for (final r in roles)
                      DropdownMenuItem(value: r.roleValue, child: Text(r.label)),
                  ],
                  onChanged: (v) => setState(() {
                    _role = v ?? _role;
                  }),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                      onPressed: (_sending || selected == null) ? null : () {
                        _role = selected;
                        _sendInvite();
                      },
                      child: _sending
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('Send Invite'))),
            ])));
  }
}
