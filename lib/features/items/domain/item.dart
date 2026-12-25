import '../../../core/utils/date_formatter.dart';
import 'item_category.dart';
import 'item_status.dart';

/// Domain entity representing an expiry-tracked product in ExpiryX.
class Item {
  const Item({
    required this.id,
    required this.userId,
    required this.name,
    required this.category,
    required this.expiryDate,
    required this.quantity,
    this.status = ItemStatus.active,
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  factory Item.fromJson(Map<String, dynamic> json) {
    final rawExpiry = json['expiry_date']?.toString() ?? '';
    final parsedExpiry = DateFormatter.tryParseStrictDate(rawExpiry);
    if (parsedExpiry == null) {
      throw FormatException('Invalid item expiry_date: "$rawExpiry"');
    }

    final rawCreatedAt = json['created_at']?.toString();
    final rawUpdatedAt = json['updated_at']?.toString();

    return Item(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      category: ItemCategory.fromString(json['category']?.toString()),
      expiryDate: parsedExpiry,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      status: ItemStatus.fromString(json['status']?.toString()),
      notes: json['notes']?.toString(),
      createdAt:
          rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null,
      updatedAt:
          rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null,
    );
  }

  final String id;
  final String userId;
  final String name;
  final ItemCategory category;
  final DateTime expiryDate;
  final int quantity;
  final ItemStatus status;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Item copyWith({
    String? id,
    String? userId,
    String? name,
    ItemCategory? category,
    DateTime? expiryDate,
    int? quantity,
    ItemStatus? status,
    String? notes,
    bool clearNotes = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Item(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      category: category ?? this.category,
      expiryDate: expiryDate ?? this.expiryDate,
      quantity: quantity ?? this.quantity,
      status: status ?? this.status,
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Item &&
        other.id == id &&
        other.userId == userId &&
        other.name == name &&
        other.category == category &&
        DateFormatter.dateOnly(other.expiryDate) ==
            DateFormatter.dateOnly(expiryDate) &&
        other.quantity == quantity &&
        other.status == status &&
        other.notes == notes;
  }

  @override
  int get hashCode => Object.hash(
        id,
        userId,
        name,
        category,
        DateFormatter.dateOnly(expiryDate),
        quantity,
        status,
        notes,
      );
}

/// Validated input payload used when creating or updating an [Item].
class ItemInput {
  const ItemInput({
    required this.name,
    required this.category,
    required this.expiryDate,
    required this.quantity,
    this.status = ItemStatus.active,
    this.notes,
  });

  final String name;
  final ItemCategory category;
  final DateTime expiryDate;
  final int quantity;
  final ItemStatus status;
  final String? notes;

  String get normalizedName => name.trim();

  String? get normalizedNotes {
    final trimmed = notes?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  Map<String, dynamic> toInsertJson({required String userId}) {
    return {
      'user_id': userId,
      'name': normalizedName,
      'category': category.label,
      'expiry_date': DateFormatter.toIsoDateString(expiryDate),
      'quantity': quantity,
      'status': status.value,
      'notes': normalizedNotes,
    };
  }

  Map<String, dynamic> toUpdateJson() {
    return {
      'name': normalizedName,
      'category': category.label,
      'expiry_date': DateFormatter.toIsoDateString(expiryDate),
      'quantity': quantity,
      'status': status.value,
      'notes': normalizedNotes,
    };
  }
}
