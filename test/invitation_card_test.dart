import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/sharing/domain/sharing.dart';
import 'package:om_cryfio/features/sharing/presentation/invitation_card.dart';
import 'package:om_cryfio/features/sharing/presentation/role_chip.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/attachment_chip.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';

void main() {
  final now = DateTime(2026, 11, 25, 12);
  const sender = Collaborator('Amina Rahal');

  Invitation invitation({
    int sentDaysAgo = 1,
    ShareRole? role,
    String? message,
    String itemName = 'Contract.pdf',
  }) => Invitation(
    from: sender,
    itemName: itemName,
    itemKind: FileKind.pdf,
    role: role ?? ShareRole.editor,
    sentAt: now.subtract(Duration(days: sentDaysAgo)),
    message: message,
  );

  Future<void> pump(
    WidgetTester tester,
    Invitation invitation, {
    InvitationState state = InvitationState.pending,
    // Tests draw text with a wide stand-in font, so the checks that need
    // things on one line use a wide screen.
    double width = 700,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              InvitationCard(
                invitation: invitation,
                now: now,
                state: state,
                onAccept: () {},
                onDecline: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }

  Finder file() => find.byType(AttachmentChip);

  group('timeLeftText', () {
    // Sent a day ago, so it lasts until 7 days after that.
    test('says the days left in few words', () {
      final sent = invitation(sentDaysAgo: 1);
      expect(sent.timeLeftText(now), '6 days left');
      expect(sent.timeLeftText(now.add(const Duration(days: 5))), 'Ends today');
      expect(sent.timeLeftText(now.add(const Duration(days: 6))), 'Expired');
    });

    test('is never longer than the "Expires in N days" it replaces', () {
      for (var day = 0; day < 10; day++) {
        final at = now.add(Duration(days: day));
        final inv = invitation(sentDaysAgo: 1);
        expect(
          inv.timeLeftText(at).length,
          lessThanOrEqualTo(inv.expiryText(at).length),
          reason: 'day $day',
        );
      }
    });
  });

  testWidgets('the sender is pictured on the left of the block', (
    tester,
  ) async {
    await pump(tester, invitation());

    final picture = tester.getRect(find.byType(CollaboratorAvatars));
    final block = tester.getRect(find.byType(Card));

    expect(picture.right, lessThan(block.left));
    expect(picture.top, block.top);
    expect(find.byType(CollaboratorAvatars), findsOneWidget);
  });

  testWidgets('the title and when it was sent share the first line', (
    tester,
  ) async {
    await pump(tester, invitation(sentDaysAgo: 2));

    final title = tester.getRect(find.text('Amina Rahal'));
    final sent = tester.getRect(find.text('2 days ago'));

    // Both are in one row that lines their text up on the baseline, although
    // their sizes differ (the title is 14, the date 12).
    final row = tester.widget<Row>(
      find
          .ancestor(of: find.text('2 days ago'), matching: find.byType(Row))
          .first,
    );
    expect(row.crossAxisAlignment, CrossAxisAlignment.baseline);
    expect(row.textBaseline, TextBaseline.alphabetic);
    expect(
      find.descendant(
        of: find
            .ancestor(of: find.text('2 days ago'), matching: find.byType(Row))
            .first,
        matching: find.text('Amina Rahal'),
      ),
      findsOneWidget,
    );
    expect(sent.left, greaterThan(title.left));
    expect(sent.right, tester.getRect(find.byType(Card)).right - 16);
    // The content is under both.
    expect(tester.getRect(file()).top, greaterThan(title.bottom));
  });

  testWidgets('a long sender name is cut with dots and "invited you" stays', (
    tester,
  ) async {
    const long = 'Maximilian Alexander von Hohenzollern-Sigmaringen';
    await pump(
      tester,
      Invitation(
        from: const Collaborator(long),
        itemName: 'Contract.pdf',
        itemKind: FileKind.pdf,
        role: ShareRole.editor,
        sentAt: now.subtract(const Duration(days: 3)),
      ),
      width: 520,
    );

    final name = tester.widget<Text>(find.text(long));
    expect(name.maxLines, 1);
    expect(name.overflow, TextOverflow.ellipsis);

    // The name is cut to make room: "invited you" is whole, after the name and
    // before the date, all inside the block.
    final nameBox = tester.getRect(find.text(long));
    final invited = tester.getRect(find.text(' invited you'));
    final sent = tester.getRect(find.text('3 days ago'));
    final card = tester.getRect(find.byType(Card));
    expect(nameBox.right, lessThanOrEqualTo(invited.left));
    expect(invited.right, lessThanOrEqualTo(sent.left));
    expect(sent.right, lessThanOrEqualTo(card.right - 16));
    expect(tester.takeException(), isNull);
  });

  group('the content', () {
    testWidgets('it reads "Shared [file] as [role]" on one line', (
      tester,
    ) async {
      await pump(tester, invitation());

      final shared = tester.getRect(find.text('Shared'));
      final fileBox = tester.getRect(file());
      final as = tester.getRect(find.text('as'));
      final role = tester.getRect(find.byType(RoleChip));

      // In that order, level, the same height for the two chips.
      expect(shared.right, lessThan(fileBox.left));
      expect(fileBox.right, lessThan(as.left));
      expect(as.right, lessThan(role.left));
      expect(role.top, fileBox.top);
      expect(role.height, fileBox.height);
      expect((as.center.dy - fileBox.center.dy).abs(), lessThan(1));
    });

    testWidgets('a message is a paragraph above the chips', (tester) async {
      await pump(
        tester,
        invitation(message: 'Here are the numbers, please check them.'),
      );

      final words = tester.getRect(
        find.text('Here are the numbers, please check them.'),
      );
      expect(words.bottom, lessThan(tester.getRect(file()).top));
      expect(words.left, tester.getRect(find.text('Shared')).left);
    });

    testWidgets('the file is a chip with a paperclip and no size', (
      tester,
    ) async {
      await pump(tester, invitation());

      expect(find.byIcon(Icons.attach_file), findsOneWidget);
      expect(
        find.descendant(of: file(), matching: find.text('Contract.pdf')),
        findsOneWidget,
      );
      expect(
        find.textContaining(RegExp(r'\d\s?(KB|MB|GB|B)'), findRichText: true),
        findsNothing,
      );
    });

    testWidgets('a short name makes a short chip', (tester) async {
      await pump(tester, invitation(), width: 520);

      final card = tester.getRect(find.byType(Card));
      expect(tester.getRect(file()).width, lessThan(card.width / 2));
    });

    testWidgets(
      'a long name takes all the room left and is cut in the middle',
      (tester) async {
        await pump(
          tester,
          invitation(
            itemName: 'A very long file name ' * 8,
            role: ShareRole.viewer,
          ),
          width: 520,
        );

        final text = tester.widget<Text>(
          find.descendant(of: file(), matching: find.byType(Text)),
        );
        // Cut in the middle, on one line, with the dots between its start and end.
        expect(text.maxLines, 1);
        expect(text.data, contains('…'));
        expect(text.data!.startsWith('A '), isTrue);
        expect(tester.takeException(), isNull);

        // The sentence fills the line up to the block's padding, and the role
        // chip is still whole at its end.
        final card = tester.getRect(find.byType(Card));
        final role = tester.getRect(find.byType(RoleChip));
        expect(role.right, closeTo(card.right - 16, 0.5));
        expect(tester.getRect(file()).right, lessThan(role.left));
        expect(tester.getRect(find.text('Shared')).left, card.left + 16);
      },
    );
  });

  testWidgets('everything keeps 16 of padding from the block', (tester) async {
    await pump(tester, invitation(message: 'Please have a look.'));

    final card = tester.getRect(find.byType(Card));
    for (final finder in [
      find.text('Amina Rahal'),
      find.text('Please have a look.'),
      find.text('Shared'),
      find.byIcon(Icons.schedule),
    ]) {
      expect(tester.getRect(finder).left - card.left, 16);
    }
    expect(card.bottom - tester.getRect(find.byType(FilledButton)).bottom, 16);
    expect(
      tester.getRect(find.text('Amina Rahal')).top - card.top,
      greaterThanOrEqualTo(16),
    );
  });

  testWidgets('the sections have room between them', (tester) async {
    await pump(tester, invitation(message: 'Please have a look.'));

    final title = tester.getRect(find.text('Amina Rahal'));
    final words = tester.getRect(find.text('Please have a look.'));
    final chips = tester.getRect(file());
    final line = tester.getRect(find.byType(DottedDivider));
    final bottom = tester.getRect(find.widgetWithText(FilledButton, 'Accept'));

    expect(words.top - title.bottom, greaterThanOrEqualTo(14));
    expect(chips.top - words.bottom, greaterThanOrEqualTo(12));
    // A dotted line separates the answer from the content, with room both
    // sides.
    expect(line.top - chips.bottom, greaterThanOrEqualTo(14));
    expect(bottom.top - line.bottom, greaterThanOrEqualTo(14));
  });

  testWidgets('the sent time is short, like the lists', (tester) async {
    await pump(tester, invitation(sentDaysAgo: 0));

    expect(find.text(formatActivityTime(now, now)), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d\d:\d\d')), findsNothing);
  });

  testWidgets('the time left is at the start and the buttons at the end', (
    tester,
  ) async {
    await pump(tester, invitation(sentDaysAgo: 1));

    final left = tester.getRect(find.text('6 days left'));
    final decline = tester.getRect(find.widgetWithText(TextButton, 'Decline'));
    final accept = tester.getRect(find.widgetWithText(FilledButton, 'Accept'));
    final chips = tester.getRect(file());

    // One line, under the content.
    expect(left.top, greaterThan(chips.bottom));
    expect((left.center.dy - accept.center.dy).abs(), lessThan(1));
    // Time left first, then Decline, then Accept at the very end.
    expect(left.right, lessThan(decline.left));
    expect(decline.right, lessThanOrEqualTo(accept.left));
    expect(accept.right, tester.getRect(find.byType(Card)).right - 16);
  });

  testWidgets('the buttons are smaller than the usual 48', (tester) async {
    await pump(tester, invitation());

    for (final button in [
      find.widgetWithText(TextButton, 'Decline'),
      find.widgetWithText(FilledButton, 'Accept'),
    ]) {
      expect(tester.getSize(button).height, 32);
    }
  });

  testWidgets('an expired invitation has the message and no buttons', (
    tester,
  ) async {
    await pump(tester, invitation(sentDaysAgo: 9));

    expect(find.text('Expired'), findsOneWidget);
    expect(find.textContaining('has expired'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Decline'), findsNothing);
  });

  testWidgets('an accepted one says access is being prepared', (tester) async {
    await pump(tester, invitation(), state: InvitationState.preparing);

    expect(find.text('Preparing access…'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
  });

  for (final width in [320.0, 360.0, 800.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('fits at ${width.toInt()} wide and ${scale}x text', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await pump(
          tester,
          Invitation(
            from: const Collaborator('A Very Long Sender Name Indeed'),
            itemName: 'A very long file name for the shared document.pdf',
            itemKind: FileKind.pdf,
            role: ShareRole.viewer,
            sentAt: now.subtract(const Duration(days: 40)),
            message:
                'A long message that goes on and on over several lines, '
                    'to see what the block does with the chips at the end. ' *
                3,
          ),
          width: width,
        );

        // An overflow would be reported as a test failure.
        expect(tester.takeException(), isNull);
      });
    }
  }
}
