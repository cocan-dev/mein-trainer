/// How a phone and a TV come to share a key without it ever crossing the wifi,
/// and how they lock what they say after that.
///
/// A TV that meets a new phone shows a code of 12 letters and numbers. The
/// person types it on the phone. Both sides make the same key from the code
/// and from the numbers they made up for this meeting, and only a phone that
/// knows the code can prove it has that key. The key is then kept on both
/// sides. Each time they meet again they prove they still have it, make a
/// new session key from it and lock every message with that.
///
/// Locking is XChaCha20-Poly1305, as for the backups. The code is turned into
/// a key slowly on purpose, so that someone who recorded the meeting cannot
/// try all the codes.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

String randomHex([int bytes = 16]) {
  final random = Random.secure();
  return [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

String _sign(String key, String words) => hash.Hmac(
  hash.sha256,
  utf8.encode(key),
).convert(utf8.encode(words)).toString();

/// The phone's proof for the TV, which made up [nonce].
String helloProof(String key, String nonce) => _sign(key, 'hi:$nonce');

/// The TV's proof for the phone, which made up [nonce].
String welcomeProof(String key, String nonce) => _sign(key, 'welcome:$nonce');

/// The phone's proof that it knows the code, for a meeting in which the TV
/// made up [tvNonce] and the phone [phoneNonce].
String pairProof(String key, String tvNonce, String phoneNonce) =>
    _sign(key, 'pair:$tvNonce:$phoneNonce');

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

const _letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const codeLength = 12;

/// A new code for a TV to show: 60 random bits.
String newCode([Random? random]) {
  final source = random ?? Random.secure();
  return List.generate(
    codeLength,
    (_) => _letters[source.nextInt(_letters.length)],
  ).join();
}

/// What was typed, with spaces, dashes and capitals not mattering, and O, I
/// and L read as 0, 1 and 1. Null when it cannot be a code.
String? readCode(String text) {
  final clean = text
      .toUpperCase()
      .replaceAll(RegExp(r'[^0-9A-Z]'), '')
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1');
  if (clean.length != codeLength) return null;
  return clean.split('').any((c) => !_letters.contains(c)) ? null : clean;
}

/// A code as it is shown: in groups of four.
String showCode(String code) =>
    [for (var i = 0; i < code.length; i += 4) code.substring(i, i + 4)]
        .join('-');

/// How many rounds of hashing turn a code into a key.
const pairingRounds = 50000;

/// The key a phone and a TV keep, made from the code both of them have and
/// the numbers made up for this meeting. As 64 letters and numbers.
Future<String> pairingKey(
  String code,
  String tv,
  String tvNonce,
  String phoneNonce, {
  int rounds = pairingRounds,
}) async {
  final key =
      await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: rounds,
        bits: 256,
      ).deriveKey(
        secretKey: SecretKey(utf8.encode(code)),
        nonce: utf8.encode('col-du-sofa pair $tv $tvNonce $phoneNonce'),
      );
  return [
    for (final byte in await key.extractBytes())
      byte.toRadixString(16).padLeft(2, '0'),
  ].join();
}

final _cipher = Xchacha20.poly1305Aead();

/// What the phone says to the TV once they know each other, locked. Every
/// message gets the next number, and a message with a number that was already
/// used is not let through, so one that was recorded cannot be played again.
class LockedLine {
  LockedLine(String key, String tvNonce, String phoneNonce)
    : _key = SecretKey(
        hash.Hmac(
          hash.sha256,
          utf8.encode(key),
        ).convert(utf8.encode('session:$tvNonce:$phoneNonce')).bytes,
      );

  final SecretKey _key;
  int _sent = 0;
  int _heard = 0;

  static Uint8List _number(int n) => Uint8List(8)
    ..buffer.asByteData().setUint32(0, n ~/ 4294967296)
    ..buffer.asByteData().setUint32(4, n % 4294967296);

  /// [words] as one locked message.
  Future<List<int>> lock(Map<String, Object?> words) async {
    final number = _number(++_sent);
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode(words)),
      secretKey: _key,
      nonce: _cipher.newNonce(),
      aad: number,
    );
    return [...number, ...box.nonce, ...box.cipherText, ...box.mac.bytes];
  }

  /// What a locked message says, or null if it is not from the other side,
  /// was changed, or is old.
  Future<Object?> unlock(List<int> message) async {
    if (message.length < 8 + 24 + 16) return null;
    final number = message.sublist(0, 8);
    final data = ByteData.sublistView(Uint8List.fromList(number));
    final counter = data.getUint32(0) * 4294967296 + data.getUint32(4);
    if (counter <= _heard) return null;
    final box = SecretBox(
      message.sublist(32, message.length - 16),
      nonce: message.sublist(8, 32),
      mac: Mac(message.sublist(message.length - 16)),
    );
    try {
      final clear = await _cipher.decrypt(box, secretKey: _key, aad: number);
      // Counted only now that it is known to be real.
      if (counter <= _heard) return null;
      _heard = counter;
      return jsonDecode(utf8.decode(clear));
    } on SecretBoxAuthenticationError {
      return null;
    } on FormatException {
      return null;
    }
  }
}
