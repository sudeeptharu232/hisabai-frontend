import 'dart:math';

/// A fresh random key for ONE logical "create this expense" action, sent as the
/// `Idempotency-Key` header. The server uses it to recognise a retry of the same request
/// (after a timeout, say) and return the expense it already created instead of making a
/// second one. 32 hex characters (128 random bits) fit the server's 16-64 character rule.
///
/// Not a secret and not an identity: it only has to be unique and unguessable.
String newIdempotencyKey([Random? random]) {
  final source = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    buffer.write(source.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
