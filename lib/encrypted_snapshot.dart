import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

/// Versioned, authenticated binary envelope for a future read-only offline
/// snapshot. This codec does not persist data, store credentials or make requests.
const maxSnapshotBytes = 4 * 1024 * 1024;
const _prefix = <int>[71, 67, 65, 76, 83, 78, 65, 80, 1]; // GCALSNAP + version
const _saltLength = 16, _nonceLength = 12, _tagLength = 16;
const _headerLength = 9 + _saltLength + _nonceLength;
final _cipher = AesGcm.with256bits();
final _kdf = Pbkdf2.hmacSha256(iterations: 600000, bits: 256);

class SnapshotFailure implements Exception {
  final String message;
  const SnapshotFailure(this.message);
  @override
  String toString() => message;
}

List<int> _password(String passphrase) {
  final bytes = utf8.encode(passphrase);
  if (passphrase.runes.length < 12 || bytes.length > 1024) {
    throw const SnapshotFailure(
        'Use a separate passphrase of at least 12 characters and at most 1024 UTF-8 bytes.');
  }
  return bytes;
}

Future<SecretKey> _derive(List<int> password, List<int> salt) async {
  final input = SecretKeyData(password);
  try {
    return await _kdf.deriveKey(secretKey: input, nonce: salt);
  } finally {
    input.destroy();
    password.fillRange(0, password.length, 0);
  }
}

List<int> _random(int count) {
  final r = Random.secure();
  return List<int>.generate(count, (_) => r.nextInt(256));
}

Future<Uint8List> encryptSnapshot(
    Uint8List plaintext, String passphrase) async {
  if (plaintext.isEmpty || plaintext.length > maxSnapshotBytes) {
    throw const SnapshotFailure('Snapshot size is outside the allowed range.');
  }
  // Take a stable copy before asynchronous key derivation.
  final data = Uint8List.fromList(plaintext);
  final password = _password(passphrase);
  SecretKey? key;
  try {
    final salt = _random(_saltLength), nonce = _random(_nonceLength);
    final header = Uint8List.fromList([..._prefix, ...salt, ...nonce]);
    key = await _derive(password, salt);
    final box =
        await _cipher.encrypt(data, secretKey: key, nonce: nonce, aad: header);
    return Uint8List.fromList([...header, ...box.cipherText, ...box.mac.bytes]);
  } finally {
    key?.destroy();
    data.fillRange(0, data.length, 0);
    password.fillRange(0, password.length, 0);
  }
}

Future<Uint8List> decryptSnapshot(Uint8List envelope, String passphrase) async {
  if (envelope.length <= _headerLength + _tagLength ||
      envelope.length > _headerLength + maxSnapshotBytes + _tagLength ||
      !_prefix.asMap().entries.every((e) => envelope[e.key] == e.value)) {
    throw const SnapshotFailure('Unsupported or invalid encrypted snapshot.');
  }
  final data = Uint8List.fromList(envelope);
  final password = _password(passphrase);
  SecretKey? key;
  try {
    final header = data.sublist(0, _headerLength);
    final salt = header.sublist(_prefix.length, _prefix.length + _saltLength);
    final nonce = header.sublist(_prefix.length + _saltLength);
    key = await _derive(password, salt);
    final box = SecretBox(data.sublist(_headerLength, data.length - _tagLength),
        nonce: nonce, mac: Mac(data.sublist(data.length - _tagLength)));
    final clear = await _cipher.decrypt(box, secretKey: key, aad: header);
    final result = Uint8List.fromList(clear);
    // The library may return a fixed or unmodifiable buffer; no absolute memory
    // erasure claim is made. The returned plaintext belongs to the caller.
    return result;
  } on SecretBoxAuthenticationError {
    throw const SnapshotFailure(
        'Snapshot passphrase is incorrect or data is damaged.');
  } finally {
    key?.destroy();
    password.fillRange(0, password.length, 0);
  }
}
