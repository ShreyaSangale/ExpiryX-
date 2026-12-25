/// Supported product categories in ExpiryX.
enum ItemCategory {
  food('Food'),
  medicine('Medicine'),
  other('Other');

  const ItemCategory(this.label);

  final String label;

  /// Parses a persisted database category string, falling back to [other].
  static ItemCategory fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final category in ItemCategory.values) {
      if (category.label.toLowerCase() == normalized) {
        return category;
      }
    }
    return ItemCategory.other;
  }
}
