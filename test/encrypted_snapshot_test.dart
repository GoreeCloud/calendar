import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/encrypted_snapshot.dart';

void main() {
  final fixture = jsonDecode(
          File('test/fixtures/encrypted-snapshot-v1.json').readAsStringSync())
      as Map<String, dynamic>;
  final passphrase = fixture['passphrase'] as String;
  final expected = base64Decode(fixture['plaintext'] as String);
  final envelope = base64Decode(fixture['envelope'] as String);
  test('independent fixture decrypts; header and tag tampering fail', () async {
    expect(await decryptSnapshot(envelope, passphrase), expected);
    final damaged = Uint8List.fromList(envelope)..[10] ^= 1;
    await expectLater(
        decryptSnapshot(damaged, passphrase), throwsA(isA<SnapshotFailure>()));
    final tag = Uint8List.fromList(envelope)..[envelope.length - 1] ^= 1;
    await expectLater(
        decryptSnapshot(tag, passphrase), throwsA(isA<SnapshotFailure>()));
    await expectLater(
        decryptSnapshot(envelope, 'different synthetic passphrase'),
        throwsA(isA<SnapshotFailure>()));
  }, timeout: const Timeout(Duration(minutes: 3)));
  test('roundtrip uses fresh salt/nonce and rejects unsupported format',
      () async {
    final a = await encryptSnapshot(expected, passphrase),
        b = await encryptSnapshot(expected, passphrase);
    expect(a.sublist(9, 37), isNot(b.sublist(9, 37)));
    expect(await decryptSnapshot(a, passphrase), expected);
    final version = Uint8List.fromList(envelope)..[8] = 2;
    await expectLater(
        decryptSnapshot(version, passphrase), throwsA(isA<SnapshotFailure>()));
    await expectLater(decryptSnapshot(Uint8List(52), passphrase),
        throwsA(isA<SnapshotFailure>()));
    await expectLater(
        encryptSnapshot(Uint8List(maxSnapshotBytes + 1), passphrase),
        throwsA(isA<SnapshotFailure>()));
    await expectLater(
        encryptSnapshot(expected, 'short'), throwsA(isA<SnapshotFailure>()));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
