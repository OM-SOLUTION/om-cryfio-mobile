import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_filex/open_filex.dart';

import 'package:om_cryfio/features/files/application/file_opener_gateway.dart';

void main() {
  late Directory cache;
  late List<String> launched;
  late ResultType result;

  DeviceFileOpener opener() => DeviceFileOpener(
    cacheDirectory: () async => cache,
    launch: (path) async {
      launched.add(path);
      return OpenResult(type: result, message: 'test');
    },
  );

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('opener_test');
    launched = [];
    result = ResultType.done;
  });

  tearDown(() async {
    if (await cache.exists()) await cache.delete(recursive: true);
  });

  final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);

  test('writes the file under the cache and opens that path', () async {
    final outcome = await opener().open(name: 'Photo.jpg', bytes: bytes);

    expect(outcome, OpenOutcome.opened);
    final path = launched.single;
    expect(path.startsWith(cache.path), isTrue);
    expect(path.endsWith('Photo.jpg'), isTrue);
    expect(await File(path).readAsBytes(), bytes);
  });

  test('works the first time, when the opened folder does not exist yet', () {
    // This was the bug on the phone: the folder was never created, so nothing
    // could be written and every file "could not be opened".
    expect(Directory('${cache.path}/opened').existsSync(), isFalse);

    return expectLater(
      opener().open(name: 'a.txt', bytes: bytes),
      completion(OpenOutcome.opened),
    );
  });

  test('two files with the same name do not overwrite each other', () async {
    await opener().open(name: 'a.txt', bytes: bytes);
    await opener().open(name: 'a.txt', bytes: Uint8List.fromList([9]));

    expect(launched, hasLength(2));
    expect(launched[0], isNot(launched[1]));
    expect(await File(launched[0]).readAsBytes(), bytes);
  });

  test('a name with folders in it cannot write outside the folder', () async {
    await opener().open(name: '../../evil.txt', bytes: bytes);

    final path = launched.single;
    expect(
      path.startsWith('${cache.path}${Platform.pathSeparator}opened'),
      isTrue,
    );
    expect(File('${cache.parent.path}/evil.txt').existsSync(), isFalse);
  });

  test('says when no app opens the file type, or when opening fails', () async {
    result = ResultType.noAppToOpen;
    expect(await opener().open(name: 'a.xyz', bytes: bytes), OpenOutcome.noApp);

    result = ResultType.error;
    expect(
      await opener().open(name: 'a.txt', bytes: bytes),
      OpenOutcome.failed,
    );

    result = ResultType.permissionDenied;
    expect(
      await opener().open(name: 'a.txt', bytes: bytes),
      OpenOutcome.failed,
    );

    result = ResultType.fileNotFound;
    expect(
      await opener().open(name: 'a.txt', bytes: bytes),
      OpenOutcome.failed,
    );
  });

  test('clear deletes everything it wrote, and is fine when empty', () async {
    await opener().clear();

    await opener().open(name: 'a.txt', bytes: bytes);
    await opener().open(name: 'b.txt', bytes: bytes);
    expect(Directory('${cache.path}/opened').existsSync(), isTrue);

    await opener().clear();
    expect(Directory('${cache.path}/opened').existsSync(), isFalse);
    expect(File(launched.first).existsSync(), isFalse);
  });
}
