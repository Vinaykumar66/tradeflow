import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../business/application/business_providers.dart';

class ProfileData {
  final String id, email;
  final String? name, phone, role;
  final bool canChangePassword;
  const ProfileData(
      {required this.id,
      required this.email,
      this.name,
      this.phone,
      this.role,
      required this.canChangePassword});
}

final profileProvider = FutureProvider.autoDispose<ProfileData?>((ref) async {
  final user = supabase.auth.currentUser;
  if (user == null) return null;
  // Watching this re-runs the lookup when the active business changes
  final bizId = ref.watch(activeBusinessProvider).asData?.value?.id;

  final row = await supabase
      .from('users')
      .select('full_name, phone')
      .eq('id', user.id)
      .maybeSingle();

  String? role;
  if (bizId != null) {
    final m = await supabase
        .from('business_members')
        .select('role_value')
        .eq('uid', user.id)
        .eq('business_id', bizId)
        .eq('is_active', true)
        .maybeSingle();
    role = m?['role_value'] as String?;
  }

  return ProfileData(
    id: user.id,
    email: user.email ?? '',
    name: row?['full_name'] as String?,
    phone: row?['phone'] as String?,
    role: role,
    canChangePassword: user.appMetadata['provider'] == 'email',
  );
});
