import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/routing/app_router.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../domain/expiry_classifier.dart';
import '../../domain/item.dart';
import '../../domain/item_category.dart';
import '../../domain/item_status.dart';
import '../providers/dashboard_providers.dart';
import '../providers/item_providers.dart';
import '../widgets/dashboard_item_card.dart';
import '../widgets/item_status_actions.dart';

/// Home Dashboard showing Expiring Soon, Active, and Expired products with
/// category filters, search, urgency sorting, and real-time Supabase sync.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(pushNotificationServiceProvider).initialize().catchError((_) {}),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Recalculate calendar-day classifications and resync schedules if day or
    // timezone changed while backgrounded.
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(dashboardBucketsProvider);
      ref.invalidate(dashboardSummaryBucketsProvider);
      final items = ref.read(itemsControllerProvider).value;
      if (items != null) {
        unawaited(
          ref
              .read(notificationCoordinatorProvider)
              .syncInventory(items)
              .catchError((_) {}),
        );
      }
    }
  }

  Future<void> _signOut() async {
    await ref.read(authControllerProvider.notifier).signOut();
    if (!mounted) return;
    final authState = ref.read(authControllerProvider);
    if (authState.hasError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapErrorMessage(authState.error!))),
      );
    }
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(dashboardFilterProvider.notifier).setSearchQuery('');
  }

  void _clearAllFilters() {
    _searchController.clear();
    ref.read(dashboardFilterProvider.notifier).clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(itemsControllerProvider);
    final bucketsAsync = ref.watch(dashboardBucketsProvider);
    final summaryBuckets = ref.watch(dashboardSummaryBucketsProvider);
    final filter = ref.watch(dashboardFilterProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName),
        actions: [
          IconButton(
            key: const Key('notification_settings_button'),
            tooltip: 'Reminder settings',
            onPressed: () => context.push(AppRoutes.notificationSettings),
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            key: const Key('refresh_items_button'),
            tooltip: 'Refresh items',
            onPressed: () =>
                ref.read(itemsControllerProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            key: const Key('sign_out_button'),
            tooltip: 'Sign out',
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: bucketsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: mapErrorMessage(error),
          onRetry: () => ref.read(itemsControllerProvider.notifier).refresh(),
        ),
        data: (buckets) {
          final allItems = itemsAsync.value ?? const [];
          if (allItems.isEmpty && !filter.hasActiveFilters) {
            return _EmptyInventoryState(
              onAddItem: () => context.push(AppRoutes.addItem),
            );
          }

          return RefreshIndicator(
            onRefresh: () =>
                ref.read(itemsControllerProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                if (summaryBuckets != null) ...[
                  _SummaryStrip(buckets: summaryBuckets),
                  const SizedBox(height: 14),
                ],
                _SearchField(
                  controller: _searchController,
                  query: filter.searchQuery,
                  onChanged: (value) => ref
                      .read(dashboardFilterProvider.notifier)
                      .setSearchQuery(value),
                  onClear: _clearSearch,
                ),
                const SizedBox(height: 12),
                _CategoryFilterBar(
                  selectedCategory: filter.selectedCategory,
                  onSelect: (category) => ref
                      .read(dashboardFilterProvider.notifier)
                      .setCategory(category),
                ),
                const SizedBox(height: 16),
                if (buckets.isEmpty)
                  _NoMatchesState(
                    hasActiveFilters: filter.hasActiveFilters,
                    onClearFilters: _clearAllFilters,
                  )
                else ...[
                  _DashboardSectionBlock(
                    sectionKey: const Key('section_expiring_soon'),
                    title: DashboardSection.expiringSoon.title,
                    icon: Icons.warning_amber_rounded,
                    accentColor: const Color(0xFFB45309),
                    items: buckets.expiringSoon,
                    emptyLabel: 'No items expiring within 7 days',
                    onItemTap: (id) =>
                        context.push(AppRoutes.itemDetails(id)),
                    onMarkUsed: (item) => ItemStatusActions.applyStatus(
                      context: context,
                      ref: ref,
                      item: item,
                      targetStatus: ItemStatus.used,
                    ),
                    onMarkDiscarded: (item) => ItemStatusActions.applyStatus(
                      context: context,
                      ref: ref,
                      item: item,
                      targetStatus: ItemStatus.discarded,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _DashboardSectionBlock(
                    sectionKey: const Key('section_active'),
                    title: DashboardSection.active.title,
                    icon: Icons.check_circle_outline,
                    accentColor: const Color(0xFF0F766E),
                    items: buckets.active,
                    emptyLabel: 'No active items beyond 7 days',
                    onItemTap: (id) =>
                        context.push(AppRoutes.itemDetails(id)),
                    onMarkUsed: (item) => ItemStatusActions.applyStatus(
                      context: context,
                      ref: ref,
                      item: item,
                      targetStatus: ItemStatus.used,
                    ),
                    onMarkDiscarded: (item) => ItemStatusActions.applyStatus(
                      context: context,
                      ref: ref,
                      item: item,
                      targetStatus: ItemStatus.discarded,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _DashboardSectionBlock(
                    sectionKey: const Key('section_expired'),
                    title: DashboardSection.expired.title,
                    icon: Icons.error_outline,
                    accentColor: Theme.of(context).colorScheme.error,
                    items: buckets.expired,
                    emptyLabel: 'No expired items',
                    onItemTap: (id) =>
                        context.push(AppRoutes.itemDetails(id)),
                    onMarkUsed: (item) => ItemStatusActions.applyStatus(
                      context: context,
                      ref: ref,
                      item: item,
                      targetStatus: ItemStatus.used,
                    ),
                    onMarkDiscarded: (item) => ItemStatusActions.applyStatus(
                      context: context,
                      ref: ref,
                      item: item,
                      targetStatus: ItemStatus.discarded,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_item_fab'),
        onPressed: () => context.push(AppRoutes.addItem),
        icon: const Icon(Icons.add),
        label: const Text('Add Item'),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.buckets});

  final DashboardBuckets buckets;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SummaryMetricCard(
            key: const Key('summary_expiring_soon'),
            label: 'Expiring Soon',
            count: buckets.expiringSoon.length,
            containerColor: const Color(0xFFFFEDD5),
            textColor: const Color(0xFF9A3412),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryMetricCard(
            key: const Key('summary_active'),
            label: 'Active',
            count: buckets.active.length,
            containerColor: const Color(0xFFCCFBF1),
            textColor: const Color(0xFF115E59),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryMetricCard(
            key: const Key('summary_expired'),
            label: 'Expired',
            count: buckets.expired.length,
            containerColor: Theme.of(context).colorScheme.errorContainer,
            textColor: Theme.of(context).colorScheme.onErrorContainer,
          ),
        ),
      ],
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  const _SummaryMetricCard({
    super.key,
    required this.label,
    required this.count,
    required this.containerColor,
    required this.textColor,
  });

  final String label;
  final int count;
  final Color containerColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            count.toString(),
            style: theme.textTheme.titleLarge?.copyWith(
              color: textColor,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('dashboard_search_field'),
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: 'Search products by name or notes...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                key: const Key('clear_search_button'),
                tooltip: 'Clear search',
                onPressed: onClear,
                icon: const Icon(Icons.clear),
              ),
      ),
    );
  }
}

class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.selectedCategory,
    required this.onSelect,
  });

  final ItemCategory? selectedCategory;
  final ValueChanged<ItemCategory?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            key: const Key('filter_all_chip'),
            label: const Text('All'),
            selected: selectedCategory == null,
            onSelected: (_) => onSelect(null),
          ),
          const SizedBox(width: 8),
          for (final category in ItemCategory.values) ...[
            ChoiceChip(
              key: Key('filter_${category.name}_chip'),
              label: Text(category.label),
              selected: selectedCategory == category,
              onSelected: (_) => onSelect(category),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _DashboardSectionBlock extends StatelessWidget {
  const _DashboardSectionBlock({
    required this.sectionKey,
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.items,
    required this.emptyLabel,
    required this.onItemTap,
    required this.onMarkUsed,
    required this.onMarkDiscarded,
  });

  final Key sectionKey;
  final String title;
  final IconData icon;
  final Color accentColor;
  final List<ClassifiedItem> items;
  final String emptyLabel;
  final ValueChanged<String> onItemTap;
  final ValueChanged<Item> onMarkUsed;
  final ValueChanged<Item> onMarkDiscarded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: sectionKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: accentColor),
            const SizedBox(width: 8),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                items.length.toString(),
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Text(
              emptyLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                DashboardItemCard(
                  classifiedItem: items[i],
                  onTap: () => onItemTap(items[i].item.id),
                  onMarkUsed: () => onMarkUsed(items[i].item),
                  onMarkDiscarded: () => onMarkDiscarded(items[i].item),
                ),
                if (i < items.length - 1) const SizedBox(height: 10),
              ],
            ],
          ),
      ],
    );
  }
}

class _EmptyInventoryState extends StatelessWidget {
  const _EmptyInventoryState({required this.onAddItem});

  final VoidCallback onAddItem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'No items added yet',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Add food, medicine, or other products to track expiry urgency on your dashboard.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAddItem,
              icon: const Icon(Icons.add),
              label: const Text('Add First Item'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoMatchesState extends StatelessWidget {
  const _NoMatchesState({
    required this.hasActiveFilters,
    required this.onClearFilters,
  });

  final bool hasActiveFilters;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(
            Icons.search_off_outlined,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            hasActiveFilters
                ? 'No matching products'
                : 'No active inventory items',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            hasActiveFilters
                ? 'Try clearing your search or switching category filters.'
                : 'Add an item to display it on your dashboard.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (hasActiveFilters) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              key: const Key('clear_filters_button'),
              onPressed: onClearFilters,
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: const Text('Clear Filters'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
