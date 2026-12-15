import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/core/idempotency/idempotency_key.dart';

void main() {
  test('a key is 32 lower-case hex characters, which the server accepts', () {
    final key = newIdempotencyKey();

    expect(key, hasLength(32));
    expect(key, matches(RegExp(r'^[0-9a-f]{32}$')));
    // The server's rule: 16-64 characters of A-Z a-z 0-9 _ -
    expect(key, matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
  });

  test('keys are different every time', () {
    final keys = {for (var i = 0; i < 2000; i++) newIdempotencyKey()};

    expect(keys, hasLength(2000));
  });

  test(
    'the generator is deterministic for a given random source (so it is testable)',
    () {
      expect(newIdempotencyKey(Random(7)), newIdempotencyKey(Random(7)));
      expect(newIdempotencyKey(Random(7)), isNot(newIdempotencyKey(Random(8))));
    },
  );

  test('bytes below 16 keep their leading zero so the length never varies', () {
    for (var seed = 0; seed < 200; seed++) {
      expect(newIdempotencyKey(Random(seed)), hasLength(32));
    }
  });
}
