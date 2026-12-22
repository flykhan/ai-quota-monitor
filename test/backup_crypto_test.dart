import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/services/backup_crypto.dart';

/// PBKDF2 with 210 000 iterations is slow in pure Dart; tests use fewer.
const int _iterations = 1000;

Uint8List _salt([int fill = 7]) => Uint8List.fromList(List<int>.filled(16, fill));

Uint8List _key(String password) => deriveKey(password, _salt(), iterations: _iterations);

void main() {
  group('deriveKey', () {
    test('is deterministic, 32 bytes and password dependent', () {
      final a = _key('pw');
      final b = deriveKey('pw', _salt(), iterations: _iterations);
      expect(a.length, 32);
      expect(a, equals(b));
      expect(_key('other'), isNot(equals(a)));
      expect(deriveKey('pw', _salt(8), iterations: _iterations), isNot(equals(a)));
    });
  });

  group('encrypt / decrypt', () {
    test('round-trips unicode plaintext with a 12-byte nonce and 16-byte tag', () {
      final key = _key('secret');
      final envelope = encrypt('账户 + 设置 🎉', key);
      expect(envelope.keys, containsAll(<String>['nonce', 'ciphertext', 'tag']));
      expect(base64Decode(envelope['nonce']!).length, 12);
      expect(base64Decode(envelope['tag']!).length, 16);
      expect(utf8.decode(decrypt(envelope, key)), '账户 + 设置 🎉');
    });

    test('uses a fresh nonce every time', () {
      final key = _key('secret');
      final a = encrypt('same', key);
      final b = encrypt('same', key);
      expect(a['nonce'], isNot(b['nonce']));
      expect(a['ciphertext'], isNot(b['ciphertext']));
    });

    test('a wrong key fails with the Chinese message', () {
      final envelope = encrypt('hello', _key('right'));
      expect(
        () => decrypt(envelope, _key('wrong')),
        throwsA(isA<BackupCryptoException>().having((e) => e.message, 'message', '备份口令错误或文件已损坏')),
      );
    });

    test('a tampered ciphertext fails', () {
      final key = _key('secret');
      final envelope = encrypt('hello world', key);
      final ciphertext = base64Decode(envelope['ciphertext']!);
      ciphertext[0] = ciphertext[0] ^ 0xff;
      final tampered = <String, String>{...envelope, 'ciphertext': base64Encode(ciphertext)};
      expect(() => decrypt(tampered, key), throwsA(isA<BackupCryptoException>()));
    });

    test('a tampered tag fails', () {
      final key = _key('secret');
      final envelope = encrypt('hello world', key);
      final tag = base64Decode(envelope['tag']!);
      tag[tag.length - 1] = tag[tag.length - 1] ^ 0x01;
      final tampered = <String, String>{...envelope, 'tag': base64Encode(tag)};
      expect(() => decrypt(tampered, key), throwsA(isA<BackupCryptoException>()));
    });
  });

  group('envelope', () {
    test('buildEnvelope has every field and round-trips', () {
      final envelope = buildEnvelope('{"a":1}', 'pw', salt: _salt(), iterations: _iterations);
      expect(envelope['format'], kBackupFormat);
      expect(envelope['version'], kBackupEnvelopeVersion);

      final kdf = envelope['kdf']! as Map;
      expect(kdf['algo'], kBackupKdfAlgo);
      expect(kdf['iterations'], _iterations);
      expect(base64Decode(kdf['salt'] as String).length, 16);

      final cipher = envelope['cipher']! as Map;
      expect(cipher['algo'], kBackupCipherAlgo);
      expect(base64Decode(cipher['nonce'] as String).length, 12);

      final payload = base64Decode(envelope['payload'] as String);
      expect(payload.length, greaterThan(16));

      expect(decryptEnvelopeJson(jsonEncode(envelope), 'pw'), '{"a":1}');
    });

    test('parseEnvelope rejects foreign, broken and future files', () {
      expect(() => parseEnvelope('not json'), throwsA(isA<BackupCryptoException>()));
      expect(() => parseEnvelope('[]'), throwsA(isA<BackupCryptoException>()));
      expect(() => parseEnvelope('{}'), throwsA(isA<BackupCryptoException>()));

      final envelope = buildEnvelope('x', 'pw', iterations: _iterations);
      expect(
        () => parseEnvelope(jsonEncode(<String, Object?>{...envelope, 'format': 'other'})),
        throwsA(isA<BackupCryptoException>()),
      );
      expect(
        () => parseEnvelope(jsonEncode(<String, Object?>{...envelope, 'version': 99})),
        throwsA(isA<BackupCryptoException>()),
      );
      final kdf = (envelope['kdf']! as Map).cast<String, Object?>();
      expect(
        () => parseEnvelope(
          jsonEncode(<String, Object?>{
            ...envelope,
            'kdf': <String, Object?>{...kdf, 'algo': 'scrypt'},
          }),
        ),
        throwsA(isA<BackupCryptoException>()),
      );
    });

    test('decryptEnvelopeJson fails with the wrong password', () {
      final raw = jsonEncode(buildEnvelope('data', 'right', iterations: _iterations));
      expect(
        () => decryptEnvelopeJson(raw, 'wrong'),
        throwsA(isA<BackupCryptoException>().having((e) => e.message, 'message', '备份口令错误或文件已损坏')),
      );
    });

    test('encodeEnvelopeBytes produces UTF-8 JSON bytes', () {
      final bytes = encodeEnvelopeBytes('hello', 'pw', iterations: _iterations);
      final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      expect(decoded['format'], kBackupFormat);
      expect(decryptEnvelope(decoded, 'pw'), 'hello');
    });
  });
}
