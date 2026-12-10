import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';
import 'package:om_cryfio/ui/widgets/file_activity_text.dart';
import 'package:om_cryfio/ui/widgets/file_grid_tile.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';

void main() {
  // The scrolling text never stops, which would keep the screen from settling.
  setUpAll(() => MarqueeText.enabled = false);

  Future<void> pumpTile(
    WidgetTester tester,
    FileGridTile tile, {
    double width = 328,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(width: width, child: tile),
          ),
        ),
      ),
    );
  }

  testWidgets('a folder is a card with its icon, name and count', (
    tester,
  ) async {
    await pumpTile(
      tester,
      const FileGridTile(
        name: 'Documents',
        kind: FileKind.folder,
        details: '12 files',
      ),
      // A phone's card: a narrower picture is too short to hold an icon.
      width: 328,
    );

    expect(find.byIcon(FileKind.folder.icon), findsOneWidget);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('12 files'), findsOneWidget);
    expect(find.byType(Card), findsOneWidget);
  });

  testWidgets('a folder card and a file card have the same padding', (
    tester,
  ) async {
    Rect pictureIn(WidgetTester tester) => tester.getRect(
      find.descendant(
        of: find.byType(Card),
        matching: find.byType(AspectRatio),
      ),
    );

    await pumpTile(
      tester,
      const FileGridTile(name: 'Documents', kind: FileKind.folder),
    );
    final folderCard = tester.getRect(find.byType(Card));
    final folderPicture = pictureIn(tester);

    await pumpTile(
      tester,
      const FileGridTile(name: 'a.pdf', kind: FileKind.pdf),
    );
    final filePicture = pictureIn(tester);
    final fileCard = tester.getRect(find.byType(Card));

    for (final (card, picture) in [
      (folderCard, folderPicture),
      (fileCard, filePicture),
    ]) {
      expect(picture.left - card.left, FileGridTile.inset);
      expect(card.right - picture.right, FileGridTile.inset);
      expect(picture.top - card.top, FileGridTile.inset);
    }
    expect(folderPicture.size, filePicture.size);
  });

  testWidgets('a file is a card with its name below the icon', (tester) async {
    await pumpTile(
      tester,
      const FileGridTile(
        name: 'Contract.pdf',
        kind: FileKind.pdf,
        details: '1.2 MB',
      ),
    );

    expect(find.byType(Card), findsOneWidget);
    expect(find.text('Contract.pdf'), findsOneWidget);
  });

  testWidgets('tapping a folder calls onTap', (tester) async {
    var taps = 0;
    await pumpTile(
      tester,
      FileGridTile(
        name: 'Documents',
        kind: FileKind.folder,
        details: '12 files',
        onTap: () => taps++,
      ),
    );

    await tester.tap(find.text('Documents'));

    expect(taps, 1);
  });

  testWidgets('a shared folder says who it is shared with', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpTile(
      tester,
      FileGridTile(
        name: 'Photos',
        kind: FileKind.folder,
        details: '48 files',
        collaborators: const [
          Collaborator('Amina Rahal'),
          Collaborator('Omar'),
        ],
        activity: FileActivity(
          FileActivityKind.shared,
          DateTime.now().subtract(const Duration(minutes: 1)),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel(
        RegExp(
          r'^Photos, 48 files, Shared, Today, \d\d:\d\d, '
          r'Shared with Amina Rahal, Omar$',
        ),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  group('the bottom line', () {
    final at = DateTime.now().subtract(const Duration(minutes: 1));

    FileGridTile pdf({
      List<Collaborator> people = const [],
      Widget? menu,
      FileActivity? activity,
    }) => FileGridTile(
      name: 'Contract.pdf',
      kind: FileKind.pdf,
      details: '1.2 MB',
      activity: activity ?? FileActivity(FileActivityKind.edited, at),
      collaborators: people,
      menu: menu,
    );

    testWidgets(
      'a file writes "size | action" under its name, on the picture',
      (tester) async {
        await pumpTile(tester, pdf());

        final picture = tester.getRect(find.byType(AspectRatio).first);
        final name = tester.getRect(find.text('Contract.pdf'));
        final subtitle = tester.getRect(find.text('1.2 MB | Edited'));

        expect(picture.contains(name.center), isTrue);
        expect(subtitle.top, greaterThanOrEqualTo(name.bottom - 1));
        expect(picture.contains(subtitle.center), isTrue);
        expect(find.byType(FileActivityText), findsNothing);
      },
    );

    testWidgets('there is the same room under that text as above the dotted '
        'line', (tester) async {
      await pumpTile(tester, pdf());

      final picture = tester.getRect(find.byType(AspectRatio).first);
      final subtitle = tester.getRect(find.text('1.2 MB | Edited'));
      final line = tester.getRect(find.byType(DottedDivider));

      expect(picture.bottom - subtitle.bottom, closeTo(FileGridTile.gap, 3));
      expect(line.top - picture.bottom, closeTo(FileGridTile.gap, 0.5));
    });

    testWidgets('under the picture: a dotted line, the people at the start '
        'and the date at the end', (tester) async {
      await pumpTile(tester, pdf(people: const [Collaborator('Amina Rahal')]));

      final picture = tester.getRect(find.byType(AspectRatio).first);
      final line = tester.getRect(find.byType(DottedDivider));
      final people = tester.getRect(find.byType(CollaboratorAvatars));
      final date = tester.getRect(find.text('Today'));
      final card = tester.getRect(find.byType(Card));

      expect(line.top, greaterThan(picture.bottom));
      expect(people.top, greaterThan(line.bottom));
      expect(date.top, greaterThan(line.bottom));
      expect(people.left, lessThan(card.center.dx));
      expect(date.right, greaterThan(card.center.dx));
      expect(find.byType(CollaboratorAvatars), findsOneWidget);
      // The owner first, and the circles overlap each other.
      final you = tester.getRect(find.text('Y'));
      final amina = tester.getRect(find.text('AR'));
      expect(you.left, lessThan(amina.left));
      expect(amina.left - you.left, lessThan(FileGridTile.avatarSize));
    });

    testWidgets('a file has the menu button at the end of its name', (
      tester,
    ) async {
      await pumpTile(tester, pdf(menu: const Icon(Icons.more_vert)));

      final name = tester.getRect(find.text('Contract.pdf'));
      final menu = tester.getRect(find.byIcon(Icons.more_vert));
      final card = tester.getRect(find.byType(Card));
      final picture = tester.getRect(find.byType(AspectRatio).first);

      expect(menu.left, greaterThanOrEqualTo(name.right));
      expect(picture.contains(menu.center), isTrue);
      expect(
        card.right - menu.right,
        lessThanOrEqualTo(FileGridTile.inset + 8),
      );
    });

    testWidgets('the picture is a wide rectangle', (tester) async {
      await pumpTile(tester, pdf());

      final picture = tester.getSize(find.byType(AspectRatio).first);
      expect(picture.width / picture.height, closeTo(2.4, 0.01));
    });

    testWidgets('the same room is above and under the dotted line', (
      tester,
    ) async {
      await pumpTile(tester, pdf());

      final picture = tester.getRect(find.byType(AspectRatio).first);
      final line = tester.getRect(find.byType(DottedDivider));
      final people = tester.getRect(find.byType(CollaboratorAvatars));

      expect(line.top - picture.bottom, closeTo(FileGridTile.gap, 0.5));
      expect(people.top - line.bottom, closeTo(FileGridTile.gap, 0.5));
    });

    for (final width in [160.0, 328.0, 800.0]) {
      testWidgets('the icon is small and exactly centered at ${width.toInt()} '
          'wide', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1000, 1000);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  height: 600,
                  child: const FileGridTile(
                    name: 'Report.xyz',
                    kind: FileKind.other,
                    details: '18 KB',
                  ),
                ),
              ),
            ),
          ),
        );

        final icon = tester.getRect(find.byIcon(FileKind.other.icon));
        final picture = tester.getRect(find.byType(AspectRatio).first);

        expect(icon.height, lessThanOrEqualTo(picture.height * 0.5));
        expect(icon.center.dx, closeTo(picture.center.dx, 1));
        expect(icon.center.dy, closeTo(picture.center.dy, 1));
      });
    }

    test('iconBox is always exactly in the middle', () {
      for (final height in [40.0, 130.0, 400.0]) {
        final (top, iconHeight) = FileGridTile.iconBox(height);
        expect(top + iconHeight / 2, closeTo(height / 2, 0.001));
        expect(iconHeight, lessThan(height * 0.5));
      }
    });

    testWidgets('a folder has the very same layout as a file', (tester) async {
      await pumpTile(
        tester,
        FileGridTile(
          name: 'Documents',
          kind: FileKind.folder,
          details: '12 files',
          activity: FileActivity(FileActivityKind.edited, at),
          collaborators: const [Collaborator('Amina Rahal')],
          menu: const Icon(Icons.more_vert),
        ),
      );

      final picture = tester.getRect(find.byType(AspectRatio).first);
      final name = tester.getRect(find.text('Documents'));
      final subtitle = tester.getRect(find.text('12 files | Edited'));
      final menu = tester.getRect(find.byIcon(Icons.more_vert));
      final line = tester.getRect(find.byType(DottedDivider));
      final people = tester.getRect(find.byType(CollaboratorAvatars));
      final date = tester.getRect(find.text('Today'));
      final card = tester.getRect(find.byType(Card));

      // The name, count and menu are on the picture; under it the dotted line,
      // the people at the start and the date at the end.
      for (final part in [name, subtitle, menu]) {
        expect(picture.contains(part.center), isTrue);
      }
      expect(subtitle.top, greaterThanOrEqualTo(name.bottom - 1));
      expect(line.top, greaterThan(picture.bottom));
      expect(people.top, greaterThan(line.bottom));
      expect(people.left, lessThan(card.center.dx));
      expect(date.right, greaterThan(card.center.dx));
      expect(find.byType(FileActivityText), findsNothing);
    });

    testWidgets('a file with nobody else shows just your picture', (
      tester,
    ) async {
      await pumpTile(
        tester,
        const FileGridTile(name: 'Notes.txt', kind: FileKind.document),
      );

      expect(find.text('Y'), findsOneWidget);
      expect(find.text('You'), findsNothing);
    });
  });
}
