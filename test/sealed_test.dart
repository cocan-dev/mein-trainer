import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mein_trainer/backup/backup.dart';
import 'package:mein_trainer/backup/sealed.dart';

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> unhex(String text) => [
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
];

void main() {
  test('the cipher gives the published answer', () async {
    // XChaCha20-Poly1305, the test vector of the IETF draft (appendix A.3.1).
    final box = await Xchacha20.poly1305Aead().encrypt(
      utf8.encode(
        'Ladies and Gentlemen of the class of \'99: If I could offer you '
        'only one tip for the future, sunscreen would be it.',
      ),
      secretKey: SecretKey(List.generate(32, (i) => 0x80 + i)),
      nonce: List.generate(24, (i) => 0x40 + i),
      aad: unhex('50515253c0c1c2c3c4c5c6c7'),
    );
    expect(
      hex(box.cipherText).substring(0, 64),
      'bd6d179d3e83d43b9576579493c0e939572a1700252bfaccbed2902c21396cbb',
    );
    expect(hex(box.mac.bytes), 'c0875924c1c7987947deafd8780acf49');
  });

  group('a key', () {
    test('is 52 letters in groups of four, and reads back', () {
      final key = BackupKey.generate();
      expect(key.text, matches(r'^([0-9A-Z]{4}-){12}[0-9A-Z]{4}$'));
      expect(BackupKey.parse(key.text)!.id, key.id);
      expect(key.id, matches(r'^[0-9A-Z]{4}$'));
      expect(key.toString(), isNot(contains(key.text.substring(0, 4))));
    });

    test('is new every time', () {
      expect(BackupKey.generate().text, isNot(BackupKey.generate().text));
      // And the same seed gives the same key, so the tests can rely on it.
      expect(
        BackupKey.generate(Random(1)).text,
        BackupKey.generate(Random(1)).text,
      );
    });

    test('reads back however it was pasted', () {
      final key = BackupKey.generate(Random(2));
      final mixed = key.text.toLowerCase().replaceAll('-', '  ');
      expect(BackupKey.parse('  $mixed \n')!.text, key.text);
      expect(BackupKey.parse('Key: ${key.text}.'), isNull);
    });

    test('is refused when it cannot be one', () {
      final key = BackupKey.generate(Random(3)).text;
      expect(BackupKey.parse(''), isNull);
      expect(BackupKey.parse('1234'), isNull);
      expect(BackupKey.parse(key.substring(0, key.length - 1)), isNull);
      expect(BackupKey.parse('$key-0000'), isNull);
      expect(BackupKey.parse('U' * 52), isNull);
    });
  });

  group('a sealed backup', () {
    final key = BackupKey.generate(Random(4));
    final plain = utf8.encode('{"ride": 1}');

    test('opens with its key and starts with its name', () async {
      final file = await seal(plain, key);
      expect(isSealed(file), isTrue);
      expect(sealedId(file), key.id);
      expect(await unseal(file, key), plain);
    });

    test('reads nothing without the key', () async {
      final file = await seal(plain, key);
      expect(utf8.decode(file, allowMalformed: true), isNot(contains('ride')));
    });

    test('is not the same twice, even with the same key', () async {
      expect(await seal(plain, key), isNot(await seal(plain, key)));
    });

    test('says which key it needs when given another', () async {
      final file = await seal(plain, key);
      final other = BackupKey.generate(Random(5));
      await expectLater(
        unseal(file, other),
        throwsA(
          isA<WrongKey>()
              .having((e) => e.needs, 'needs', key.id)
              .having((e) => e.got, 'got', other.id),
        ),
      );
    });

    test('is found damaged when a single bit changed', () async {
      final file = await seal(plain, key);
      for (final at in [20, file.length - 20, file.length - 1]) {
        final broken = [...file]..[at] ^= 1;
        await expectLater(
          unseal(broken, key),
          throwsA(isA<DamagedBackup>()),
          reason: 'byte $at',
        );
      }
    });

    test('cannot get another name without the seal breaking', () async {
      final file = await seal(plain, key);
      // The four letters of the name are signed too.
      final renamed = [...file]..[5] = '0'.codeUnitAt(0) == file[5] ? 49 : 48;
      await expectLater(unseal(renamed, key), throwsA(isA<WrongKey>()));
    });

    test('is refused when it is not one, or comes from a newer app', () async {
      final file = await seal(plain, key);
      expect(isSealed([0x1f, 0x8b, 8]), isFalse);
      expect(() => sealedId([1, 2, 3]), throwsA(isA<NotABackup>()));
      expect(() => sealedId(file.sublist(0, 20)), throwsA(isA<NotABackup>()));
      expect(() => sealedId([...file]..[4] = 3), throwsA(isA<NewerBackup>()));
    });
  });
}
