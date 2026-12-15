import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'test_support.dart';

/// An in-memory stand-in for the expense endpoints, for UI tests.
class FakeExpenseServer {
  FakeExpenseServer({this.isOwner = true});

  static const token = '1|hisabai_fake';
  static const businessId = '0198a3c4-0000-7000-8000-000000000001';
  static const userId = 1;

  final bool isOwner;

  final List<Map<String, Object?>> categories = [
    _category('cat-inv', 'inventory_supplies', 'Inventory & supplies'),
    _category('cat-rent', 'rent', 'Rent'),
    _category('cat-other', 'other', 'Other'),
  ];
  final List<Map<String, Object?>> expenses = [];
  final List<String> requests = [];

  /// While set, expense-list requests wait for it (to observe the loading state).
  Completer<void>? listGate;

  /// The next N list requests fail with HTTP 500.
  int failListTimes = 0;

  /// The items of each expense, by expense id (M6). Like the real API, they appear in
  /// show/create/update responses and NEVER in the list.
  final Map<String, List<Map<String, Object?>>> itemsByExpense = {};

  /// The next N `GET /expenses/{id}` requests fail with HTTP 500 (to test the items error state).
  int failShowTimes = 0;

  /// While set, `GET /expenses/{id}` waits for it (to observe the items loading state).
  Completer<void>? showGate;

  /// The next N `PATCH` requests that carry `items` answer with [patchFailureStatus].
  int failItemPatchTimes = 0;
  int patchFailureStatus = 500;

  /// While set, a `PATCH` that carries `items` waits for it (to test double taps).
  Completer<void>? patchGate;

  /// Each `Idempotency-Key` header seen on a create, in order (null when none was sent).
  final List<String?> createIdempotencyKeys = [];

  // key -> (the exact body it was first used with, the expense it created)
  final Map<String, (String, String)> _creationKeys = {};

  int _nextId = 1;
  int _nextItemId = 1;

  static Map<String, Object?> _category(String id, String slug, String name) =>
      {
        'id': id,
        'name': name,
        'slug': slug,
        'is_system': true,
        'created_at': '2026-10-01T00:00:00+00:00',
      };

  int count(String key) => requests.where((r) => r == key).length;

  Map<String, Object?> seed(
    String merchant,
    int amountPaisa, {
    String categoryId = 'cat-other',
    String date = '2026-10-01',
    int createdBy = userId,
    String calendar = 'unknown',
    String? printedText,
    int? subtotal,
    int? tax,
    String? notes,
    String? purchaseId,
  }) {
    final expense = _build(
      {
        'merchant_name': merchant,
        'amount_paisa': amountPaisa,
        'category_id': categoryId,
        'expense_date': date,
        'original_calendar': calendar,
        'original_date_text': printedText,
        'subtotal_paisa': subtotal,
        'tax_paisa': tax,
        'notes': notes,
      },
      createdBy: createdBy,
      purchaseId: purchaseId,
    );
    expenses.insert(0, expense);
    return expense;
  }

  Map<String, Object?> _build(
    Map<String, dynamic> body, {
    int createdBy = userId,
    String? purchaseId,
  }) {
    final category = categories.firstWhere(
      (c) => c['id'] == body['category_id'],
    );
    return {
      'id': 'exp-${_nextId++}',
      'business_id': businessId,
      'created_by': createdBy,
      'purchase_id': purchaseId,
      'merchant_name': body['merchant_name'],
      'amount_paisa': body['amount_paisa'],
      'currency': 'NPR',
      'subtotal_paisa': body['subtotal_paisa'],
      'tax_paisa': body['tax_paisa'],
      'category': category,
      'category_id': category['id'],
      'expense_date': body['expense_date'],
      'original_date_text': body['original_date_text'],
      'original_calendar': body['original_calendar'] ?? 'unknown',
      'notes': body['notes'],
      'created_at': '2026-10-17T00:00:00+00:00',
      'updated_at': '2026-10-17T00:00:00+00:00',
    };
  }

