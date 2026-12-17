import 'dart:math';

import 'package:doodle_rooms/features/auth/data/google_auth_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hashNonce is the lowercase hex SHA-256 Supabase expects', () {
    expect(
      hashNonce('abc'),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });

  test('raw nonces are long, URL safe and unique', () {
    final nonces = List.generate(50, (_) => generateRawNonce());
    for (final nonce in nonces) {
      expect(nonce, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
    }
    expect(nonces.toSet(), hasLength(nonces.length));
  });

  test('raw nonces come from the given random source', () {
    expect(
      generateRawNonce(random: Random(1)),
      generateRawNonce(random: Random(1)),
    );
  });
}
