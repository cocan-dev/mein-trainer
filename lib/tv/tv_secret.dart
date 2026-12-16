/// How a phone and a TV know each other without saying their password aloud.
///
/// The phone has one secret of its own and makes a different key from it for
/// every TV. A TV learns that key once, when its owner says yes with the
/// remote. From then on each side only proves that it has the key, by signing
/// a number the other side has just made up.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

String randomHex([int bytes = 16]) {
  final random = Random.secure();
  return [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

String _sign(String key, String words) =>
    Hmac(sha256, utf8.encode(key)).convert(utf8.encode(words)).toString();

/// The key a phone with [secret] uses with the TV called [tv], and no other.
String keyForTv(String secret, String tv) => _sign(secret, 'tv:$tv');

/// The phone's proof for the TV, which made up [nonce].
String helloProof(String key, String nonce) => _sign(key, 'hi:$nonce');

/// The TV's proof for the phone, which made up [nonce].
String welcomeProof(String key, String nonce) => _sign(key, 'welcome:$nonce');

/// The phone's proof for the service that switches the TV on. The same words
/// are signed in `Tv.kt`.
String wakeProof(String key, String nonce) => _sign(key, 'wake:$nonce');

/// Whether two proofs are the same, taking as long for a near miss as for a
/// far one.
bool sameProof(String a, String b) {
  if (a.length != b.length) return false;
  var different = 0;
  for (var i = 0; i < a.length; i++) {
    different |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return different == 0;
}
