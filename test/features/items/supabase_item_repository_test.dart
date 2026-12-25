import 'dart:convert';
import 'dart:io';

import 'package:expiryx/core/errors/app_exception.dart';
import 'package:expiryx/features/items/data/supabase_item_repository.dart';
import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestHttpOverrides extends HttpOverrides {}

class _RecordedRequest {
  _RecordedRequest({
    required this.method,
    required this.path,
    required this.query,
    required this.body,
  });

  final String method;
  final String path;
  final String query;
  final String body;
}

String _dummyJwt({required String userId}) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': userId,
        'role': 'authenticated',
        'exp': 4102444800,
      }),
    ),
  );
  return '$header.$payload.signature';
}

void main() {
  late HttpServer server;
  late List<_RecordedRequest> requests;
  late Future<void> Function(HttpRequest request, String body) handler;

  setUpAll(() {
    HttpOverrides.global = _TestHttpOverrides();
  });

  setUp(() async {
    requests = [];
    handler = (request, body) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.json;
      request.response.write('[]');
    };

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add(
        _RecordedRequest(
          method: request.method,
          path: request.uri.path,
          query: request.uri.query,
          body: body,
        ),
      );
      await handler(request, body);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  Future<SupabaseClient> createSignedInClient() async {
    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

    handler = (request, body) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'access_token': _dummyJwt(userId: 'user-123'),
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'refresh-token',
          'user': {
            'id': 'user-123',
            'aud': 'authenticated',
            'role': 'authenticated',
            'email': 'test@expiryx.app',
            'app_metadata': <String, dynamic>{},
            'user_metadata': <String, dynamic>{},
            'created_at': '2026-12-14T00:00:00.000Z',
          },
        }),
      );
    };

    await client.auth.signInWithPassword(
      email: 'test@expiryx.app',
      password: 'password123',
    );
    requests.clear();
    return client;
  }

  group('SupabaseItemRepository behavior', () {
    test('throws AppException when user is not signed in', () async {
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test-publishable-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      final repository = SupabaseItemRepository(client);

      await expectLater(
        repository.getItems(),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('signed in'),
          ),
        ),
      );
      expect(requests, isEmpty);
    });

    test('createItem validates input before calling Supabase and posts payload',
        () async {
      final client = await createSignedInClient();
      addTearDown(client.dispose);
      final repository = SupabaseItemRepository(client);

      await expectLater(
        repository.createItem(
          ItemInput(
            name: '   ',
            category: ItemCategory.food,
            expiryDate: DateTime(2027, 5, 1),
            quantity: 1,
          ),
        ),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        repository.createItem(
          ItemInput(
            name: 'Milk',
            category: ItemCategory.food,
            expiryDate: DateTime(2020, 1, 1),
            quantity: 1,
          ),
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('past'),
          ),
        ),
      );
      expect(requests, isEmpty);

      handler = (request, body) async {
        request.response.statusCode = HttpStatus.created;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'id': 'item-1',
            'user_id': 'user-123',
            'name': 'Milk',
            'category': 'Food',
            'expiry_date': '2027-05-01',
            'quantity': 2,
            'notes': 'Keep cold',
            'created_at': '2026-12-14T10:00:00.000Z',
            'updated_at': '2026-12-14T10:00:00.000Z',
          }),
        );
      };

      final created = await repository.createItem(
        ItemInput(
          name: '  Milk  ',
          category: ItemCategory.food,
          expiryDate: DateTime(2027, 5, 1),
          quantity: 2,
          notes: 'Keep cold',
        ),
      );

      expect(created.id, 'item-1');
      expect(created.userId, 'user-123');
      expect(created.name, 'Milk');
      expect(requests, hasLength(1));
      expect(requests.single.method, 'POST');
      expect(requests.single.path, '/rest/v1/items');
      final sent = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(sent['user_id'], 'user-123');
      expect(sent['name'], 'Milk');
      expect(sent['category'], 'Food');
      expect(sent['expiry_date'], '2027-05-01');
      expect(sent['quantity'], 2);
    });

    test('getItems and getItemById retrieve and deserialize rows', () async {
      final client = await createSignedInClient();
      addTearDown(client.dispose);
      final repository = SupabaseItemRepository(client);

      handler = (request, body) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        if (request.uri.query.contains('id=eq.missing')) {
          request.response.write('null');
          return;
        }
        if (request.uri.query.contains('id=eq.item-1')) {
          request.response.write(
            jsonEncode({
              'id': 'item-1',
              'user_id': 'user-123',
              'name': 'Vitamin D',
              'category': 'Medicine',
              'expiry_date': '2027-08-10',
              'quantity': 1,
              'notes': null,
            }),
          );
          return;
        }
        request.response.write(
          jsonEncode([
            {
              'id': 'item-1',
              'user_id': 'user-123',
              'name': 'Vitamin D',
              'category': 'Medicine',
              'expiry_date': '2027-08-10',
              'quantity': 1,
              'notes': null,
            },
          ]),
        );
      };

      final items = await repository.getItems();
      expect(items, hasLength(1));
      expect(items.first.category, ItemCategory.medicine);

      final single = await repository.getItemById('item-1');
      expect(single?.name, 'Vitamin D');

      final missing = await repository.getItemById('missing');
      expect(missing, isNull);
    });

    test('updateItem and deleteItem throw when RLS/not-found returns empty',
        () async {
      final client = await createSignedInClient();
      addTearDown(client.dispose);
      final repository = SupabaseItemRepository(client);

      handler = (request, body) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write('null');
      };

      await expectLater(
        repository.updateItem(
          id: 'other-user-item',
          input: ItemInput(
            name: 'Updated',
            category: ItemCategory.other,
            expiryDate: DateTime(2027, 6, 1),
            quantity: 1,
          ),
        ),
        throwsA(isA<AppException>()),
      );

      await expectLater(
        repository.deleteItem('other-user-item'),
        throwsA(isA<AppException>()),
      );
    });

    test('maps PostgreSQL RLS error 42501 to friendly AppException', () async {
      final client = await createSignedInClient();
      addTearDown(client.dispose);
      final repository = SupabaseItemRepository(client);

      handler = (request, body) async {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'code': '42501',
            'message': 'new row violates row-level security policy',
          }),
        );
      };

      await expectLater(
        repository.getItems(),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('permission'),
          ),
        ),
      );
    });

    test('updateItemStatus validates transitions before patching Supabase',
        () async {
      final client = await createSignedInClient();
      addTearDown(client.dispose);
      final repository = SupabaseItemRepository(client);

      var currentStatus = 'active';
      handler = (request, body) async {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        if (request.method == 'PATCH') {
          final parsed = jsonDecode(body) as Map<String, dynamic>;
          currentStatus = parsed['status'] as String;
        }
        request.response.write(
          jsonEncode({
            'id': 'item-1',
            'user_id': 'user-123',
            'name': 'Whole Milk',
            'category': 'Food',
            'expiry_date': '2027-02-01',
            'quantity': 1,
            'status': currentStatus,
            'notes': null,
          }),
        );
      };

      final updated = await repository.updateItemStatus(
        id: 'item-1',
        status: ItemStatus.used,
      );
      expect(updated.status, ItemStatus.used);
      expect(requests.where((r) => r.method == 'PATCH'), hasLength(1));

      requests.clear();

      // Now item is `used`; transitioning to `discarded` must fail before PATCH.
      await expectLater(
        repository.updateItemStatus(
          id: 'item-1',
          status: ItemStatus.discarded,
        ),
        throwsA(isA<AppException>()),
      );
      expect(requests.where((r) => r.method == 'PATCH'), isEmpty);
    });
  });
}
