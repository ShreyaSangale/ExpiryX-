import 'dart:async';

import 'package:expiryx/app.dart';
import 'package:expiryx/core/supabase/supabase_provider.dart';
import 'package:expiryx/features/auth/data/auth_repository.dart';
import 'package:expiryx/features/auth/domain/app_user.dart';
import 'package:expiryx/features/auth/presentation/providers/auth_providers.dart';
import 'package:expiryx/features/items/data/item_repository.dart';
import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:expiryx/features/items/presentation/providers/dashboard_providers.dart';
import 'package:expiryx/features/items/presentation/providers/item_providers.dart';
import 'package:expiryx/features/notifications/domain/notification_preferences.dart';
import 'package:expiryx/features/notifications/presentation/providers/notification_providers.dart';
import 'package:expiryx/features/notifications/services/local_notification_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({AppUser? initialUser}) : _currentUser = initialUser;

  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _currentUser;

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Stream<AppUser?> authStateChanges() => _controller.stream;

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _currentUser = AppUser(id: 'user-1', email: email);
    _controller.add(_currentUser);
    return _currentUser!;
  }

  @override
  Future<SignUpOutcome> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    _currentUser = AppUser(id: 'user-1', email: email);
    _controller.add(_currentUser);
    return SignUpOutcome(
      user: _currentUser,
      requiresEmailConfirmation: false,
    );
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

class _FakeItemRepository implements ItemRepository {
  _FakeItemRepository({List<Item>? seed}) : _items = List<Item>.from(seed ?? []);

  final List<Item> _items;
  final _changesController = StreamController<void>.broadcast();
  int _counter = 100;

  @override
  Stream<void> watchItemChanges() => _changesController.stream;

  @override
  Future<Item> createItem(ItemInput input) async {
    final created = Item(
      id: 'item-${_counter++}',
      userId: 'user-1',
      name: input.normalizedName,
      category: input.category,
      expiryDate: input.expiryDate,
      quantity: input.quantity,
      status: input.status,
      notes: input.normalizedNotes,
    );
    _items.add(created);
    return created;
  }

  @override
  Future<void> deleteItem(String id) async {
    _items.removeWhere((item) => item.id == id);
  }

  @override
  Future<Item?> getItemById(String id) async {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<Item>> getItems() async {
    final copy = List<Item>.from(_items);
    copy.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    return copy;
  }

  @override
  Future<Item> updateItem({
    required String id,
    required ItemInput input,
  }) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw StateError('Item not found');
    }
    final updated = _items[index].copyWith(
      name: input.normalizedName,
      category: input.category,
      expiryDate: input.expiryDate,
      quantity: input.quantity,
      status: input.status,
      notes: input.normalizedNotes,
      clearNotes: input.normalizedNotes == null,
    );
    _items[index] = updated;
    return updated;
  }

  @override
  Future<Item> updateItemStatus({
    required String id,
    required ItemStatus status,
  }) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw StateError('Item not found');
    }
    ItemStatusTransitionValidator.validate(
      from: _items[index].status,
      to: status,
    );
    final updated = _items[index].copyWith(status: status);
    _items[index] = updated;
    return updated;
  }

  void dispose() {
    _changesController.close();
  }
}

class _FakeLocalNotificationService implements LocalNotificationService {
  final List<String> cancelledIds = [];
  NotificationPreferences? lastRescheduledPrefs;
  int rescheduleCount = 0;

