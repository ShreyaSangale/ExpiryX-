import '../domain/app_user.dart';

/// Result of registering a new user account.
class SignUpOutcome {
  const SignUpOutcome({
    this.user,
    required this.requiresEmailConfirmation,
  });

  final AppUser? user;
  final bool requiresEmailConfirmation;
}

/// Contract for authentication operations in ExpiryX.
abstract class AuthRepository {
  AppUser? get currentUser;

  Stream<AppUser?> authStateChanges();

  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  });

  Future<SignUpOutcome> signUpWithEmail({
    required String email,
    required String password,
  });

  Future<void> signOut();
}
