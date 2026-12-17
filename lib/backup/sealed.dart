/// Locks a backup with a key that is made for that one backup and kept
/// nowhere.
///
/// The key is 256 random bits, shown to the rider as 52 letters and numbers.
/// The lock is XChaCha20-Poly1305: a 256 bit key is enough against a quantum
/// computer too, and this cipher needs no table lookups, so its speed does not
/// leak through timing. Nothing here is public-key crypto, so there is nothing
/// for a quantum computer to break.
///
/// A sealed file is: `CDSB`, the format version (2), the four letters of the
/// key's ID, 24 bytes of nonce, the locked backup, and a 16 byte seal. The
/// first nine bytes are signed by the seal too, so they cannot be changed.
/// Format 1 was the same backup without a lock.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';

import 'backup.dart';

/// The key does not belong to this backup. Carries the one the file needs.
class WrongKey implements Exception {
  const WrongKey({required this.needs, required this.got});

  final String needs;
  final String got;
}

/// The key is the right one and the file still will not open: it was changed
/// or it broke on the way.
class DamagedBackup implements Exception {
  const DamagedBackup();
}

const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const _keyBytes = 32;
const _keyLetters = 52;

/// A key for one backup.
class BackupKey {
  const BackupKey._(this._bytes);

  /// A new one, from the phone's secure random numbers.
  factory BackupKey.generate([Random? random]) {
    final source = random ?? Random.secure();
    return BackupKey._(List.generate(_keyBytes, (_) => source.nextInt(256)));
  }

  /// What the rider typed or pasted, or null when it cannot be a key. Spaces,
  /// dashes and capitals do not matter, and O, I and L read as 0, 1 and 1,
  /// as they are easy to mix up.
  static BackupKey? parse(String text) {
    final clean = text
        .toUpperCase()
        .replaceAll(RegExp(r'[^0-9A-Z]'), '')
        .replaceAll('O', '0')
        .replaceAll(RegExp('[IL]'), '1');
    if (clean.length != _keyLetters) return null;
    final bytes = <int>[];
    var buffer = 0;
    var bits = 0;
    for (final letter in clean.split('')) {
      final value = _alphabet.indexOf(letter);
      if (value < 0) return null;
      buffer = (buffer << 5) | value;
      bits += 5;
      if (bits >= 8) {
        bytes.add((buffer >> (bits - 8)) & 255);
        bits -= 8;
        buffer &= (1 << bits) - 1;
      }
    }
    // What is left over is padding, and padding is zero.
    if (bytes.length != _keyBytes || buffer != 0) return null;
    return BackupKey._(bytes);
  }

  final List<int> _bytes;

  /// The key as the rider sees it, in groups of four.
  String get text {
    final letters = _encode(_bytes);
    return [
      for (var i = 0; i < letters.length; i += 4)
        letters.substring(i, min(i + 4, letters.length)),
    ].join('-');
  }

  /// Four letters that name the key. Not secret: they come from a hash of it
  /// and are in the file name.
  String get id =>
      _encode(sha256.convert([1, ..._bytes]).bytes.sublist(0, 3))
          .substring(0, 4);

  @override
  String toString() => 'BackupKey($id)';
}

String _encode(List<int> bytes) {
  final out = StringBuffer();
  var buffer = 0;
  var bits = 0;
  for (final byte in bytes) {
    buffer = (buffer << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out.write(_alphabet[(buffer >> (bits - 5)) & 31]);
      bits -= 5;
    }
    buffer &= (1 << bits) - 1;
  }
  if (bits > 0) out.write(_alphabet[(buffer << (5 - bits)) & 31]);
  return out.toString();
}

const _magic = [0x43, 0x44, 0x53, 0x42]; // CDSB
const _version = 2;
const _headerLength = 9;
const _nonceLength = 24;
const _sealLength = 16;

final _cipher = Xchacha20.poly1305Aead();

/// True for a file that starts like a sealed backup.
bool isSealed(List<int> bytes) {
  if (bytes.length < _magic.length) return false;
  for (var i = 0; i < _magic.length; i++) {
    if (bytes[i] != _magic[i]) return false;
  }
  return true;
}

/// The ID of the key a sealed file needs. Throws [NotABackup] or
/// [NewerBackup].
String sealedId(List<int> bytes) {
  if (!isSealed(bytes) ||
      bytes.length < _headerLength + _nonceLength + _sealLength) {
    throw const NotABackup();
  }
  final version = bytes[4];
  if (version > _version) throw const NewerBackup();
  if (version < _version) throw const NotABackup();
  final id = String.fromCharCodes(bytes.sublist(5, _headerLength));
  if (id.length != 4 || id.split('').any((c) => !_alphabet.contains(c))) {
    throw const NotABackup();
  }
  return id;
}

/// [backup] locked with [key].
Future<List<int>> seal(List<int> backup, BackupKey key) async {
  final header = [..._magic, _version, ...ascii.encode(key.id)];
  final box = await _cipher.encrypt(
    backup,
    secretKey: SecretKey(key._bytes),
    nonce: _cipher.newNonce(),
    aad: header,
  );
  return [...header, ...box.nonce, ...box.cipherText, ...box.mac.bytes];
}

/// The backup inside a sealed file. Throws [NotABackup], [NewerBackup],
/// [WrongKey] or [DamagedBackup].
Future<List<int>> unseal(List<int> file, BackupKey key) async {
  final id = sealedId(file);
  if (key.id != id) throw WrongKey(needs: id, got: key.id);
  final box = SecretBox(
    file.sublist(_headerLength + _nonceLength, file.length - _sealLength),
    nonce: file.sublist(_headerLength, _headerLength + _nonceLength),
    mac: Mac(file.sublist(file.length - _sealLength)),
  );
  try {
    return await _cipher.decrypt(
      box,
      secretKey: SecretKey(key._bytes),
      aad: file.sublist(0, _headerLength),
    );
  } on SecretBoxAuthenticationError {
    throw const DamagedBackup();
  }
}
