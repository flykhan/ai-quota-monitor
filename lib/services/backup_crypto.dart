import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Thrown when a backup cannot be decrypted, is malformed or is unsupported.
///
/// The message is user-facing Chinese and never contains the password or key.
class BackupCryptoException implements Exception {
  const BackupCryptoException(this.message);

  final String message;

  @override
  String toString() => 'BackupCryptoException: $message';
}

/// Outer envelope format written by [buildEnvelope].
const String kBackupFormat = 'quotalens-backup';

/// Version of the envelope layout; bump together with [buildEnvelope].
const int kBackupEnvelopeVersion = 1;

const String kBackupKdfAlgo = 'pbkdf2-sha256';
const String kBackupCipherAlgo = 'aes-256-gcm';

/// PBKDF2 iterations for the backup password (OWASP recommendation for
/// PBKDF2-HMAC-SHA256). Stored in the envelope so old backups stay readable.
const int kBackupKdfIterations = 210000;

const int _saltLength = 16;
const int _nonceLength = 12;
const int _tagLength = 16;
const int _keyLength = 32;

final Random _random = Random.secure();

/// Cryptographically secure random bytes (salt / nonce).
Uint8List randomBytes(int length) {
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    bytes[i] = _random.nextInt(256);
  }
  return bytes;
}

/// Derives the 32-byte AES-256 key from the backup [password] and [salt].
Uint8List deriveKey(String password, Uint8List salt, {int iterations = kBackupKdfIterations}) {
  final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
    ..init(Pbkdf2Parameters(salt, iterations, _keyLength));
  return derivator.process(Uint8List.fromList(utf8.encode(password)));
}

/// Encrypts [plaintext] with AES-256-GCM and a fresh 12-byte nonce.
///
/// Returns `{nonce, ciphertext, tag}`, all base64 encoded.
Map<String, String> encrypt(String plaintext, Uint8List key) {
  final nonce = randomBytes(_nonceLength);
  final cipher = GCMBlockCipher(AESEngine())
    ..init(true, AEADParameters(KeyParameter(key), _tagLength * 8, nonce, Uint8List(0)));
  final sealed = cipher.process(Uint8List.fromList(utf8.encode(plaintext)));
  return <String, String>{
    'nonce': base64Encode(nonce),
    'ciphertext': base64Encode(sealed.sublist(0, sealed.length - _tagLength)),
    'tag': base64Encode(sealed.sublist(sealed.length - _tagLength)),
  };
}

/// Decrypts a [encrypt] envelope.
///
/// Throws [BackupCryptoException] for a wrong key, a modified ciphertext or a
/// malformed envelope; the caller never sees which one it was.
Uint8List decrypt(Map<String, String> envelope, Uint8List key) {
  try {
    final nonce = base64Decode(envelope['nonce']!);
    final ciphertext = base64Decode(envelope['ciphertext']!);
    final tag = base64Decode(envelope['tag']!);
    if (nonce.length != _nonceLength || tag.length != _tagLength) {
      throw const FormatException('unexpected nonce or tag length');
    }
    final cipher = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(key), tag.length * 8, nonce, Uint8List(0)));
    return cipher.process(Uint8List.fromList(<int>[...ciphertext, ...tag]));
  } catch (_) {
    throw const BackupCryptoException('备份口令错误或文件已损坏');
  }
}

/// Builds the outer JSON envelope for [plaintext].
///
/// Layout: `{format, version, kdf:{algo, iterations, salt}, cipher:{algo, nonce}, payload}`,
/// where `payload` is `base64(ciphertext + tag)`.
Map<String, Object?> buildEnvelope(
  String plaintext,
  String password, {
  Uint8List? salt,
  int iterations = kBackupKdfIterations,
}) {
  final actualSalt = salt ?? randomBytes(_saltLength);
  final key = deriveKey(password, actualSalt, iterations: iterations);
  final encrypted = encrypt(plaintext, key);
  final ciphertext = base64Decode(encrypted['ciphertext']!);
  final tag = base64Decode(encrypted['tag']!);
  return <String, Object?>{
    'format': kBackupFormat,
    'version': kBackupEnvelopeVersion,
    'kdf': <String, Object?>{
      'algo': kBackupKdfAlgo,
      'iterations': iterations,
      'salt': base64Encode(actualSalt),
    },
    'cipher': <String, Object?>{'algo': kBackupCipherAlgo, 'nonce': encrypted['nonce']},
    'payload': base64Encode(Uint8List.fromList(<int>[...ciphertext, ...tag])),
  };
}

