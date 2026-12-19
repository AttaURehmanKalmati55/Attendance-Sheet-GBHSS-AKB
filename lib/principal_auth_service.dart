import 'package:supabase_flutter/supabase_flutter.dart';

class PrincipalAuthService {
  final SupabaseClient _client = Supabase.instance.client;

  Future> signInPrincipal({
    required String email,
    required String password,
  }) async {
    final authRes = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    final user = authRes.user;
    if (user == null) {
      throw const AuthException('Authentication session missing.');
    }

    final row = await _client
        .from('principal_config')
        .select('id, full_name, username, user_id')
        .eq('user_id', user.id)
        .single();

    return Map<String, dynamic>.from(row);
  }

  Future<void> sendPasswordReset(String email) async {
    await _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: 'io.supabase.gbhss://reset-callback',
    );
  }

  Future<void> updatePasswordAfterRecovery(String newPassword) async {
    await _client.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
