import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/validators.dart';
import '../domain/item.dart';
import '../domain/item_status.dart';
import 'item_repository.dart';

/// Supabase PostgreSQL implementation of [ItemRepository] protected by RLS.
class SupabaseItemRepository implements ItemRepository {
  SupabaseItemRepository(this._client);

  static const String _tableName = 'items';

  final SupabaseClient _client;

  String _requireUserId() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw const AppException('You must be signed in to manage items.');
    }
    return userId;
  }

  void _validateInput(ItemInput input, {required bool allowPastExpiry}) {
    final nameError = Validators.validateItemName(input.name);
    if (nameError != null) {
      throw AppException(nameError);
    }
    if (input.quantity <= 0) {
      throw const AppException('Quantity must be a whole number greater than 0.');
    }
    final notesError = Validators.validateNotes(input.normalizedNotes);
    if (notesError != null) {
      throw AppException(notesError);
    }
    final dateError = Validators.validateExpiryDate(
      input.expiryDate,
      allowPast: allowPastExpiry,
    );
    if (dateError != null) {
      throw AppException(dateError);
    }
  }

  @override
  Future<List<Item>> getItems() async {
    _requireUserId();
    try {
      final rows = await _client
          .from(_tableName)
          .select()
          .order('expiry_date', ascending: true)
          .order('created_at', ascending: false);

      return rows
          .map<Item>((row) => Item.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<Item?> getItemById(String id) async {
    _requireUserId();
    try {
      final row = await _client
          .from(_tableName)
          .select()
          .eq('id', id)
          .maybeSingle();
      if (row == null) {
        return null;
      }
      return Item.fromJson(Map<String, dynamic>.from(row));
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<Item> createItem(ItemInput input) async {
    final userId = _requireUserId();
    _validateInput(input, allowPastExpiry: false);
    try {
      final row = await _client
          .from(_tableName)
          .insert(input.toInsertJson(userId: userId))
          .select()
          .single();
      return Item.fromJson(Map<String, dynamic>.from(row));
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<Item> updateItem({
    required String id,
    required ItemInput input,
  }) async {
    _requireUserId();
    _validateInput(input, allowPastExpiry: true);
    try {
      final row = await _client
          .from(_tableName)
          .update(input.toUpdateJson())
          .eq('id', id)
          .select()
          .maybeSingle();
      if (row == null) {
        throw const AppException('Item not found or you do not have access.');
      }
      return Item.fromJson(Map<String, dynamic>.from(row));
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<Item> updateItemStatus({
    required String id,
    required ItemStatus status,
  }) async {
    _requireUserId();
    final existing = await getItemById(id);
    if (existing == null) {
      throw const AppException('Item not found or you do not have access.');
    }
    ItemStatusTransitionValidator.validate(
      from: existing.status,
      to: status,
    );

    try {
      final row = await _client
          .from(_tableName)
          .update({'status': status.value})
          .eq('id', id)
          .select()
          .maybeSingle();
      if (row == null) {
        throw const AppException('Item not found or you do not have access.');
      }
      return Item.fromJson(Map<String, dynamic>.from(row));
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<void> deleteItem(String id) async {
    _requireUserId();
    try {
      final deleted = await _client
          .from(_tableName)
          .delete()
          .eq('id', id)
          .select('id')
          .maybeSingle();
      if (deleted == null) {
        throw const AppException('Item not found or already deleted.');
      }
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Stream<void> watchItemChanges() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      return const Stream<void>.empty();
    }

    late final StreamController<void> controller;
    RealtimeChannel? channel;

    controller = StreamController<void>.broadcast(
      onListen: () {
        channel = _client
            .channel('public:items:$userId')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: _tableName,
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'user_id',
                value: userId,
              ),
              callback: (_) {
                if (!controller.isClosed) {
                  controller.add(null);
                }
              },
            )
            .subscribe();
      },
      onCancel: () async {
        final activeChannel = channel;
        channel = null;
        if (activeChannel != null) {
          await _client.removeChannel(activeChannel);
        }
      },
    );

    return controller.stream;
  }
}
