import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/files/application/file_picker_gateway.dart';
import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';

void main() {
  Stream<List<int>> pieces(int count, int size) =>
      Stream.fromIterable(List.generate(count, (_) => List.filled(size, 1)));

  group('readWithLimit', () {
    test('reads a file under the limit whole', () async {
      final bytes = await readWithLimit(pieces(3, 10), 100);

      expect(bytes, isA<Uint8List>());
      expect(bytes.length, 30);
    });

    test('a file exactly at the limit is read', () async {
      expect((await readWithLimit(pieces(10, 10), 100)).length, 100);
    });

    test('stops as soon as the file goes past the limit', () async {
      var read = 0;
      final stream = pieces(1000, 10).map((piece) {
        read++;
        return piece;
      });

      await expectLater(
        readWithLimit(stream, 100),
        throwsA(isA<FileTransferException>()),
      );
      // It gave up at the eleventh piece, not after reading all 1000.
      expect(read, 11);
    });

    test('an empty file is fine', () async {
      expect(await readWithLimit(const Stream.empty(), 100), isEmpty);
    });
  });
}
