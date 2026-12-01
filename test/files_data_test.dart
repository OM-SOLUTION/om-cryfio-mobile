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
      await tester.tap(find.text('Add'));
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
}
