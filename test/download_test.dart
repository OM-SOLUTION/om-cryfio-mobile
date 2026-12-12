import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/files/application/download_tracker.dart';
import 'package:om_cryfio/features/files/application/file_opener_gateway.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/datasources/object_store_client.dart';
import 'package:om_cryfio/features/files/data/files_repository.dart';
import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/features/keys/application/identity_providers.dart';
import 'package:om_cryfio/features/keys/data/key_backup_store.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';

const _account = '2d4a131c-fb62-4ed0-860c-2614d867609f';

/// The download endpoint, in memory: answers for one stored file.
final class FakeDownloadBackend implements HttpClientAdapter {
  FakeDownloadBackend(this.prepared, this.plaintextSize);

  final PreparedUpload prepared;
  final int plaintextSize;
  final requests = <RequestOptions>[];
  bool missing = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (missing) {
      return _json({
        'success': false,
        'code': 'RESOURCE_NOT_FOUND',
        'message': 'File was not found',
      }, 404);
    }
    return _json({
      'success': true,
      'data': {
        'encryptedDek': prepared.encryptedDek,
        'plaintextSizeBytes': plaintextSize,
        'encryptedSizeBytes': prepared.object.length,
        'chunkCount': prepared.chunkCount,
        'downloadUrl': 'memory://object',
        'downloadUrlExpiresAt': '2026-12-01T10:15:00Z',
      },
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

/// An object store that serves one object, and can flip a byte of it.
final class FakeObjectStore extends ObjectStoreClient {
  FakeObjectStore(this.object);

  final Uint8List object;
  bool tamper = false;
  Object? failWith;

  @override
  Future<Uint8List> get(
    String url, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final error = failWith;
    if (error != null) throw error;
    final bytes = Uint8List.fromList(object);
    if (tamper) bytes[bytes.length - 20] ^= 0x01;
    onProgress?.call(bytes.length ~/ 2, bytes.length);
    onProgress?.call(bytes.length, bytes.length);
    return bytes;
  }
}

/// A file opener that remembers what it was given.
final class FakeOpener implements FileOpenerGateway {
  OpenOutcome outcome = OpenOutcome.opened;
  String? openedName;
  Uint8List? openedBytes;
  var clears = 0;

  @override
  Future<OpenOutcome> open({
    required String name,
    required Uint8List bytes,
  }) async {
    openedName = name;
    openedBytes = bytes;
    return outcome;
  }

  @override
  Future<void> clear() async => clears++;
}

final class _OpenIdentity extends IdentityNotifier {
  _OpenIdentity(this._unlocked);
  final IdentityUnlocked _unlocked;

  @override
  IdentityState build() {
    super.build();
    return _unlocked;
  }
}

final class _Repo implements FilesRepository {
  @override
  Future<List<FileItem>> list({String? parentFolderId}) async => [
    FileItem.file(id: 'file-1', name: 'Report.pdf', details: '4 KB'),
  ];

  @override
  Future<FileItem> createFolder({
    required String name,
    String? parentFolderId,
  }) => throw UnimplementedError();

  @override
  Future<void> rename({required String id, required String name}) =>
      throw UnimplementedError();
}

void main() {
  setUpAll(() => MarqueeText.enabled = false);

  final defaultVisibleFor = DownloadTracker.doneVisibleFor;
  setUp(
    () => DownloadTracker.doneVisibleFor = const Duration(milliseconds: 300),
  );
  tearDown(() => DownloadTracker.doneVisibleFor = defaultVisibleFor);

  final content = Uint8List.fromList(
    List.generate(5000, (i) => (i * 7) & 0xFF),
  );

  // One stored file, encrypted for a generated key, shared by the tests.
  late IdentityKeyPair owner;
  late PreparedUpload stored;

  setUpAll(() async {
    owner = await IdentityCrypto().generateIdentity();
    stored = await FileTransferService.prepareUpload(
      plaintext: content,
      accountId: _account,
      publicKey: owner.publicKey,
    );
  });

  group('downloadErrorMessage', () {
    test('a missing file says it may have been deleted', () {
      expect(
        downloadErrorMessage(
          const FilesApiException(
            'File was not found',
            code: 'RESOURCE_NOT_FOUND',
          ),
        ),
        contains('deleted'),
      );
    });

    test('other errors are explained', () {
      expect(
        downloadErrorMessage(const FilesApiException('No envelope.')),
        'No envelope.',
      );
      expect(
        downloadErrorMessage(const FileTransferException('Damaged.')),
        'Damaged.',
      );
      expect(
        downloadErrorMessage(const ObjectStoreException('x')),
        contains('Check your connection'),
      );
      expect(downloadErrorMessage(StateError('x')), contains('could not'));
    });
  });

  group('safeFileName', () {
    test('removes what a file system refuses and keeps the rest', () {
      expect(DeviceFileOpener.safeFileName('Report.pdf'), 'Report.pdf');
      expect(DeviceFileOpener.safeFileName('a/b\\c:d.txt'), 'a_b_c_d.txt');
      expect(DeviceFileOpener.safeFileName('..'), 'file');
      expect(DeviceFileOpener.safeFileName('  '), 'file');
      expect(DeviceFileOpener.safeFileName('x' * 300).length, 200);
    });
  });

  group('the download tracker', () {
    late FakeDownloadBackend backend;
    late FakeObjectStore store;
    late FakeOpener opener;
    late ProviderContainer container;
    late IdentityUnlocked key;

    ProviderContainer makeContainer({AuthGate gate = AuthGate.signedIn}) {
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = backend;
      final container = ProviderContainer(
        overrides: [
          authGateProvider.overrideWithValue(gate),
          filesApiProvider.overrideWithValue(FilesApi(dio)),
          objectStoreClientProvider.overrideWithValue(store),
          fileOpenerProvider.overrideWithValue(opener),
          // Decrypt here: isolates do not mix with test timers.
          downloadDecryptProvider.overrideWithValue(
            (downloaded, identity, account) =>
                FileTransferService.decryptDownloaded(
                  downloaded,
                  identity: identity,
                  accountId: account,
                ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(downloadTrackerProvider, (_, _) {});
      return container;
    }

    setUp(() {
      backend = FakeDownloadBackend(stored, content.length);
      store = FakeObjectStore(stored.object);
      opener = FakeOpener();
      key = IdentityUnlocked(identity: owner, accountId: _account);
      container = makeContainer();
    });

    test('goes through the phases and hands the file to the opener', () async {
      final phases = <DownloadPhase>[];
      container.listen(downloadTrackerProvider, (_, next) {
        if (next != null && (phases.isEmpty || phases.last != next.phase)) {
          phases.add(next.phase);
        }
      });

      await container
          .read(downloadTrackerProvider.notifier)
          .start(resourceId: 'file-1', name: 'Report.pdf', key: key);

      expect(phases, [
        DownloadPhase.downloading,
        DownloadPhase.decrypting,
        DownloadPhase.opening,
        DownloadPhase.done,
      ]);
      expect(opener.openedName, 'Report.pdf');
      expect(opener.openedBytes, content);
      expect(backend.requests.single.path, '/api/v1/files/file-1/download');
    });

    test('clears old decrypted files when it starts', () {
      expect(opener.clears, 1);
    });

    test('a different account key cannot open the file', () async {
      final stranger = await IdentityCrypto().generateIdentity();

      await container
          .read(downloadTrackerProvider.notifier)
          .start(
            resourceId: 'file-1',
            name: 'Report.pdf',
            key: IdentityUnlocked(identity: stranger, accountId: _account),
          );

      final status = container.read(downloadTrackerProvider)!;
      expect(status.phase, DownloadPhase.failed);
      expect(status.error, contains('key cannot open'));
      expect(opener.openedBytes, isNull);
    });

    test('a changed byte in the stored file is reported as damaged', () async {
      store.tamper = true;

      await container
          .read(downloadTrackerProvider.notifier)
          .start(resourceId: 'file-1', name: 'Report.pdf', key: key);

      final status = container.read(downloadTrackerProvider)!;
      expect(status.phase, DownloadPhase.failed);
      expect(status.error, contains('damaged'));
      expect(opener.openedBytes, isNull);
    });

    test('a missing file fails with a clear message', () async {
      backend.missing = true;

      await container
          .read(downloadTrackerProvider.notifier)
          .start(resourceId: 'gone', name: 'Old.txt', key: key);

      final status = container.read(downloadTrackerProvider)!;
      expect(status.phase, DownloadPhase.failed);
      expect(status.error, contains('deleted'));
    });

    test('a storage failure fails with a connection message', () async {
      store.failWith = const ObjectStoreException('refused', statusCode: 403);

      await container
          .read(downloadTrackerProvider.notifier)
          .start(resourceId: 'file-1', name: 'Report.pdf', key: key);

      expect(
        container.read(downloadTrackerProvider)?.error,
        contains('Check your connection'),
      );
    });

    test('no app to open the file says so', () async {
      opener.outcome = OpenOutcome.noApp;

      await container
          .read(downloadTrackerProvider.notifier)
          .start(resourceId: 'file-1', name: 'Odd.xyz', key: key);

      final status = container.read(downloadTrackerProvider)!;
      expect(status.phase, DownloadPhase.failed);
      expect(status.error, contains('No app'));
    });

    test('an opener that fails says the file could not be opened', () async {
      opener.outcome = OpenOutcome.failed;

      await container
          .read(downloadTrackerProvider.notifier)
          .start(resourceId: 'file-1', name: 'Report.pdf', key: key);

      expect(
        container.read(downloadTrackerProvider)?.error,
        contains('could not be opened'),
      );
    });

    test(
      'the "Opened" notice goes away by itself, a failure does not',
      () async {
        final notifier = container.read(downloadTrackerProvider.notifier);
        await notifier.start(resourceId: 'file-1', name: 'a.pdf', key: key);
        expect(
          container.read(downloadTrackerProvider)?.phase,
          DownloadPhase.done,
        );

        await Future<void>.delayed(DownloadTracker.doneVisibleFor);
        expect(container.read(downloadTrackerProvider), isNull);

        store.failWith = const ObjectStoreException('x');
        await notifier.start(resourceId: 'file-1', name: 'a.pdf', key: key);
        await Future<void>.delayed(DownloadTracker.doneVisibleFor);
        expect(
          container.read(downloadTrackerProvider)?.phase,
          DownloadPhase.failed,
        );
        notifier.dismiss();
        expect(container.read(downloadTrackerProvider), isNull);
      },
    );

    test('only one download runs at a time', () async {
      final notifier = container.read(downloadTrackerProvider.notifier);
      final first = notifier.start(
        resourceId: 'file-1',
        name: 'first.pdf',
        key: key,
      );
      await notifier.start(resourceId: 'file-2', name: 'second.pdf', key: key);
      await first;

      expect(backend.requests, hasLength(1));
      expect(opener.openedName, 'first.pdf');
    });
  });

  group('tapping a file in the Files screen', () {
    late FakeDownloadBackend backend;
    late FakeObjectStore store;
    late FakeOpener opener;

    Future<void> pumpApp(WidgetTester tester, {bool unlocked = true}) async {
      backend = FakeDownloadBackend(stored, content.length);
      store = FakeObjectStore(stored.object);
      opener = FakeOpener();
      final dio = Dio(BaseOptions(baseUrl: 'http://test'))
        ..httpClientAdapter = backend;
      final key = IdentityUnlocked(identity: owner, accountId: _account);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 900);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGateProvider.overrideWithValue(AuthGate.signedIn),
            filesRepositoryProvider.overrideWithValue(_Repo()),
            filesApiProvider.overrideWithValue(FilesApi(dio)),
            objectStoreClientProvider.overrideWithValue(store),
            fileOpenerProvider.overrideWithValue(opener),
            downloadDecryptProvider.overrideWithValue(
              (downloaded, identity, account) =>
                  FileTransferService.decryptDownloaded(
                    downloaded,
                    identity: identity,
                    accountId: account,
                  ),
            ),
            if (unlocked)
              identityProvider.overrideWith(() => _OpenIdentity(key))
            else ...[
              accountIdSourceProvider.overrideWithValue(() => _account),
              keyBackupStoreProvider.overrideWithValue(_NoBackupStore()),
            ],
          ],
          child: const OmCryfioApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('downloads, decrypts and opens it, and says so', (
      tester,
    ) async {
      DownloadTracker.doneVisibleFor = const Duration(seconds: 4);
      await pumpApp(tester);

      await tester.tap(find.text('Report.pdf'));
      await tester.pumpAndSettle();

      expect(opener.openedName, 'Report.pdf');
      expect(opener.openedBytes, content);
      expect(find.text('Opened'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Opened'), findsNothing);
    });

    testWidgets('a failure shows its message and can be dismissed', (
      tester,
    ) async {
      await pumpApp(tester);
      backend.missing = true;

      await tester.tap(find.text('Report.pdf'));
      await tester.pumpAndSettle();

      expect(find.textContaining('deleted'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pump();
      expect(find.textContaining('deleted'), findsNothing);
    });

    testWidgets('with no key on this phone it explains and downloads nothing', (
      tester,
    ) async {
      await pumpApp(tester, unlocked: false);

      await tester.tap(find.text('Report.pdf'));
      await tester.pumpAndSettle();

      expect(find.text('No key on this phone'), findsOneWidget);
      expect(backend.requests, isEmpty);
    });
  });
}

final class _NoBackupStore implements KeyBackupStore {
  @override
  Future<void> save({
    required String accountId,
    required StoredKeyBackup keyBackup,
  }) async {}

  @override
  Future<StoredKeyBackup?> load(String accountId) async => null;
}
