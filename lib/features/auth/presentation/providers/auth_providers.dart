import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/supabase/supabase_provider.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../data/auth_repository.dart';
import '../../data/supabase_auth_repository.dart';
import '../../domain/app_user.dart';

/// Provides the active [AuthRepository]. Override in tests with a fake/mock.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseAuthRepository(client);
});

/// Emits authentication state changes starting from the current session user.
final authStateProvider = StreamProvider<AppUser?>((ref) async* {
  final isConfigured = ref.watch(supabaseInitializedProvider);
  if (!isConfigured) {
    yield null;
    return;
  }
  final repository = ref.watch(authRepositoryProvider);
  yield repository.currentUser;
  yield* repository.authStateChanges();
});

/// Synchronous view of the currently signed-in [AppUser], if any.
final currentUserProvider = Provider<AppUser?>((ref) {
  final isConfigured = ref.watch(supabaseInitializedProvider);
  if (!isConfigured) {
    return null;
  }
  final authAsync = ref.watch(authStateProvider);
  return authAsync.maybeWhen(
    data: (user) => user,
    orElse: () => ref.read(authRepositoryProvider).currentUser,
  );
});

/// Coordinates sign-in, sign-up, and sign-out actions for the auth UI.
class AuthController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).signInWithEmail(
            email: email,
            password: password,
          );
    });
  }

  Future<SignUpOutcome?> signUp({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    try {
      final outcome = await ref.read(authRepositoryProvider).signUpWithEmail(
            email: email,
            password: password,
          );
      state = const AsyncData(null);
      return outcome;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      try {
        await ref.read(pushNotificationServiceProvider).deactivateOnSignOut();
        await ref.read(notificationCoordinatorProvider).onSignedOut();
      } catch (_) {}
      await ref.read(authRepositoryProvider).signOut();
    });
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, void>(
  AuthController.new,
);