  @override
  Future<void> initialize({
    void Function(String? payload)? onSelectNotification,
  }) async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> syncItemAlerts(
    Item item,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {}

  @override
  Future<void> cancelItemAlerts(String itemId) async {
    cancelledIds.add(itemId);
  }

  @override
  Future<void> rescheduleAll(
    List<Item> items,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {
    rescheduleCount++;
    lastRescheduledPrefs = preferences;
  }

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {}
}

Widget _buildTestApp({
  required AuthRepository authRepository,
  required ItemRepository itemRepository,
  LocalNotificationService? localNotificationService,
  bool isSupabaseConfigured = true,
  DateTime? fixedNow,
}) {
  return ProviderScope(
    overrides: [
      if (fixedNow != null) clockProvider.overrideWithValue(() => fixedNow),
      supabaseInitializedProvider.overrideWithValue(isSupabaseConfigured),
      authRepositoryProvider.overrideWithValue(authRepository),
      itemRepositoryProvider.overrideWithValue(itemRepository),
      if (localNotificationService != null)
        localNotificationServiceProvider
            .overrideWithValue(localNotificationService),
    ],
    child: const ExpiryXApp(),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows setup instructions when Supabase is not configured',
      (tester) async {
    final authRepo = _FakeAuthRepository();
    final itemRepo = _FakeItemRepository();
    addTearDown(() {
      authRepo.dispose();
      itemRepo.dispose();
    });

    await tester.pumpWidget(
      _buildTestApp(
        authRepository: authRepo,
        itemRepository: itemRepo,
        isSupabaseConfigured: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Supabase Configuration Missing'), findsOneWidget);
  });

  testWidgets(
      'supports auth sign-in, form validation, create, read, edit, and delete',
      (tester) async {
    final authRepo = _FakeAuthRepository();
    final itemRepo = _FakeItemRepository();
    addTearDown(() {
      authRepo.dispose();
      itemRepo.dispose();
    });

    await tester.pumpWidget(
      _buildTestApp(
        authRepository: authRepo,
        itemRepository: itemRepo,
      ),
    );
    await tester.pumpAndSettle();

    // Starts on AuthScreen when unauthenticated.
    expect(find.text('ExpiryX'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);

    // Invalid auth submission shows validation errors.
    await tester.tap(find.byKey(const Key('auth_submit_button')));
    await tester.pump();
    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);

    // Valid sign-in navigates to empty DashboardScreen.
    await tester.enterText(
      find.byKey(const Key('auth_email_field')),
      'shreya@expiryx.app',
    );
    await tester.enterText(
      find.byKey(const Key('auth_password_field')),
      'secret123',
    );
    await tester.tap(find.byKey(const Key('auth_submit_button')));
    await tester.pumpAndSettle();

    expect(find.text('No items added yet'), findsOneWidget);

    // Open Add Item screen.
    await tester.tap(find.byKey(const Key('add_item_fab')));
    await tester.pumpAndSettle();
    expect(find.text('Add Item'), findsOneWidget);

    // Required-field validation on empty submit.
    await tester.tap(find.byKey(const Key('item_submit_button')));
    await tester.pump();
    expect(find.text('Product name is required.'), findsOneWidget);
    expect(find.text('Expiry date is required.'), findsOneWidget);

    // Invalid past expiry date validation.
    await tester.enterText(
      find.byKey(const Key('item_name_field')),
      'Whole Milk',
    );
    await tester.enterText(
      find.byKey(const Key('item_expiry_date_field')),
      '2020-01-01',
    );
    await tester.tap(find.byKey(const Key('item_submit_button')));
    await tester.pump();
    expect(find.text('Expiry date cannot be in the past.'), findsOneWidget);

    // Valid creation -> refreshes DashboardScreen sections.
    final futureYear = DateTime.now().year + 1;
    await tester.enterText(
      find.byKey(const Key('item_expiry_date_field')),
      '$futureYear-06-15',
    );
    await tester.enterText(
      find.byKey(const Key('item_quantity_field')),
      '2',
    );
    await tester.enterText(
      find.byKey(const Key('item_notes_field')),
      'Refrigerate immediately',
    );
    await tester.tap(find.byKey(const Key('item_submit_button')));
    await tester.pumpAndSettle();

    expect(find.text('Whole Milk'), findsOneWidget);
    expect(find.textContaining('Food • Qty 2'), findsOneWidget);

    // Open Item Details screen.
    await tester.tap(find.text('Whole Milk'));
    await tester.pumpAndSettle();
    expect(find.text('Item Details'), findsOneWidget);
    expect(find.text('Refrigerate immediately'), findsOneWidget);

    // Open Edit Item screen and update fields.
    await tester.tap(find.byKey(const Key('edit_item_button')));
    await tester.pumpAndSettle();
    expect(find.text('Edit Item'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('item_name_field')),
      'Organic Whole Milk',
    );
    await tester.enterText(
      find.byKey(const Key('item_quantity_field')),
      '3',
    );
    await tester.tap(find.byKey(const Key('item_submit_button')));
    await tester.pumpAndSettle();

    expect(find.text('Organic Whole Milk'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // Delete item with confirmation dialog.
    await tester.tap(find.byKey(const Key('delete_item_button')));
    await tester.pumpAndSettle();
    expect(find.text('Delete Item'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm_delete_button')));
    await tester.pumpAndSettle();

    expect(find.text('No items added yet'), findsOneWidget);
  });

  testWidgets(
      'displays Dashboard sections, badges, category filters, and search',
      (tester) async {
    final fixedToday = DateTime(2026, 12, 15);
    final authRepo = _FakeAuthRepository(
      initialUser: const AppUser(id: 'user-1', email: 'shreya@expiryx.app'),
    );
    final itemRepo = _FakeItemRepository(
      seed: [
        Item(
          id: '1',
          userId: 'user-1',
          name: 'Fresh Strawberries',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 15), // 0 days -> Expires Today
          quantity: 1,
        ),
        Item(
          id: '2',
          userId: 'user-1',
          name: 'Amoxicillin',
          category: ItemCategory.medicine,
          expiryDate: DateTime(2026, 12, 17), // 2 days -> High Urgency
          quantity: 1,
        ),
        Item(
          id: '3',
          userId: 'user-1',
          name: 'AA Batteries',
          category: ItemCategory.other,
          expiryDate: DateTime(2026, 12, 20), // 5 days -> Upcoming
          quantity: 4,
        ),
        Item(
          id: '4',
          userId: 'user-1',
          name: 'Olive Oil',
          category: ItemCategory.food,
          expiryDate: DateTime(2027, 1, 10), // >7 days -> Active
          quantity: 1,
        ),
        Item(
          id: '5',
          userId: 'user-1',
          name: 'Old Yogurt',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 13), // -2 days -> Expired
          quantity: 1,
        ),
        Item(
          id: '6',
          userId: 'user-1',
          name: 'Used Cough Syrup',
          category: ItemCategory.medicine,
          expiryDate: DateTime(2026, 12, 28),
          quantity: 1,
          status: ItemStatus.used,
        ),
      ],
    );
    addTearDown(() {
      authRepo.dispose();
      itemRepo.dispose();
    });

    await tester.pumpWidget(
      _buildTestApp(
        authRepository: authRepo,
        itemRepository: itemRepo,
        fixedNow: fixedToday,
      ),
    );
    await tester.pumpAndSettle();

    // Verifies summary counts and section headers (used item excluded).
await tester.scrollUntilVisible(
  find.byKey(const Key('section_expiring_soon')),
  200,
  scrollable: find.byType(Scrollable).first,
);
expect(find.byKey(const Key('section_expiring_soon')), findsOneWidget);

await tester.scrollUntilVisible(
  find.byKey(const Key('section_active')),
  200,
  scrollable: find.byType(Scrollable).first,
);
expect(find.byKey(const Key('section_active')), findsOneWidget);

await tester.scrollUntilVisible(
  find.byKey(const Key('section_expired')),
  200,
  scrollable: find.byType(Scrollable).first,
);
expect(find.byKey(const Key('section_expired')), findsOneWidget);

    expect(find.text('Fresh Strawberries'), findsOneWidget);
    expect(find.text('Expires Today'), findsOneWidget);
    expect(find.text('Amoxicillin'), findsOneWidget);
    expect(find.text('High Urgency • 2d left'), findsOneWidget);
    expect(find.text('AA Batteries'), findsOneWidget);
    expect(find.text('Upcoming • 5d left'), findsOneWidget);
    expect(find.text('Olive Oil'), findsOneWidget);
    expect(find.text('Active • 26d left'), findsOneWidget);
    expect(find.text('Used Cough Syrup'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Old Yogurt'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Old Yogurt'), findsOneWidget);
    expect(find.text('Expired 2d ago'), findsOneWidget);

    // Scroll back up to filter chips & search bar.
    await tester.scrollUntilVisible(
      find.byKey(const Key('filter_medicine_chip')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );

    // Category filter: Medicine
    await tester.tap(find.byKey(const Key('filter_medicine_chip')));
    await tester.pumpAndSettle();
    expect(find.text('Amoxicillin'), findsOneWidget);
    expect(find.text('Fresh Strawberries'), findsNothing);
    expect(find.text('Olive Oil'), findsNothing);

    // Reset to All and search by name
    await tester.tap(find.byKey(const Key('filter_all_chip')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('dashboard_search_field')),
      'olive',
    );
    await tester.pumpAndSettle();
    expect(find.text('Olive Oil'), findsOneWidget);
    expect(find.text('Amoxicillin'), findsNothing);

    // Search with no matches shows empty filter state and Clear Filters works
    await tester.enterText(
      find.byKey(const Key('dashboard_search_field')),
      'nonexistent',
    );
    await tester.pumpAndSettle();
    expect(find.text('No matching products'), findsOneWidget);
    await tester.tap(find.byKey(const Key('clear_filters_button')));
    await tester.pumpAndSettle();
    expect(find.text('Fresh Strawberries'), findsOneWidget);
  });

  testWidgets(
      'configures reminder preferences and cancels notifications when marked used',
      (tester) async {
    final fixedToday = DateTime(2026, 12, 21);
    final authRepo = _FakeAuthRepository(
      initialUser: const AppUser(id: 'user-1', email: 'shreya@expiryx.app'),
    );
    final itemRepo = _FakeItemRepository(
      seed: [
        Item(
          id: 'milk-1',
          userId: 'user-1',
          name: 'Whole Milk',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 24),
          quantity: 1,
        ),
      ],
    );
    final localNotifService = _FakeLocalNotificationService();
    addTearDown(() {
      authRepo.dispose();
      itemRepo.dispose();
    });

    await tester.pumpWidget(
      _buildTestApp(
        authRepository: authRepo,
        itemRepository: itemRepo,
        localNotificationService: localNotifService,
        fixedNow: fixedToday,
      ),
    );
    await tester.pumpAndSettle();

    // Open Reminder Settings from Dashboard AppBar.
    await tester.tap(find.byKey(const Key('notification_settings_button')));
    await tester.pumpAndSettle();
    expect(find.text('Reminder Settings'), findsOneWidget);

    // Toggle 7-day reminder off and save preferences.
    await tester.tap(find.byKey(const Key('pref_7_days_switch')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('save_preferences_button')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('save_preferences_button')));
    await tester.pumpAndSettle();

    expect(localNotifService.lastRescheduledPrefs?.remind7Days, isFalse);

    // Navigate back to Dashboard -> open Item Details -> Mark Used.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Whole Milk'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mark_used_button')));
    await tester.pumpAndSettle();

    expect(localNotifService.cancelledIds, contains('milk-1'));
    expect(find.text('Whole Milk'), findsNothing);
  });

  testWidgets(
      'supports Dashboard quick Mark Used & confirmed Mark Discarded with cancellation',
      (tester) async {
    final fixedToday = DateTime(2026, 12, 24);
    final authRepo = _FakeAuthRepository(
      initialUser: const AppUser(id: 'user-1', email: 'shreya@expiryx.app'),
    );
    final itemRepo = _FakeItemRepository(
      seed: [
        Item(
          id: 'quick-1',
          userId: 'user-1',
          name: 'Greek Yogurt',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 26),
          quantity: 1,
        ),
        Item(
          id: 'quick-2',
          userId: 'user-1',
          name: 'Old Sauce',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 22),
          quantity: 1,
        ),
      ],
    );
    final localNotifService = _FakeLocalNotificationService();
    addTearDown(() {
      authRepo.dispose();
      itemRepo.dispose();
    });

    await tester.pumpWidget(
      _buildTestApp(
        authRepository: authRepo,
        itemRepository: itemRepo,
        localNotificationService: localNotifService,
        fixedNow: fixedToday,
      ),
    );
    await tester.pumpAndSettle();

    // Quick Mark Used removes item from active section and cancels reminders.
    await tester.tap(find.byKey(const Key('quick_used_quick-1')));
    await tester.pumpAndSettle();
    expect(find.text('Greek Yogurt'), findsNothing);
    expect(localNotifService.cancelledIds, contains('quick-1'));

    // Scroll to Expired item and ensure its quick action is clear of the bottom FAB.
    await tester.scrollUntilVisible(
      find.byKey(const Key('quick_discard_quick-2')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_discard_quick-2')));
    await tester.pumpAndSettle();

    expect(find.text('Discard Item'), findsOneWidget);

    // Cancel keeps item on dashboard.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Old Sauce'), findsOneWidget);

    // Confirm Discard removes item and cancels reminders.
    await tester.tap(find.byKey(const Key('quick_discard_quick-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_discard_button')));
    await tester.pumpAndSettle();

    expect(find.text('Old Sauce'), findsNothing);
    expect(localNotifService.cancelledIds, contains('quick-2'));
  });
}
