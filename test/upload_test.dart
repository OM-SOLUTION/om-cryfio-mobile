import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/files/application/file_picker_gateway.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/application/upload_tracker.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/datasources/object_store_client.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';
import 'package:om_cryfio/features/files/presentation/sample_file_items.dart';
import 'package:om_cryfio/features/keys/application/identity_providers.dart';
import 'package:om_cryfio/features/keys/data/key_backup_store.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';

const _account = '2d4a131c-fb62-4ed0-860c-2614d867609f';

/// The backend's upload endpoints, in memory: records what it was sent and can
/// refuse the start with a chosen error.
final class FakeUploadBackend implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Map<String, dynamic>? startBody;
  ({int status, String code, String message})? failStart;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final failure = failStart;
    if (options.path == '/api/v1/uploads') {
      startBody = Map<String, dynamic>.from(options.data as Map);
      if (failure != null) {
        return _json({
          'success': false,
          'code': failure.code,
          'message': failure.message,
        }, failure.status);
      }
      final size = startBody!['encryptedSizeBytes'] as int;
      return _json({
        'success': true,
        'data': {
          'resourceId': 'resource-1',
          'versionId': 'version-1',
          'multipart': false,
          'partSizeBytes': 16 * 1024 * 1024,
          'uploadParts': [
            {
              'partNumber': 1,
              'expectedSizeBytes': size,
              'uploadUrl': 'memory://part/1',
            },
          ],
        },
      }, 200);
    }
    // .../complete
    return _json({
      'success': true,
      'data': {'resourceId': 'resource-1', 'versionId': 'version-1'},
    }, 200);
  }

  ResponseBody _json(Map<String, dynamic> body, int status) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

/// An object store in memory.
final class FakeStore extends ObjectStoreClient {
  final parts = <String, Uint8List>{};
  Object? failWith;

  @override
  Future<String> putPart(
    String url,
    Uint8List bytes, {
    void Function(int sentBytes)? onProgress,
  }) async {
    final error = failWith;
    if (error != null) throw error;
    onProgress?.call(bytes.length ~/ 2);
    onProgress?.call(bytes.length);
    parts[url] = bytes;
    return '"etag-1"';
  }
}

final class FakePicker implements FilePickerGateway {
  FakePicker(this.file);

  PickedFile? file;
  var picks = 0;

  @override
  Future<PickedFile?> pick() async {
    picks++;
    return file;
  }
}

PickedFile pickedFile(String name, int size) => PickedFile(
  name: name,
  size: size,
  readBytes: () async => Uint8List.fromList(List.filled(size, 7)),
);

/// An identity notifier that starts with the key already open.
final class OpenIdentity extends IdentityNotifier {
  OpenIdentity(this._unlocked);
  final IdentityUnlocked _unlocked;

  @override
  IdentityState build() {
    super.build();
    return _unlocked;
  }
}