  /// Gives an expense items (for tests). Each item: name, line_total_paisa and optionally
  /// quantity_milli / unit_price_paisa.
  void seedItems(String expenseId, List<Map<String, Object?>> items) {
    itemsByExpense[expenseId] = [
      for (var i = 0; i < items.length; i++) _item(items[i], i),
    ];
  }

  Map<String, Object?> _item(
    Map<String, Object?> input,
    int position, {
    String? id,
  }) {
    final quantity = input['quantity_milli'] as int?;
    final unit = input['unit_price_paisa'] as int?;
    final total = input['line_total_paisa']! as int;
    int? calculated;
    if (quantity != null && unit != null) {
      calculated =
          (unit ~/ 1000) * quantity + ((unit % 1000) * quantity + 500) ~/ 1000;
    }
    return {
      'id': id ?? 'item-${_nextItemId++}',
      'position': position,
      'name': input['name'],
      'quantity_milli': quantity,
      'unit_price_paisa': unit,
      'line_total_paisa': total,
      'calculated_line_total_paisa': calculated,
      'line_total_matches': calculated == null
          ? null
          : (calculated - total).abs() <= 100,
    };
  }

  /// The expense as show/create/update return it: with `items` and `items_total_paisa`.
  Map<String, Object?> withItems(Map<String, Object?> expense) {
    final items = itemsByExpense[expense['id']] ?? const [];
    final total = items.fold<int>(
      0,
      (sum, i) => sum + (i['line_total_paisa']! as int),
    );
    return {
      ...expense,
      'items': items,
      'items_total_paisa': items.isEmpty ? null : total,
    };
  }

  /// Replaces the items like the real server (matching ids update, no id creates, omitted
  /// ones are removed). Returns an error response, or null when the items were accepted.
  http.Response? _syncItems(String expenseId, List<dynamic> submitted) {
    final existing = {
      for (final item
          in itemsByExpense[expenseId] ?? const <Map<String, Object?>>[])
        item['id']! as String: item,
    };
    final errors = <String, List<String>>{};
    for (var i = 0; i < submitted.length; i++) {
      final row = submitted[i] as Map<String, dynamic>;
      final name = row['name'];
      if (name is! String || name.trim().isEmpty) {
        errors['items.$i.name'] = ['The items.$i.name field is required.'];
      } else if (name == 'REJECT-ITEM') {
        errors['items.$i.name'] = ['This item name is not accepted.'];
      }
      if (row['line_total_paisa'] is! int) {
        errors['items.$i.line_total_paisa'] = [
          'The items.$i.line_total_paisa field is required.',
        ];
      }
      final id = row['id'];
      if (id != null && !existing.containsKey(id)) {
        errors['items.$i.id'] = ['This item does not belong to this expense.'];
      }
    }
    if (errors.isNotEmpty) {
      return jsonResponse(422, {
        'message': errors.values.first.first,
        'errors': errors,
      });
    }
    itemsByExpense[expenseId] = [
      for (var i = 0; i < submitted.length; i++)
        _item(
          (submitted[i] as Map<String, dynamic>).cast<String, Object?>(),
          i,
          id: (submitted[i] as Map<String, dynamic>)['id'] as String?,
        ),
    ];
    return null;
  }

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    requests.add('${request.method} $path');

    if (request.headers['Authorization'] != 'Bearer $token') {
      return jsonResponse(401, {'message': 'Unauthenticated.'});
    }
    if (request.method == 'GET' && path == '/api/v1/me') {
      return jsonResponse(
        200,
        meJson(
          user: userJson(id: userId),
          businesses: [
            businessJson(
              id: businessId,
              name: 'Himal Kirana Pasal',
              role: isOwner ? 'owner' : 'member',
            ),
          ],
        ),
      );
    }

