import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Password vault encryption: key from the master password with PBKDF2-HMAC-SHA256,
/// data sealed with AES-256-GCM. Nothing here touches the network.
///
/// File layout: "HWPV1" | iterations (4 bytes) | salt (16) | nonce (12) | cipher text | tag (16)
const int vaultIterations = 60000;
const List<int> _magic = [0x48, 0x57, 0x50, 0x56, 0x31]; // HWPV1
const int _headerLen = 5 + 4 + 16;

class WrongPassword implements Exception {
  const WrongPassword();
}

class VaultSession {
  final SecretKey key;
  final List<int> salt;
  final int iterations;
  List<Map<String, dynamic>> items;
  VaultSession(this.key, this.salt, this.iterations, this.items);
}

List<int> _randomBytes(int n) {
  final r = Random.secure();
  return List<int>.generate(n, (_) => r.nextInt(256));
}

Future<SecretKey> _deriveKey(String password, List<int> salt, int iterations) {
  final kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  return kdf.deriveKeyFromPassword(password: password, nonce: salt);
}

/// A new, empty vault protected by [password].
Future<VaultSession> createVault(String password,
    {int iterations = vaultIterations}) async {
  final salt = _randomBytes(16);
  final key = await _deriveKey(password, salt, iterations);
  return VaultSession(key, salt, iterations, []);
}

/// Re-protects the same vault with a new password.
Future<VaultSession> changePassword(VaultSession s, String password) async {
  final salt = _randomBytes(16);
  final key = await _deriveKey(password, salt, s.iterations);
  return VaultSession(key, salt, s.iterations, s.items);
}

/// Encrypts the session contents. A fresh random nonce is used every time.
Future<Uint8List> sealVault(VaultSession s) async {
  final plain = utf8.encode(jsonEncode({'v': 1, 'items': s.items}));
  final box = await AesGcm.with256bits().encrypt(plain, secretKey: s.key);
  final out = BytesBuilder();
  out.add(_magic);
  out.add([
    (s.iterations >> 24) & 255,
    (s.iterations >> 16) & 255,
    (s.iterations >> 8) & 255,
    s.iterations & 255,
  ]);
  out.add(s.salt);
  out.add(box.concatenation());
  return out.toBytes();
}

/// Throws [WrongPassword] if the password is wrong, [FormatException] if the file is not a vault.
Future<VaultSession> openVault(Uint8List bytes, String password) async {
  if (bytes.length < _headerLen + 12 + 16) {
    throw const FormatException('not a vault');
  }
  for (var i = 0; i < _magic.length; i++) {
    if (bytes[i] != _magic[i]) throw const FormatException('not a vault');
  }
  final iterations =
      (bytes[5] << 24) | (bytes[6] << 16) | (bytes[7] << 8) | bytes[8];
  if (iterations < 1000 || iterations > 5000000) {
    throw const FormatException('bad vault');
  }
  final salt = bytes.sublist(9, 25);
  final body = bytes.sublist(_headerLen);
  final key = await _deriveKey(password, salt, iterations);
  List<int> clear;
  try {
    final box = SecretBox.fromConcatenation(body, nonceLength: 12, macLength: 16);
    clear = await AesGcm.with256bits().decrypt(box, secretKey: key);
  } catch (_) {
    throw const WrongPassword();
  }
  final data = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  final items = <Map<String, dynamic>>[
    for (final e in (data['items'] as List<dynamic>? ?? const []))
      Map<String, dynamic>.from(e as Map),
  ];
  return VaultSession(key, salt, iterations, items);
}

/// Random password of [length] characters.
String generatePassword({int length = 14}) {
  const chars =
      'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789!@#\$%*?';
  final r = Random.secure();
  return List<String>.generate(length, (_) => chars[r.nextInt(chars.length)])
      .join();
}
