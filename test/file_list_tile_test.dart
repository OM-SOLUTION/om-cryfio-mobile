import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/sharing/domain/sharing.dart';
import 'package:om_cryfio/features/sharing/presentation/role_chip.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';
import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget tile) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Align(alignment: Alignment.topCenter, child: tile),
        ),
      ),
    );
  }

  final yesterday = FileActivity(
    FileActivityKind.edited,
    DateTime.now().subtract(const Duration(days: 1)),
  );

  // The name is shortened in the middle when it does not fit (the test font is
  // wide), so find its text by the full name the widget was given.
  Finder nameText(String name) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is MiddleEllipsisText && w.text == name,
    ),
    matching: find.byType(Text),
  );

  Widget shared() => FileListTile(
    name: 'Contract.pdf',
    kind: FileKind.pdf,
    details: '1.2 MB',
    activity: yesterday,
    sharedBy: const Collaborator('Amina Rahal'),
    below: const RoleChip(ShareRole.editor),
    menu: IconButton(
      tooltip: 'More',
      onPressed: () {},
      icon: const Icon(Icons.more_vert),
    ),
  );

  testWidgets('the top has the name, the size and action, and the menu', (
    tester,
  ) async {
    await pump(tester, shared());

    final name = tester.getRect(nameText('Contract.pdf'));
    final info = tester.getRect(find.text('1.2 MB | Edited'));
    final menu = tester.getRect(find.byTooltip('More'));

    expect(info.top, greaterThanOrEqualTo(name.bottom));
    expect(info.left, name.left);
    // The menu is at the end of the top line, level with the name.
    expect(menu.left, greaterThan(name.right));
    expect(menu.center.dy, lessThan(info.bottom));
  });

  testWidgets('the chip starts the bottom line and the date ends it', (
    tester,
  ) async {
    await pump(tester, shared());

    final chip = tester.getRect(find.byType(RoleChip));
    final date = tester.getRect(find.text('Yesterday'));
    final info = tester.getRect(find.text('1.2 MB | Edited'));
    final card = tester.getRect(find.byType(Card));

    expect((chip.center.dy - date.center.dy).abs(), lessThan(1));
    expect(chip.top, greaterThan(info.bottom));
    expect(chip.left, lessThan(date.left));
    // The date ends where the card's padding does (the card has a 16 margin).
    expect(card.right - date.right, 16 + FileListTile.padding);
    // A dotted line between the two lines.
    final divider = tester.getRect(find.byType(DottedDivider));
    expect(divider.top, greaterThanOrEqualTo(info.bottom));
    expect(divider.bottom, lessThanOrEqualTo(chip.top));
  });

  testWidgets('the date never shows a clock time', (tester) async {
    await pump(tester, shared());

    expect(find.textContaining(RegExp(r'\d\d:\d\d')), findsNothing);
  });

  testWidgets('the screen reader still gets the full time', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, shared());

    // The short date is what is drawn; what is read out has the clock too.
    final node = tester.getSemantics(find.text('Yesterday'));
    expect(node.label, matches(RegExp(r'Yesterday, \d\d:\d\d')));
    semantics.dispose();
  });

  testWidgets('with no chip, the people start the bottom line', (tester) async {
    await pump(
      tester,
      FileListTile(
        name: 'Documents',
        kind: FileKind.folder,
        activity: yesterday,
        collaborators: const [Collaborator('Ana Bell')],
      ),
    );

    final people = tester.getRect(find.byType(CollaboratorAvatars));
    final date = tester.getRect(find.text('Yesterday'));

    expect(people.left, lessThan(date.left));
    expect((people.center.dy - date.center.dy).abs(), lessThan(1));
    expect(find.byType(CollaboratorAvatars), findsOneWidget);
  });

  testWidgets('a row with nothing for a bottom line has no divider', (
    tester,
  ) async {
    await pump(tester, const FileListTile(name: 'a.txt', kind: FileKind.other));

    expect(find.byType(DottedDivider), findsNothing);
  });

  testWidgets('the card radius is the chip radius plus the padding', (
    tester,
  ) async {
    await pump(tester, shared());

    final shape =
        tester.widget<Card>(find.byType(Card)).shape! as RoundedRectangleBorder;
    final radius = (shape.borderRadius as BorderRadius).topLeft.x;

    expect(radius, FileListTile.cardRadius);
    expect(radius, 12 + FileListTile.padding);
  });
}
