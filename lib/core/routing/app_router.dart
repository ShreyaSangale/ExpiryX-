import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/auth/presentation/screens/auth_screen.dart';
import '../../features/items/presentation/screens/add_item_screen.dart';
import '../../features/items/presentation/screens/dashboard_screen.dart';
import '../../features/items/presentation/screens/edit_item_screen.dart';
import '../../features/items/presentation/screens/item_details_screen.dart';
import '../../features/notifications/presentation/screens/notification_settings_screen.dart';
import '../supabase/supabase_provider.dart';
import '../widgets/config_required_screen.dart';

/// Named route paths for Milestone 1 navigation.
class AppRoutes {
  AppRoutes._();

  static const String configRequired = '/config-required';
  static const String auth = '/auth';
  static const String items = '/items';
  static const String addItem = '/items/add';
  static const String notificationSettings = '/settings/notifications';

  static String itemDetails(String id) => '/items/$id';
  static String editItem(String id) => '/items/$id/edit';
}

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen(currentUserProvider, (_, _) => notifyListeners());
    ref.listen(supabaseInitializedProvider, (_, _) => notifyListeners());
  }
}

/// Provides the application [GoRouter] with auth and configuration guards.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: AppRoutes.items,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final isConfigured = ref.read(supabaseInitializedProvider);
      final location = state.matchedLocation;

      if (!isConfigured) {
        return location == AppRoutes.configRequired
            ? null
            : AppRoutes.configRequired;
      }

      final isSignedIn = ref.read(currentUserProvider) != null;

      if (!isSignedIn) {
        return location == AppRoutes.auth ? null : AppRoutes.auth;
      }

      if (location == AppRoutes.auth ||
          location == AppRoutes.configRequired ||
          location == '/') {
        return AppRoutes.items;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.configRequired,
        builder: (context, state) => const ConfigRequiredScreen(),
      ),
      GoRoute(
        path: AppRoutes.auth,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AppRoutes.notificationSettings,
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.items,
        builder: (context, state) => const DashboardScreen(),
        routes: [
          GoRoute(
            path: 'add',
            builder: (context, state) => const AddItemScreen(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) {
              final id = state.pathParameters['id']!;
              return ItemDetailsScreen(itemId: id);
            },
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) {
                  final id = state.pathParameters['id']!;
                  return EditItemScreen(itemId: id);
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
