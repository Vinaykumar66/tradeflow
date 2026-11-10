import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tradeflow/core/supabase/supabase_client.dart';
import 'auth_providers.dart';

final termsAcceptedProvider = FutureProvider.autoDispose<bool>((ref) async {
  final uid = ref.watch(currentSupabaseUserProvider)?.id;
  if (uid == null) return true; // signed out: nothing to ask
  final row = await supabase
      .from('users')
      .select('terms_accepted_at')
      .eq('id', uid)
      .maybeSingle();
  return row?['terms_accepted_at'] != null;
});
