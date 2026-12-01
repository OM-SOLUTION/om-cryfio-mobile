import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/sharing/domain/sharing.dart';
import 'package:om_cryfio/features/sharing/presentation/invitation_card.dart';
import 'package:om_cryfio/features/sharing/presentation/role_chip.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/pill_text_field.dart';
import 'package:om_cryfio/ui/widgets/search_field.dart';
import 'package:om_cryfio/ui/widgets/attachment_chip.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/file_grid_tile.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';
import 'package:om_cryfio/ui/widgets/pill_surface.dart';
import 'package:om_cryfio/ui/widgets/view_mode_toggle.dart';

/// A rounded shape inside a rounded one: outer radius = inner radius + the gap
/// between them, so the gap looks even all the way round the corner.
void main() {
  group('view switch', () {
    Future<void> pumpToggle(WidgetTester tester, ViewMode mode) {
      return tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: ViewModeToggle(mode: mode, onChanged: (_) {}),
            ),
          ),
        ),
      );
    }

    for (final (mode, tooltip) in [
      (ViewMode.grid, 'Grid view'),
      (ViewMode.list, 'List view'),
    ]) {
      testWidgets('the chosen $tooltip chip has the same gap on every side', (
        tester,
      ) async {
        await pumpToggle(tester, mode);

        final bar = tester.getRect(find.byType(PillSurface));
        final chip = tester.getRect(find.byTooltip(tooltip));

        final top = chip.top - bar.top;
        final bottom = bar.bottom - chip.bottom;
        // The gap on the bar's end (right for grid, left for list).
        final end = mode == ViewMode.grid
            ? bar.right - chip.right
            : chip.left - bar.left;
        expect(top, bottom);
        expect(end, top, reason: 'the end gap matches the top and bottom gap');
      });

      testWidgets('the $tooltip chip radius is the bar radius minus the gap', (
        tester,
      ) async {
        await pumpToggle(tester, mode);

        final bar = tester.getRect(find.byType(PillSurface));
        final chip = tester.getRect(find.byTooltip(tooltip));
        final gap = chip.top - bar.top;

        final shape =
            tester
                    .widget<IconButton>(
                      find.byWidgetPredicate(
                        (w) => w is IconButton && w.tooltip == tooltip,
                      ),
                    )
                    .style!
                    .shape!
                    .resolve({})!
                as RoundedRectangleBorder;
        final radius = (shape.borderRadius as BorderRadius).topLeft.x;

        expect(PillSurface.radius, radius + gap);
      });
    }
  });

  testWidgets('a grid card has the picture radius plus its inset', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: SizedBox(
            width: 200,
            height: 400,
            child: FileGridTile(name: 'a.txt', kind: FileKind.document),
          ),
        ),
      ),
    );

    final shape =
        tester.widget<Card>(find.byType(Card)).shape! as RoundedRectangleBorder;
    final radius = (shape.borderRadius as BorderRadius).topLeft.x;

    expect(radius, FileGridTile.pictureRadius + FileGridTile.inset);
    expect(radius, FileGridTile.cardRadius);
  });

  group('search bar', () {
    testWidgets('the filter button has the same gap on every side', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(width: 320, child: SearchField(onFilter: () {})),
            ),
          ),
        ),
      );

      final bar = tester.getRect(find.byType(PillSurface));
      final button = tester.getRect(find.byTooltip('Filter'));

      expect(button.top - bar.top, PillSurface.innerGap);
      expect(bar.bottom - button.bottom, PillSurface.innerGap);
      expect(bar.right - button.right, PillSurface.innerGap);
      expect(
        PillSurface.radius,
        PillSurface.innerRadius + PillSurface.innerGap,
      );
    });
  });

  group('text field button', () {
    testWidgets('the trailing button has the same gap on every side', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 320,
                child: PillTextField(
                  label: 'Password',
                  icon: Icons.lock_outline,
                  trailing: PillTrailingButton(
                    tooltip: 'Show password',
                    icon: Icons.visibility_outlined,
                    onPressed: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final bar = tester.getRect(find.byType(TextField));
      final button = tester.getRect(find.byTooltip('Show password'));

      expect(bar.height, PillTextField.height);
      expect(button.top - bar.top, PillTrailingButton.gap);
      expect(bar.bottom - button.bottom, PillTrailingButton.gap);
      expect(bar.right - button.right, PillTrailingButton.gap);
      expect(
        PillTextField.radius,
        PillTrailingButton.size / 2 + PillTrailingButton.gap,
      );
    });
  });

  group('invitation card', () {
    testWidgets('its radius is the Accept button radius plus the padding', (
      tester,
    ) async {
      final now = DateTime(2026, 11, 25);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            // A list, as in the app, so the card is only as tall as it needs.
            body: ListView(
              children: [
                Center(
                  child: SizedBox(
                    // Wide, so Decline and Accept share a line even in the test
                    // font, which is wider than a real one.
                    width: 700,
                    child: InvitationCard(
                      now: now,
                      invitation: Invitation(
                        from: const Collaborator('Amina Rahal'),
                        itemName: 'Contract.pdf',
                        itemKind: FileKind.pdf,
                        role: ShareRole.editor,
                        sentAt: now,
                      ),
                      onAccept: () {},
                      onDecline: () {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final shape =
          tester.widget<Card>(find.byType(Card)).shape!
              as RoundedRectangleBorder;
      final radius = (shape.borderRadius as BorderRadius).topLeft.x;
      final accept = tester.getRect(
        find.widgetWithText(FilledButton, 'Accept'),
      );
      final card = tester.getRect(find.byType(Card));
      final avatar = tester.getRect(find.byType(CollaboratorAvatars));

      // The button is 32 high with a corner radius of 10, so the block's is
      // 10 + 16 = 26.
      final buttonShape =
          tester
                  .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Accept'),
                  )
                  .style!
                  .shape!
                  .resolve({})!
              as RoundedRectangleBorder;
      final buttonRadius = (buttonShape.borderRadius as BorderRadius).topLeft.x;
      expect(buttonRadius, 10);
      expect(radius, buttonRadius + 16);
      expect(radius, InvitationCard.cardRadius);
      // It sits 16 from the block's edge in the bottom right corner.
      expect(card.bottom - accept.bottom, 16);
      expect(card.right - accept.right, 16);
      // The sender's picture is beside the block, not inside it.
      expect(avatar.right, lessThan(card.left));
      expect(avatar.top, card.top);
    });
  });

  testWidgets('a file chip is as high as a role chip, so 24', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Row(
            children: [
              AttachmentChip(name: 'a.pdf'),
              RoleChip(ShareRole.viewer),
            ],
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(AttachmentChip)).height, 24);
    expect(tester.getSize(find.byType(RoleChip)).height, 24);
    expect(AttachmentChip.height, 24);
  });

  testWidgets('a role chip is 24 high, so its radius is 12', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: RoleChip(ShareRole.editor)),
      ),
    );

    expect(tester.getSize(find.byType(RoleChip)).height / 2, 12);
  });

  group('grid card', () {
    testWidgets('the people in the bottom corner follow the rule', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                // Exactly as tall as the grid would make it.
                width: 300,
                height:
                    2 * FileGridTile.inset +
                    (300 - 2 * FileGridTile.inset) /
                        FileGridTile.filePictureAspect +
                    FileGridTile.bottomBarHeight(TextScaler.noScaling),
                child: FileGridTile(
                  name: 'a.pdf',
                  kind: FileKind.pdf,
                  activity: FileActivity(
                    FileActivityKind.edited,
                    DateTime.now(),
                  ),
                  collaborators: const [Collaborator('Ana Bell')],
                ),
              ),
            ),
          ),
        ),
      );

      final card = tester.getRect(find.byType(Card));
      final people = tester.getRect(find.byType(CollaboratorAvatars));

      // The people are a circle across 26 (radius 13) in the card's bottom left
      // corner, with the same gap to both edges, so the card's radius is 13
      // plus that gap.
      expect(people.height / 2, FileGridTile.avatarSize / 2);
      final left = people.left - card.left;
      final bottom = card.bottom - people.bottom;
      expect(left, closeTo(bottom, 1.5));
      expect(
        FileGridTile.cardRadius,
        closeTo(FileGridTile.avatarSize / 2 + left, 1.5),
      );
      expect(
        FileGridTile.cardRadius,
        FileGridTile.pictureRadius + FileGridTile.inset,
      );
    });
  });

  group('space between things inside the bar', () {
    testWidgets('the filter button does not touch the line before it', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(width: 320, child: SearchField(onFilter: () {})),
            ),
          ),
        ),
      );

      final line = tester.getRect(find.byKey(SearchField.dividerKey));
      final button = tester.getRect(find.byTooltip('Filter'));

      expect(button.left - line.right, PillSurface.innerSpacing);
    });

    testWidgets('the two view buttons do not touch each other', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: ViewModeToggle(mode: ViewMode.list, onChanged: (_) {}),
            ),
          ),
        ),
      );

      final list = tester.getRect(find.byTooltip('List view'));
      final grid = tester.getRect(find.byTooltip('Grid view'));
      final bar = tester.getRect(find.byType(PillSurface));

      expect(grid.left - list.right, PillSurface.innerSpacing);
      // The outer gaps are still the even ones from the corner rule.
      expect(list.left - bar.left, PillSurface.innerGap);
      expect(bar.right - grid.right, PillSurface.innerGap);
    });
  });
}