void main() {
  setUpAll(() => MarqueeText.enabled = false);

  // The "Uploaded" notice leaves quickly, so tests do not wait four seconds.
  final defaultVisibleFor = UploadTracker.doneVisibleFor;
  setUp(() => UploadTracker.doneVisibleFor = const Duration(milliseconds: 300));
  tearDown(() => UploadTracker.doneVisibleFor = defaultVisibleFor);

  group('uploadErrorMessage', () {
    test('a full quota says the storage is full', () {
      expect(
        uploadErrorMessage(
          const FilesApiException(
            'Storage quota would be exceeded',
            code: 'CONFLICT',
          ),
        ),
        contains('storage is full'),
      );
    });

    test('other backend errors keep their message', () {
      expect(
        uploadErrorMessage(
          const FilesApiException('Destination folder was not found'),
        ),
        'Destination folder was not found',
      );
      expect(
        uploadErrorMessage(
          const FilesApiException('Upload is not pending', code: 'CONFLICT'),
        ),
        'Upload is not pending',
      );
    });

    test('transfer and storage errors are explained', () {
      expect(
        uploadErrorMessage(const FileTransferException('Too big.')),
        'Too big.',
      );
      expect(
        uploadErrorMessage(const ObjectStoreException('refused')),
        contains('Check your connection'),
      );
      expect(uploadErrorMessage(StateError('x')), contains('failed'));
    });
  });

  group('the upload tracker', () {
    late IdentityUnlocked key;
    late FakeUploadBackend backend;
    late FakeStore store;
    late ProviderContainer container;
    var invalidated = 0;

    setUp(() async {
      final identity = await IdentityCrypto().generateIdentity();
      key = IdentityUnlocked(identity: identity, accountId: _account);
      backend = FakeUploadBackend();
      store = FakeStore();
      invalidated = 0;

      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = backend;
      container = ProviderContainer(
        overrides: [
          filesApiProvider.overrideWithValue(FilesApi(dio)),
          objectStoreClientProvider.overrideWithValue(store),
          // Run the encrypting here: isolates do not mix with test timers.
          uploadPrepareProvider.overrideWithValue(
            (plain, account, publicKey) => FileTransferService.prepareUpload(
              plaintext: plain,
              accountId: account,
              publicKey: publicKey,
            ),
          ),
          filesRepositoryProvider.overrideWithValue(
            _CountingRepository(() => invalidated++),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(uploadTrackerProvider, (_, _) {});
    });

    test('goes through the phases and ends done', () async {
      final phases = <UploadPhase>[];
      container.listen(uploadTrackerProvider, (_, next) {
        if (next != null && (phases.isEmpty || phases.last != next.phase)) {
          phases.add(next.phase);
        }
      });

      await container
          .read(uploadTrackerProvider.notifier)
          .start(
            file: pickedFile('Report.pdf', 4096),
            folderId: 'd1',
            key: key,
          );

      expect(phases, [
        UploadPhase.encrypting,
        UploadPhase.sending,
        UploadPhase.finishing,
        UploadPhase.done,
      ]);
      final status = container.read(uploadTrackerProvider)!;
      expect(status.name, 'Report.pdf');
      expect(status.progress, 1);
      expect(status.error, isNull);
    });

    test(
      'sends the file name, folder and one envelope for the owner',
      () async {
        await container
            .read(uploadTrackerProvider.notifier)
            .start(
              file: pickedFile('Report.pdf', 4096),
              folderId: 'd1',
              key: key,
            );

        final body = backend.startBody!;
        expect(body['fileName'], 'Report.pdf');
        expect(body['parentFolderId'], 'd1');
        expect(body['plaintextSizeBytes'], 4096);
        final envelopes = body['keyEnvelopes'] as List;
        expect(envelopes, hasLength(1));
        expect((envelopes.single as Map)['recipientAccountId'], _account);
        // What was sent to the store is the whole encrypted object.
        expect(
          store.parts['memory://part/1']!.length,
          body['encryptedSizeBytes'],
        );
      },
    );

    test('a finished upload refreshes the folder it went to', () async {
      // The folder list is read once to know the provider is alive.
      await container.read(folderItemsProvider('d1').future);
      final before = invalidated;

      await container
          .read(uploadTrackerProvider.notifier)
          .start(file: pickedFile('a.txt', 10), folderId: 'd1', key: key);
      await container.read(folderItemsProvider('d1').future);

      expect(invalidated, greaterThan(before));
    });

    test('the "Uploaded" notice goes away by itself', () async {
      final notifier = container.read(uploadTrackerProvider.notifier);
      await notifier.start(
        file: pickedFile('a.txt', 10),
        folderId: null,
        key: key,
      );
      expect(container.read(uploadTrackerProvider)?.phase, UploadPhase.done);

      await Future<void>.delayed(UploadTracker.doneVisibleFor);
      expect(container.read(uploadTrackerProvider), isNull);
    });

    test('a full quota fails with a clear message', () async {
      backend.failStart = (
        status: 409,
        code: 'CONFLICT',
        message: 'Storage quota would be exceeded',
      );

      await container
          .read(uploadTrackerProvider.notifier)
          .start(file: pickedFile('big.bin', 100), folderId: null, key: key);

      final status = container.read(uploadTrackerProvider)!;
      expect(status.phase, UploadPhase.failed);
      expect(status.error, contains('storage is full'));
      expect(store.parts, isEmpty);
    });

    test('a storage failure fails with a connection message', () async {
      store.failWith = const ObjectStoreException('refused', statusCode: 403);

      await container
          .read(uploadTrackerProvider.notifier)
          .start(file: pickedFile('a.txt', 10), folderId: null, key: key);

      final status = container.read(uploadTrackerProvider)!;
      expect(status.phase, UploadPhase.failed);
      expect(status.error, contains('Check your connection'));
    });

    test('a failed upload stays until dismissed', () async {
      store.failWith = const ObjectStoreException('refused');
      final notifier = container.read(uploadTrackerProvider.notifier);
      await notifier.start(
        file: pickedFile('a.txt', 10),
        folderId: null,
        key: key,
      );

      await Future<void>.delayed(UploadTracker.doneVisibleFor);
      expect(container.read(uploadTrackerProvider)?.phase, UploadPhase.failed);

      notifier.dismiss();
      expect(container.read(uploadTrackerProvider), isNull);
    });

    test('only one upload runs at a time', () async {
      final notifier = container.read(uploadTrackerProvider.notifier);
      final first = notifier.start(
        file: pickedFile('first.txt', 10),
        folderId: null,
        key: key,
      );
      // Started while the first is still going.
      await notifier.start(
        file: pickedFile('second.txt', 10),
        folderId: null,
        key: key,
      );
      await first;

      expect(
        backend.requests.where((r) => r.path == '/api/v1/uploads'),
        hasLength(1),
      );
      expect(backend.startBody!['fileName'], 'first.txt');
    });

    test(
      'a file of unknown size that is too big fails without being sent',
      () async {
        await container
            .read(uploadTrackerProvider.notifier)
            .start(
              file: PickedFile(
                name: 'huge.mkv',
                size: null,
                readBytes: () async => throw const FileTransferException(
                  'This version can only send files up to 50 MB.',
                ),
              ),
              folderId: null,
              key: key,
            );

        final status = container.read(uploadTrackerProvider)!;
        expect(status.phase, UploadPhase.failed);
        expect(status.error, contains('50 MB'));
        expect(backend.requests, isEmpty);
      },
    );

    test('an empty file uploads too', () async {
      await container
          .read(uploadTrackerProvider.notifier)
          .start(file: pickedFile('empty.bin', 0), folderId: null, key: key);

      expect(container.read(uploadTrackerProvider)?.phase, UploadPhase.done);
      expect(backend.startBody!['plaintextSizeBytes'], 0);
    });
  });

  group('Add, then Upload file', () {
    late IdentityUnlocked key;
    late FakeUploadBackend backend;
    late FakeStore store;

    Future<FakePicker> pumpApp(
      WidgetTester tester, {
      PickedFile? file,
      bool unlocked = true,
      bool hasBackup = true,
    }) async {
      final identity = await IdentityCrypto().generateIdentity();
      key = IdentityUnlocked(identity: identity, accountId: _account);
      backend = FakeUploadBackend();
      store = FakeStore();
      final picker = FakePicker(file);
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = backend;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 900);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGateProvider.overrideWithValue(AuthGate.signedIn),
            filesRepositoryProvider.overrideWithValue(SampleFilesRepository()),
            filesApiProvider.overrideWithValue(FilesApi(dio)),
            objectStoreClientProvider.overrideWithValue(store),
            filePickerProvider.overrideWithValue(picker),
            uploadPrepareProvider.overrideWithValue(
              (plain, account, publicKey) => FileTransferService.prepareUpload(
                plaintext: plain,
                accountId: account,
                publicKey: publicKey,
              ),
            ),
            if (unlocked)
              identityProvider.overrideWith(() => OpenIdentity(key))
            else ...[
              accountIdSourceProvider.overrideWithValue(() => _account),
              keyBackupStoreProvider.overrideWithValue(
                _FixedStore(hasBackup: hasBackup),
              ),
            ],
          ],
          child: const OmCryfioApp(),
        ),
      );
      await tester.pumpAndSettle();
      return picker;
    }

    Future<void> chooseUpload(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upload file'));
      await tester.pump();
    }

    testWidgets('picks a file, uploads it and says so', (tester) async {
      // Long enough to be seen before the notice leaves.
      UploadTracker.doneVisibleFor = const Duration(seconds: 4);
      await pumpApp(tester, file: pickedFile('Report.pdf', 2048));

      await chooseUpload(tester);
      await tester.pumpAndSettle();

      expect(find.text('Uploaded'), findsOneWidget);
      expect(find.text('Report.pdf'), findsOneWidget);
      expect(backend.startBody!['fileName'], 'Report.pdf');

      // The notice leaves by itself.
      await tester.pump(
        UploadTracker.doneVisibleFor + const Duration(seconds: 1),
      );
      expect(find.text('Uploaded'), findsNothing);
    });

    testWidgets('cancelling the picker uploads nothing', (tester) async {
      final picker = await pumpApp(tester);

      await chooseUpload(tester);
      await tester.pumpAndSettle();

      expect(picker.picks, 1);
      expect(backend.requests, isEmpty);
    });

    testWidgets('a file over the limit is refused with an explanation', (
      tester,
    ) async {
      await pumpApp(
        tester,
        file: pickedFile('Movie.mkv', FileTransferService.maxBytes + 1),
      );

      await chooseUpload(tester);
      await tester.pumpAndSettle();

      expect(find.text('File too large'), findsOneWidget);
      expect(backend.requests, isEmpty);
    });

    testWidgets('a failed upload shows its message and can be dismissed', (
      tester,
    ) async {
      await pumpApp(tester, file: pickedFile('a.txt', 10));
      backend.failStart = (
        status: 409,
        code: 'CONFLICT',
        message: 'Storage quota would be exceeded',
      );

      await chooseUpload(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining('storage is full'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pump();
      expect(find.textContaining('storage is full'), findsNothing);
    });

    testWidgets('with no key on this phone it explains and picks nothing', (
      tester,
    ) async {
      final picker = await pumpApp(
        tester,
        file: pickedFile('a.txt', 10),
        unlocked: false,
        hasBackup: false,
      );

      await chooseUpload(tester);
      await tester.pumpAndSettle();

      expect(find.text('No key on this phone'), findsOneWidget);
      expect(picker.picks, 0);
      expect(backend.requests, isEmpty);
    });

    testWidgets('with the key locked it asks for the password first', (
      tester,
    ) async {
      final picker = await pumpApp(
        tester,
        file: pickedFile('a.txt', 10),
        unlocked: false,
      );

      await chooseUpload(tester);
      await tester.pumpAndSettle();

      expect(find.text('Unlock your files'), findsOneWidget);
      expect(picker.picks, 0);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(backend.requests, isEmpty);
    });
  });
}

/// A repository that only counts how often it is asked to list.
final class _CountingRepository extends SampleFilesRepository {
  _CountingRepository(this.onList);
  final void Function() onList;

  @override
  Future<List<FileItem>> list({String? parentFolderId}) {
    onList();
    return super.list(parentFolderId: parentFolderId);
  }
}

/// A key backup store that has a backup or has none; the backup itself is
/// never opened in these tests.
final class _FixedStore implements KeyBackupStore {
  _FixedStore({required this.hasBackup});
  final bool hasBackup;

  @override
  Future<void> save({
    required String accountId,
    required StoredKeyBackup keyBackup,
  }) async {}

  @override
  Future<StoredKeyBackup?> load(String accountId) async => hasBackup
      ? const StoredKeyBackup(publicKey: 'AAAA', backup: {'version': 1})
      : null;
}
