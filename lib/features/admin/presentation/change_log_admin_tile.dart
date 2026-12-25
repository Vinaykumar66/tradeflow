import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tradeflow/core/router/app_router.dart';
import 'package:tradeflow/features/admin/application/change_log_providers.dart';
import 'package:tradeflow/features/business/application/business_providers.dart';
import 'package:tradeflow/shared/utils/helper.dart';

/// Admin screen tile: tap it to open the change log, use the switch to turn
/// logging on or off. Shows nothing for anyone but the owner and admins.
class ChangeLogAdminTile extends ConsumerStatefulWidget {
  const ChangeLogAdminTile({super.key});

  @override
  ConsumerState<ChangeLogAdminTile> createState() => _ChangeLogAdminTileState();
}

class _ChangeLogAdminTileState extends ConsumerState<ChangeLogAdminTile> {
  bool _saving = false;

  Future<void> _change(String businessId, bool turnOn) async {
    if (!turnOn && !await _confirmTurnOff()) return;
    if (!mounted) return;

    setState(() => _saving = true);
    String message;
    try {
      await ref.read(changeLogRepositoryProvider).setOn(businessId, turnOn);
      message = turnOn ? 'Change log is on.' : 'Change log is off.';
    } catch (error) {
      message = 'Could not change the switch: $error';
    }
    if (!mounted) return;
    ref.invalidate(changeLogSetupProvider(businessId)); // read the switch again
    setState(() => _saving = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirmTurnOff() async {
    final answer = await onWillPop(
      context,
      'Turn off the change log?',
      'Changes made while it is off are not recorded and cannot be '
          'recovered later. Entries already saved stay for one year.',
    );
    // showDialog<bool>(
    //   context: context,
    //   builder: (dialogContext) => AlertDialog(
    //     title: const Text('Turn off the change log?'),
    //     content: const Text(
    //         'Changes made while it is off are not recorded and cannot be '
    //         'recovered later. Entries already saved stay for one year.'),
    //     actions: [
    //       TextButton(
    //         onPressed: () => Navigator.of(dialogContext).pop(false),
    //         child: const Text('Keep on'),
    //       ),
    //       TextButton(
    //         onPressed: () => Navigator.of(dialogContext).pop(true),
    //         child: const Text('Turn off'),
    //       ),
    //     ],
    //   ),
    // );
    return answer == true;
  }

  @override
  Widget build(BuildContext context) {
    final businessId = ref.watch(activeBusinessProvider).asData?.value?.id;
    if (businessId == null) return const SizedBox.shrink();

    final setupState = ref.watch(changeLogSetupProvider(businessId));
    if (setupState.hasError) {
      return ListTile(
        leading: const Icon(Icons.history),
        title: const Text('Change log'),
        subtitle: const Text('Could not load. Tap to try again.'),
        onTap: () => ref.invalidate(changeLogSetupProvider(businessId)),
      );
    }

    final setup = setupState.asData?.value;
    if (setup == null || !setup.canRead) return const SizedBox.shrink();

    return ListTile(
      leading: const Icon(Icons.history),
      title: const Text('Change log'),
      subtitle: Text(setup.isOn
          ? 'On. Tap to see who changed what. Kept for one year.'
          : 'Off. New changes are not recorded.'),
      trailing: Switch(
        value: setup.isOn,
        onChanged: _saving ? null : (value) => _change(businessId, value),
      ),
      onTap: () => context.push(AppRoutes.changeLog),
    );
  }
}
