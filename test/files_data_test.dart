import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/files_repository.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';

/// A repository that answers from a map of folder id to items, records what it
/// was asked, and can fail.
final class FakeFilesRepository implements FilesRepository {
  FakeFilesRepository(this.folders);

  final Map<String?, List<FileItem>> folders;
  final listed = <String?>[];
  final created = <(String, String?)>[];
  Object? failWith;

  @override
  Future<List<FileItem>> list({String? parentFolderId}) async {
    listed.add(parentFolderId);
    final error = failWith;
    if (error != null) throw error;
    return List.of(folders[parentFolderId] ?? const []);
  }

  @override
  Future<FileItem> createFolder({
    required String name,
    String? parentFolderId,
  }) async {
    final error = failWith;
    if (error != null) throw error;
    created.add((name, parentFolderId));
    final folder = FileItem(
      id: 'new-${created.length}',
      name: name,
      kind: FileKind.folder,
      details: '',
    );
    (folders[parentFolderId] ??= []).add(folder);
    return folder;
  }

  final renamed = <(String, String)>[];

  /// Makes rename fail without making the listing fail.
  Object? renameFailsWith;

  @override
  Future<void> rename({required String id, required String name}) async {
    final error = renameFailsWith;
    if (error != null) throw error;
    renamed.add((id, name));
    for (final items in folders.values) {
      final index = items.indexWhere((item) => item.id == id);
      if (index < 0) continue;
      final old = items[index];
      items[index] = old.isFolder
          ? FileItem(id: id, name: name, kind: FileKind.folder, details: '')
          : FileItem.file(id: id, name: name, details: old.details);
    }
  }
}

/// Answers every request with [body] and keeps the last one.
final class _OneAnswer implements HttpClientAdapter {
  _OneAnswer(this.body);

