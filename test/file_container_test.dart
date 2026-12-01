import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/crypto/file_container.dart';
import 'package:om_cryfio/core/crypto/file_crypto.dart';

void main() {
  final crypto = FileCrypto();

  Uint8List sample(int length) =>
      Uint8List.fromList(List.generate(length, (i) => (i * 31 + 7) & 0xFF));

  Future<(Uint8List, dynamic)> encrypt(int length) async {
    final key = await crypto.newFileVersionKey();
    final plain = sample(length);
    final encrypted = await crypto.encryptBytes(plain, fileKey: key);
    return (plain, (key, encrypted));
  }

  for (final length in [
    0,
    1,
    FileCrypto.defaultChunkSize - 1,
    FileCrypto.defaultChunkSize,
    FileCrypto.defaultChunkSize + 1,
    3 * FileCrypto.defaultChunkSize + 17,
  ]) {
    test('a $length byte file round trips through the container', () async {
      final key = await crypto.newFileVersionKey();
      final plain = sample(length);
      final encrypted = await crypto.encryptBytes(plain, fileKey: key);

      final bytes = FileContainer.encode(encrypted);
      expect(bytes.length, FileContainer.encodedLength(encrypted));

      final decoded = FileContainer.decode(bytes);
      expect(decoded.chunks.length, encrypted.chunks.length);
      expect(await crypto.decryptBytes(decoded, fileKey: key), plain);
    });
  }

  test('the size is the header, the file and a tag per chunk', () async {
    final (plain, parts) = await encrypt(2 * FileCrypto.defaultChunkSize + 5);
    final encrypted = (parts as (dynamic, EncryptedFile)).$2;
    final headerLength = encrypted.header.toCanonicalBytes().length;

    expect(
      FileContainer.encode(encrypted).length,
      9 + headerLength + plain.length + 3 * FileContainer.tagLength,
    );
  });

  group('a damaged container is refused', () {
    late Uint8List good;
    late EncryptedFile encrypted;

    setUp(() async {
      final key = await crypto.newFileVersionKey();
      encrypted = await crypto.encryptBytes(sample(1500), fileKey: key);
      good = FileContainer.encode(encrypted);
    });

    test('too short, wrong marker or wrong version', () {
      expect(() => FileContainer.decode(Uint8List(3)), throwsFormatException);
      expect(
        () => FileContainer.decode(Uint8List.fromList(good)..[0] = 0),
        throwsFormatException,
      );
      expect(
        () => FileContainer.decode(Uint8List.fromList(good)..[4] = 9),
        throwsFormatException,
      );
    });

    test('a cut-off file, or one with extra bytes', () {
      expect(
        () => FileContainer.decode(
          Uint8List.sublistView(good, 0, good.length - 1),
        ),
        throwsFormatException,
      );
      expect(
        () => FileContainer.decode(Uint8List.fromList([...good, 0])),
        throwsFormatException,
      );
      expect(
        () => FileContainer.decode(Uint8List.sublistView(good, 0, 12)),
        throwsFormatException,
      );
    });

    test('an absurd header length', () {
      final changed = Uint8List.fromList(good);
      ByteData.sublistView(changed, 5, 9).setUint32(0, 0xFFFFFFF);
      expect(() => FileContainer.decode(changed), throwsFormatException);
    });

    test('a changed header is refused or makes the chunks fail', () async {
      final key = await crypto.newFileVersionKey();
      final file = await crypto.encryptBytes(sample(10), fileKey: key);
      final bytes = FileContainer.encode(file);
      // The plain size digit is the 10 in the header: make it 11.
      final text = String.fromCharCodes(bytes);
      final at = text.indexOf('"plainSize":10');
      expect(at, greaterThan(0));
      final changed = Uint8List.fromList(bytes)
        ..[at + 13] = 0x31 + 0x00; // "11"

      // The cut-off or the tag check stops it: it can never decrypt.
      Future<void> tryOpen() async {
        final decoded = FileContainer.decode(changed);
        await crypto.decryptBytes(decoded, fileKey: key);
      }

      await expectLater(tryOpen(), throwsA(anything));
    });
  });

  test('the container hides the content', () async {
    final key = await crypto.newFileVersionKey();
    final secret = Uint8List.fromList(
      'a very recognisable secret sentence'.codeUnits,
    );
    final encrypted = await crypto.encryptBytes(secret, fileKey: key);
    final bytes = FileContainer.encode(encrypted);

    expect(String.fromCharCodes(bytes).contains('recognisable'), isFalse);
  });
}