    final base = '/api/v1/businesses/$businessId';
    if (request.method == 'GET' && path == '$base/categories') {
      return jsonResponse(200, {'data': categories});
    }
    if (path == '$base/expenses') {
      if (request.method == 'GET') return _list(request);
      if (request.method == 'POST') return _create(request);
    }
    if (path.startsWith('$base/expenses/')) {
      final id = path.substring('$base/expenses/'.length);
      final index = expenses.indexWhere((e) => e['id'] == id);
      if (index < 0) return jsonResponse(404, {'message': 'Not found.'});
      switch (request.method) {
        case 'GET':
          final gate = showGate;
          if (gate != null) await gate.future;
          if (failShowTimes > 0) {
            failShowTimes--;
            return jsonResponse(500, {'message': 'Server Error'});
          }
          return jsonResponse(200, {'data': withItems(expenses[index])});
        case 'PATCH':
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final submittedItems = body.remove('items') as List<dynamic>?;
          if (submittedItems != null) {
            final patchGateNow = patchGate;
            if (patchGateNow != null) await patchGateNow.future;
            if (failItemPatchTimes > 0) {
              failItemPatchTimes--;
              return jsonResponse(patchFailureStatus, {
                'message': 'Something internal broke.',
              });
            }
            final refused = _syncItems(id, submittedItems);
            if (refused != null) return refused;
          }
          final merged = {...expenses[index], ...body};
          final rebuilt = _build(
            merged.cast<String, dynamic>(),
            createdBy: expenses[index]['created_by']! as int,
          );
          rebuilt['id'] = id;
          expenses[index] = rebuilt;
          return jsonResponse(200, {'data': withItems(rebuilt)});
        case 'DELETE':
          expenses.removeAt(index);
          itemsByExpense.remove(id);
          return jsonResponse(204);
      }
    }
    return jsonResponse(404, {'message': 'Not found.'});
  }

  Future<http.Response> _list(http.Request request) async {
    final gate = listGate;
    if (gate != null) await gate.future;
    if (failListTimes > 0) {
      failListTimes--;
      return jsonResponse(500, {'message': 'Server Error'});
    }

    final params = request.url.queryParameters;
    final q = params['q']?.toLowerCase();
    final categoryId = params['category_id'];
    final perPage = int.parse(params['per_page'] ?? '20');
    final page = int.parse(params['page'] ?? '1');

    final filtered = expenses.where((e) {
      if (q != null &&
          !(e['merchant_name']! as String).toLowerCase().contains(q))
        return false;
      if (categoryId != null && e['category_id'] != categoryId) return false;
      return true;
    }).toList();

    final lastPage = filtered.isEmpty ? 1 : (filtered.length / perPage).ceil();
    final start = (page - 1) * perPage;
    final slice = filtered.skip(start).take(perPage).toList();
    return jsonResponse(200, {
      'data': slice,
      'meta': {
        'current_page': page,
        'last_page': lastPage,
        'per_page': perPage,
        'total': filtered.length,
      },
    });
  }

  Future<http.Response> _create(http.Request request) async {
    final key = request.headers['Idempotency-Key'];
    createIdempotencyKeys.add(key);
    final body = jsonDecode(request.body) as Map<String, dynamic>;

    if (key != null && _creationKeys.containsKey(key)) {
      final (firstBody, expenseId) = _creationKeys[key]!;
      if (firstBody != request.body) {
        return jsonResponse(409, {
          'message':
              'This request key was already used to save a different expense. Check your expenses before saving again.',
          'code': 'idempotency_key_reused',
        });
      }
      final existing = expenses.firstWhere((e) => e['id'] == expenseId);
      return jsonResponse(201, {'data': withItems(existing)});
    }

    if (body['merchant_name'] == 'REJECT') {
      return jsonResponse(422, {
        'message': 'The merchant name is not accepted.',
        'errors': {
          'merchant_name': ['The merchant name is not accepted.'],
        },
      });
    }
    final submittedItems = body.remove('items') as List<dynamic>?;
    final expense = _build(body);
    if (submittedItems != null) {
      // On create there are no existing items, so an item id is refused (like the real API).
      final refused = _syncItems(expense['id']! as String, submittedItems);
      if (refused != null) return refused;
    }
    expenses.insert(0, expense);
    if (key != null)
      _creationKeys[key] = (request.body, expense['id']! as String);
    return jsonResponse(201, {'data': withItems(expense)});
  }
}