  final Map<String, Object?> body;
  RequestOptions? request;
  Object? sent;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    sent = options.data;
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() => MarqueeText.enabled = false);

  group('how the backend\'s entries look on screen', () {
    final created = DateTime.utc(2026, 12, 1, 10);

    test('a file shows its plain size and kind, as uploaded', () {
      final item = ApiFilesRepository.toItem(
        ResourceEntry(
          id: 'f1',
          isFolder: false,
          name: 'Contract.pdf',
          fileExtension: 'pdf',
          plaintextSizeBytes: 1200000,
          encryptedSizeBytes: 1200300,
          createdAt: created,
          updatedAt: created,
        ),
      );

      expect(item.id, 'f1');
      expect(item.kind, FileKind.pdf);
      expect(item.details, '1.2 MB');
      expect(item.activity?.kind, FileActivityKind.uploaded);
      expect(item.isFolder, isFalse);
    });

    test('a file changed later shows as edited', () {
      final item = ApiFilesRepository.toItem(
        ResourceEntry(
          id: 'f2',
          isFolder: false,
          name: 'Notes.txt',
          plaintextSizeBytes: 10,
          createdAt: created,
          updatedAt: created.add(const Duration(hours: 2)),
        ),
      );

      expect(item.activity?.kind, FileActivityKind.edited);
      expect(
        item.activity?.at,
        created.add(const Duration(hours: 2)).toLocal(),
      );
    });

    test('a folder has no size and shows as created', () {
      final item = ApiFilesRepository.toItem(
        ResourceEntry(
          id: 'd1',
          isFolder: true,
          name: 'Documents',
          createdAt: created,
          updatedAt: created,
        ),
      );

      expect(item.isFolder, isTrue);
      expect(item.details, isEmpty);
      expect(item.activity?.kind, FileActivityKind.created);
    });

    test('an entry with no dates has no activity', () {
      final item = ApiFilesRepository.toItem(
        const ResourceEntry(id: 'x', isFolder: false, name: 'a.bin'),
      );

      expect(item.activity, isNull);
      expect(item.details, '0 B');
    });
  });

  Future<FakeFilesRepository> pumpApp(
    WidgetTester tester,
    Map<String?, List<FileItem>> folders, {
    Object? failWith,
  }) async {
    final repository = FakeFilesRepository(folders)..failWith = failWith;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGateProvider.overrideWithValue(AuthGate.signedIn),
          filesRepositoryProvider.overrideWithValue(repository),
        ],
        child: const OmCryfioApp(),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets('the top level shows what the repository lists', (tester) async {
    final repository = await pumpApp(tester, {
      null: [
        const FileItem(
          id: 'd1',
          name: 'Documents',
          kind: FileKind.folder,
          details: '',
        ),
        FileItem.file(id: 'f1', name: 'Contract.pdf', details: '1.2 MB'),
      ],
    });

    expect(repository.listed, [null]);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Contract.pdf'), findsOneWidget);
  });

  testWidgets('an empty folder says so', (tester) async {
    await pumpApp(tester, {null: []});

    expect(find.text('This folder is empty'), findsOneWidget);
  });

  testWidgets('a failure shows the message and Try again reloads', (
    tester,
  ) async {
    final repository = await pumpApp(tester, {
      null: [FileItem.file(id: 'f1', name: 'a.txt', details: '1 B')],
    }, failWith: const FilesApiException('The connection failed.'));

    expect(find.text('Could not load your files'), findsOneWidget);
    expect(find.text('The connection failed.'), findsOneWidget);

    repository.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('a.txt'), findsOneWidget);
    expect(find.text('Could not load your files'), findsNothing);
  });

  testWidgets('tapping a folder opens it, with its name as the title', (
    tester,
  ) async {
    final repository = await pumpApp(tester, {
      null: [
        const FileItem(
          id: 'd1',
          name: 'Documents',
          kind: FileKind.folder,
          details: '',
        ),
      ],
      'd1': [FileItem.file(id: 'f9', name: 'Inside.txt', details: '2 B')],
    });

    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();

    expect(repository.listed, [null, 'd1']);
    expect(find.widgetWithText(AppBar, 'Documents'), findsOneWidget);
    expect(find.text('Inside.txt'), findsOneWidget);

    // Back goes to the top level.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'My files'), findsOneWidget);
  });

  group('New folder', () {
    // The screen's search bar is a text field too: take the dialog's.
    Finder dialogField() => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );

    Future<void> openDialog(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New folder'));
      await tester.pumpAndSettle();
    }

    testWidgets('makes the folder and shows it', (tester) async {
      final repository = await pumpApp(tester, {null: []});

      await openDialog(tester);
      await tester.enterText(dialogField(), '  Taxes 2026  ');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(repository.created, [('Taxes 2026', null)]);
      expect(find.text('Taxes 2026'), findsOneWidget);
      expect(find.text('This folder is empty'), findsNothing);
    });

    testWidgets('inside a folder it is made in that folder', (tester) async {
      final repository = await pumpApp(tester, {
        null: [
          const FileItem(
            id: 'd1',
            name: 'Documents',
            kind: FileKind.folder,
            details: '',
          ),
        ],
        'd1': [],
      });

      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      await openDialog(tester);
      await tester.enterText(dialogField(), 'Receipts');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(repository.created, [('Receipts', 'd1')]);
      expect(find.text('Receipts'), findsOneWidget);
    });

    testWidgets('an empty or too long name is refused in the dialog', (
      tester,
    ) async {
      final repository = await pumpApp(tester, {null: []});

      await openDialog(tester);
      await tester.tap(find.text('Create'));
      await tester.pump();
      expect(find.text('Enter a name.'), findsOneWidget);

      await tester.enterText(dialogField(), 'x' * 256);
      await tester.tap(find.text('Create'));
      await tester.pump();
      expect(find.textContaining('255 characters'), findsOneWidget);

      expect(repository.created, isEmpty);
    });

    testWidgets('cancel makes nothing', (tester) async {
      final repository = await pumpApp(tester, {null: []});

      await openDialog(tester);
      await tester.enterText(dialogField(), 'Nope');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(repository.created, isEmpty);
    });

    testWidgets('a backend error is shown and nothing is added', (
      tester,
    ) async {
      final repository = await pumpApp(tester, {null: []});
      repository.failWith = const FilesApiException('Folder already exists.');

      await openDialog(tester);
      await tester.enterText(dialogField(), 'Dup');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.text('Folder already exists.'), findsOneWidget);
      expect(repository.created, isEmpty);
    });
  });

  test('rename sends PATCH with the name and returns the kept one', () async {
    final backend = _OneAnswer({
      'success': true,
      'data': {'id': 'f1', 'type': 'FILE', 'name': 'Invoice.pdf'},
    });
    final api = FilesApi(
      Dio(BaseOptions(baseUrl: 'http://backend'))..httpClientAdapter = backend,
    );

    final kept = await api.renameResource(
      resourceId: 'f1',
      name: 'Invoice.pdf',
    );

    expect(backend.request?.method, 'PATCH');
    expect(backend.request?.path, '/api/v1/resources/f1/name');
    expect(backend.sent, {'name': 'Invoice.pdf'});
    expect(kept, 'Invoice.pdf');
  });

  group('Rename', () {
    Finder dialogField() => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );

    Finder dialogButton(String label) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, label),
    );

    Future<FakeFilesRepository> openRename(
      WidgetTester tester,
      String name,
    ) async {
      final repository = await pumpApp(tester, {
        null: [
          const FileItem(
            id: 'd1',
            name: 'Documents',
            kind: FileKind.folder,
            details: '',
          ),
          FileItem.file(id: 'f1', name: 'Contract.pdf', details: '1.2 MB'),
        ],
      });
      await tester.tap(find.byTooltip('More options for $name'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename…'));
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('renames a file and shows the new name', (tester) async {
      final repository = await openRename(tester, 'Contract.pdf');

      expect(find.text('Rename file'), findsOneWidget);
      await tester.enterText(dialogField(), ' Invoice.pdf ');
      await tester.tap(dialogButton('Rename'));
      await tester.pumpAndSettle();

      expect(repository.renamed, [('f1', 'Invoice.pdf')]);
      expect(find.text('Invoice.pdf'), findsOneWidget);
      expect(find.text('Contract.pdf'), findsNothing);
    });

    testWidgets('a file starts with its name selected up to the extension', (
      tester,
    ) async {
      await openRename(tester, 'Contract.pdf');

      final field = tester.widget<TextField>(dialogField());
      expect(field.controller!.text, 'Contract.pdf');
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 8),
      );
    });

    testWidgets('a folder starts with its whole name selected', (tester) async {
      final repository = await openRename(tester, 'Documents');

      expect(find.text('Rename folder'), findsOneWidget);
      final field = tester.widget<TextField>(dialogField());
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 9),
      );

      await tester.enterText(dialogField(), 'Papers');
      await tester.tap(dialogButton('Rename'));
      await tester.pumpAndSettle();
      expect(repository.renamed, [('d1', 'Papers')]);
      expect(find.text('Papers'), findsOneWidget);
    });

    testWidgets('the same name or Cancel sends nothing', (tester) async {
      final repository = await openRename(tester, 'Contract.pdf');

      await tester.tap(dialogButton('Rename'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More options for Contract.pdf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename…'));
      await tester.pumpAndSettle();
      await tester.enterText(dialogField(), 'Other.pdf');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(repository.renamed, isEmpty);
      expect(find.text('Contract.pdf'), findsOneWidget);
    });

    testWidgets('an empty name is refused in the dialog', (tester) async {
      final repository = await openRename(tester, 'Contract.pdf');

      await tester.enterText(dialogField(), '   ');
      await tester.tap(dialogButton('Rename'));
      await tester.pump();

      expect(find.text('Enter a name.'), findsOneWidget);
      expect(repository.renamed, isEmpty);
    });

    testWidgets('a backend error is shown and the name stays', (tester) async {
      final repository = await openRename(tester, 'Contract.pdf');
      repository.renameFailsWith = const FilesApiException(
        'Name is too strange.',
      );

      await tester.enterText(dialogField(), 'Invoice.pdf');
      await tester.tap(dialogButton('Rename'));
      await tester.pumpAndSettle();

      expect(find.text('Name is too strange.'), findsOneWidget);
      expect(find.text('Contract.pdf'), findsOneWidget);
      expect(repository.listed, [null]);
    });

    testWidgets('an item that is gone says so and the list reloads', (
      tester,
    ) async {
      final repository = await openRename(tester, 'Contract.pdf');
      repository.renameFailsWith = const FilesApiException(
        'Resource was not found',
        code: 'RESOURCE_NOT_FOUND',
      );

      await tester.enterText(dialogField(), 'Invoice.pdf');
      await tester.tap(dialogButton('Rename'));
      await tester.pumpAndSettle();

      expect(find.text('This item no longer exists.'), findsOneWidget);
      expect(repository.listed, [null, null]);
    });

    testWidgets('a sample item without an id says Coming soon', (tester) async {
      final repository = await pumpApp(tester, {
        null: [FileItem.file(name: 'Sample.txt', details: '1 B')],
      });
      await tester.tap(find.byTooltip('More options for Sample.txt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename…'));
      await tester.pump();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('Coming soon'), findsOneWidget);
      expect(repository.renamed, isEmpty);
    });
  });
}
