import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/expiry_classifier.dart';
import '../../domain/item_category.dart';
import 'item_providers.dart';

/// Injectable current-time provider so tests can pin calendar dates.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Active category filter and search query for the Home Dashboard.
class DashboardFilterState {
  const DashboardFilterState({
    this.selectedCategory,
    this.searchQuery = '',
  });

  final ItemCategory? selectedCategory;
  final String searchQuery;

  bool get hasActiveFilters =>
      selectedCategory != null || searchQuery.trim().isNotEmpty;

  DashboardFilterState copyWith({
    ItemCategory? selectedCategory,
    bool clearCategory = false,
    String? searchQuery,
  }) {
    return DashboardFilterState(
      selectedCategory:
          clearCategory ? null : (selectedCategory ?? this.selectedCategory),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

/// Manages category filtering and product search on the Home Dashboard.
class DashboardFilterController extends Notifier<DashboardFilterState> {
  @override
  DashboardFilterState build() => const DashboardFilterState();

  void setCategory(ItemCategory? category) {
    if (category == null || state.selectedCategory == category) {
      state = state.copyWith(clearCategory: true);
    } else {
      state = state.copyWith(selectedCategory: category);
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void clearAll() {
    state = const DashboardFilterState();
  }
}

final dashboardFilterProvider =
    NotifierProvider<DashboardFilterController, DashboardFilterState>(
  DashboardFilterController.new,
);

/// Classifies, filters, and sorts items into Expiring Soon, Active, and
/// Expired dashboard buckets.
final dashboardBucketsProvider = Provider<AsyncValue<DashboardBuckets>>((ref) {
  final itemsAsync = ref.watch(itemsControllerProvider);
  final filter = ref.watch(dashboardFilterProvider);
  final now = ref.watch(clockProvider)();

  return itemsAsync.whenData(
    (items) => ExpiryClassifier.buildDashboard(
      items,
      now: now,
      categoryFilter: filter.selectedCategory,
      searchQuery: filter.searchQuery,
    ),
  );
});

/// Unfiltered section totals for the top dashboard summary strip.
final dashboardSummaryBucketsProvider = Provider<DashboardBuckets?>((ref) {
  final itemsAsync = ref.watch(itemsControllerProvider);
  final now = ref.watch(clockProvider)();

  return itemsAsync.maybeWhen(
    data: (items) => ExpiryClassifier.buildDashboard(items, now: now),
    orElse: () => null,
  );
});
