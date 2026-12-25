import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/app_user.dart';
import 'auth_repository.dart';

/// Supabase-backed implementation of [AuthRepository].
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  AppUser? _mapUser(User? user) {
    if (user == null) return null;
    return AppUser(id: user.id, email: user.email);
  }

  @override
  AppUser? get currentUser => _mapUser(_client.auth.currentUser);

  @override
  Stream<AppUser?> authStateChanges() {
    return _client.auth.onAuthStateChange.map(
      (event) => _mapUser(event.session?.user ?? _client.auth.currentUser),
    );
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final mapped = _mapUser(response.user);
      if (mapped == null) {
        throw const AppException('Sign in did not return a valid user.');
      }
      return mapped;
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<SignUpOutcome> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signUp(
  email: email.trim(),
  password: password,
  emailRedirectTo: 'com.example.expiryx://login-callback/',
);
      final mapped = _mapUser(response.user);
      return SignUpOutcome(
        user: mapped,
        requiresEmailConfirmation: response.session == null,
      );
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }
}
