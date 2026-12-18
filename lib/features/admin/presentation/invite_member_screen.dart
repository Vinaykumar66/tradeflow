import 'package:flutter/material.dart';
import 'package:tradeflow/shared/widgets/responsive_body.dart';
import 'package:flutter/services.dart'; // Clipboard
import 'package:share_plus/share_plus.dart';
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
  // Shows the invite code with Copy and Share (WhatsApp, SMS, …)
  Future<void> _showCode(
      String email, String code, String bizName, bool emailed) {
    final text = 'You are invited to join $bizName on TradeFlow.\n'
        'Create an account with $email, then enter this invite code: $code\n'
        'The code expires in 7 days.';
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Invite created'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(emailed
              ? 'Email sent to $email. You can also share the code:'
              : 'Email could not be sent. Share this code with $email:'),
          const SizedBox(height: 16),
          SelectableText(code,
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 4)),
        ]),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Invite message copied')));
              }
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.share),
            label: const Text('Share'),
            onPressed: () => Share.share(text, subject: 'TradeFlow invite'),
          ),
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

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
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] await supabase.functions.invoke('send-reminder-email', body: {
      // [kept from before] 'to': email,
      // [kept from before] 'subject': 'You have been invited to join ${biz.name} on TradeFlow',
      // [kept from before] 'body': 'You have been invited to join ${biz.name}.<br><br>'
      // [kept from before] 'Download TradeFlow, create and account then enter this invite code: <br><br>'
      // [kept from before] '<b>${invite.inviteCode}</b><br><br>'
      // [kept from before] 'This code expires in 7 days.',
      // [kept from before] });
      // ↑↑ [kept from before] end
      // The invite (and its code) is saved now. Email is optional: email
      // sending is parked (D-12) and the call fails on web, so a failed
      // email must NOT look like a failed invite. Always show the code.
      bool emailed = false;
      try {
        await supabase.functions.invoke('send-reminder-email', body: {
          'to': email,
          'subject': 'You have been invited to join ${biz.name} on TradeFlow',
          'body': 'You have been invited to join ${biz.name}.<br><br>'
              'Download TradeFlow, create an account, then enter this invite code: <br><br>'
              '<b>${invite.inviteCode}</b><br><br>'
              'This code expires in 7 days.',
        }).timeout(const Duration(seconds: 8));
        emailed = true;
      } catch (e) {
        debugPrint('Invite email not sent (invite is still valid): $e');
      }

      if (mounted) {
        // ↓↓ [kept from before] old code, replaced below – safe to delete later
        // [kept from before] ScaffoldMessenger.of(context)
        // [kept from before] .showSnackBar(SnackBar(content: Text('Invite sent to $email')));
        // ↑↑ [kept from before] end
        _emailCtrl.clear();
        await _showCode(email, invite.inviteCode, biz.name, emailed);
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
        // ↓↓ [kept from before] old code, replaced below – safe to delete later
        // [kept from before] body: Padding(
        // ↑↑ [kept from before] end
        // body: Padding(
        // Wide screens: centred, compact, Email and Role side by side
        body: ResponsiveBody(
            maxWidth: 720,
            child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              ResponsiveRow(children: [
              TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email')),
              // ↓↓ [kept from before] old code, replaced below – safe to delete later
              // [kept from before] const SizedBox(height: 16),
              // ↑↑ [kept from before] end
              // const SizedBox(height: 16),
              ButtonTheme(
                alignedDropdown: true,
                child: DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(12.0),
                  isExpanded: true,
                  // ↓↓ [kept from before] old code, replaced below – safe to delete later
                  // [kept from before] initialValue: _role,
                  // ↑↑ [kept from before] end
                  // key: rebuild the field when the roles list changes
                  key: ValueKey('${roles.length}-$selected'),
                  initialValue: selected,
                  decoration: const InputDecoration(labelText: 'Role'),
                  // ↓↓ [kept from before] old code, replaced below – safe to delete later
                  // [kept from before] items: const [
                  // [kept from before] DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  // [kept from before] DropdownMenuItem(
                  // [kept from before] value: 'salesperson', child: Text('Salesperson')),
                  // [kept from before] DropdownMenuItem(
                  // [kept from before] value: 'accountant', child: Text('Accountant')),
                  // ↑↑ [kept from before] end
                  items: [
                    for (final r in roles)
                      DropdownMenuItem(value: r.roleValue, child: Text(r.label)),
                  ],
                  onChanged: (v) => setState(() {
                    _role = v ?? _role;
                  }),
                ),
              ),
              ]), // end ResponsiveRow
              const SizedBox(height: 24),
              SizedBox(
                  // width: double.infinity,
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                      // ↓↓ [kept from before] old code, replaced below – safe to delete later
                      // [kept from before] onPressed: _sending ? null : _sendInvite,
                      // ↑↑ [kept from before] end
                      onPressed: (_sending || selected == null) ? null : () {
                        _role = selected;
                        _sendInvite();
                      },
                      child: _sending
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('Send Invite'))),
            // ↓↓ [kept from before] old code, replaced below – safe to delete later
            // [kept from before] ])));
            // ↑↑ [kept from before] end
            ]))));
  }
}