/// Encodes [buildEnvelope] as UTF-8 JSON bytes (the bytes uploaded to WebDAV).
Uint8List encodeEnvelopeBytes(
  String plaintext,
  String password, {
  Uint8List? salt,
  int iterations = kBackupKdfIterations,
}) => Uint8List.fromList(
  utf8.encode(jsonEncode(buildEnvelope(plaintext, password, salt: salt, iterations: iterations))),
);

/// Parses and validates the outer envelope JSON.
///
/// Throws [BackupCryptoException] when the file is not a QuotaLens backup or
/// uses an unsupported format / algorithm.
Map<String, Object?> parseEnvelope(String raw) {
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    throw const BackupCryptoException('备份文件不是有效的 JSON');
  }
  if (decoded is! Map) {
    throw const BackupCryptoException('备份文件格式无效');
  }
  final json = decoded.cast<String, Object?>();
  if (json['format'] != kBackupFormat) {
    throw const BackupCryptoException('这不是 QuotaLens 备份文件');
  }
  final version = json['version'];
  if (version is! int || version < 1 || version > kBackupEnvelopeVersion) {
    throw BackupCryptoException('不支持的备份版本：$version');
  }
  final kdf = json['kdf'];
  final cipher = json['cipher'];
  if (kdf is! Map || cipher is! Map) {
    throw const BackupCryptoException('备份文件缺少加密参数');
  }
  if (kdf['algo'] != kBackupKdfAlgo) {
    throw const BackupCryptoException('不支持的密钥派生算法');
  }
  if (cipher['algo'] != kBackupCipherAlgo) {
    throw const BackupCryptoException('不支持的加密算法');
  }
  final iterations = kdf['iterations'];
  if (iterations is! int || iterations < 1 || iterations > 2000000) {
    throw const BackupCryptoException('备份文件的密钥派生参数无效');
  }
  if (kdf['salt'] is! String || cipher['nonce'] is! String || json['payload'] is! String) {
    throw const BackupCryptoException('备份文件缺少加密参数');
  }
  return json;
}

/// Decrypts a [parseEnvelope] result back into the plain JSON bundle.
///
/// Throws [BackupCryptoException] with a Chinese message on a wrong password or
/// a corrupted file.
String decryptEnvelope(Map<String, Object?> envelope, String password) {
  final kdf = envelope['kdf']! as Map;
  final cipher = envelope['cipher']! as Map;
  late final Uint8List salt;
  late final Uint8List payload;
  try {
    salt = base64Decode(kdf['salt']! as String);
    payload = base64Decode(envelope['payload']! as String);
  } catch (_) {
    throw const BackupCryptoException('备份文件已损坏');
  }
  if (payload.length <= _tagLength) {
    throw const BackupCryptoException('备份文件已损坏');
  }
  final encrypted = <String, String>{
    'nonce': cipher['nonce']! as String,
    'ciphertext': base64Encode(payload.sublist(0, payload.length - _tagLength)),
    'tag': base64Encode(payload.sublist(payload.length - _tagLength)),
  };
  final key = deriveKey(password, salt, iterations: (kdf['iterations']! as num).toInt());
  final plain = decrypt(encrypted, key);
  try {
    return utf8.decode(plain);
  } catch (_) {
    throw const BackupCryptoException('备份口令错误或文件已损坏');
  }
}

/// Convenience: parse + decrypt a JSON backup in one call.
String decryptEnvelopeJson(String raw, String password) =>
    decryptEnvelope(parseEnvelope(raw), password);
