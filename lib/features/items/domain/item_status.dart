import '../../../core/errors/app_exception.dart';

/// Inventory lifecycle status for an expiry-tracked product.
enum ItemStatus {
  active('active', 'Active'),
  used('used', 'Used'),
  expired('expired', 'Expired'),
  discarded('discarded', 'Discarded');

  const ItemStatus(this.value, this.label);

  final String value;
  final String label;

  /// Only items in [active] status count toward active inventory classification
  /// and advance reminder scheduling.
  bool get isActiveInventory => this == ItemStatus.active;

  /// Whether this item has been completed or disposed of and should be hidden
  /// from active/dashboard expiry sections.
  bool get isCompletedOrDiscarded =>
      this == ItemStatus.used || this == ItemStatus.discarded;

  /// Parses a database status string, defaulting to [active].
  static ItemStatus fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final status in ItemStatus.values) {
      if (status.value == normalized) {
        return status;
      }
    }
    return ItemStatus.active;
  }
}

/// Validates allowed inventory status transitions consistently across UI,
/// repository, and tests.
class ItemStatusTransitionValidator {
  const ItemStatusTransitionValidator._();

  static const Map<ItemStatus, Set<ItemStatus>> allowedTransitions = {
    ItemStatus.active: {
      ItemStatus.used,
      ItemStatus.discarded,
      ItemStatus.expired,
    },
    ItemStatus.expired: {
      ItemStatus.discarded,
      ItemStatus.used,
    },
    ItemStatus.used: {},
    ItemStatus.discarded: {},
  };

  /// Returns `true` if transitioning from [from] to [to] is valid.
  static bool canTransition({
    required ItemStatus from,
    required ItemStatus to,
  }) {
    if (from == to) return false;
    return allowedTransitions[from]?.contains(to) ?? false;
  }

  /// Throws an [AppException] if transitioning from [from] to [to] is invalid.
  static void validate({
    required ItemStatus from,
    required ItemStatus to,
  }) {
    if (from == to) {
      throw AppException('Item is already marked as ${to.label}.');
    }
    if (!canTransition(from: from, to: to)) {
      throw AppException(
        'Cannot transition item status from ${from.label} to ${to.label}.',
      );
    }
  }
}
