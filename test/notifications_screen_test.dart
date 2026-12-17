import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/app/preview_content.dart';
import 'package:om_cryfio/features/notifications/application/notifications_providers.dart';
import 'package:om_cryfio/features/notifications/domain/app_notification.dart';
import 'package:om_cryfio/features/notifications/presentation/notification_card.dart';

import 'support/notification_fixtures.dart';

import 'package:om_cryfio/features/notifications/presentation/notifications_screen.dart';
import 'package:om_cryfio/features/sharing/presentation/invitation_card.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/card_action_buttons.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';

void main() {
  setUpAll(() => MarqueeText.enabled = false);

  final now = DateTime(2026, 11, 30, 12);
  const karim = Collaborator('Karim Benali');

  AppNotification note(
    NotificationKind kind, {
    String id = 'n',
    bool read = false,
    Collaborator? actor = karim,
    String? itemName = 'Budget.xlsx',
    String? detail,
    Duration ago = const Duration(hours: 1),
  }) => AppNotification(
    id: id,
    kind: kind,
    at: now.subtract(ago),
    read: read,
    actor: actor,
    itemName: itemName,
    detail: detail,
  );

  // The small dot beside the time of an unread notification.
  Finder unreadDots() => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Unread',
  );

  // A tall phone, so a whole feed of a few cards is built without scrolling.
  Future<ProviderContainer> pump(
    WidgetTester tester,
    List<AppNotification> items, {
    double width = 700,
    PreviewContent? preview,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 3000);
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        notificationsProvider.overrideWith(() => NotificationsNotifier(items)),
        previewContentProvider.overrideWithValue(preview),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: NotificationsScreen(now: now),
        ),
      ),
    );
    return container;
  }

  group('the sample feed', () {
    test('has an example of every event', () {
      final kinds = sampleNotifications(now).map((n) => n.kind).toSet();
      expect(kinds, NotificationKind.values.toSet());
    });

    test('every event has a title and a sentence', () {
      for (final n in sampleNotifications(now)) {
        expect(NotificationCard.verb(n.kind), isNotEmpty);
        if (n.kind != NotificationKind.invitation) {
          expect(NotificationCard.sentence(n), isNotEmpty);
        }
      }
    });

    test('is sorted newest first', () {
      final container = ProviderContainer(
        overrides: [
          notificationsProvider.overrideWith(
            () => NotificationsNotifier(sampleNotifications(now)),
          ),
        ],
      );
      addTearDown(container.dispose);
      final times = container
          .read(notificationsProvider)
          .map((n) => n.at)
          .toList();
      expect(times, [...times]..sort((a, b) => b.compareTo(a)));
    });
  });

  testWidgets('shows one example of every kind of event', (tester) async {
    await pump(tester, [
      note(NotificationKind.fileDeleted, id: '1'),
      note(NotificationKind.restoreRequested, id: '2'),
      note(NotificationKind.restoreApproved, id: '3'),
      note(NotificationKind.restoreRejected, id: '4'),
      note(NotificationKind.ownershipProposed, id: '5'),
      note(
        NotificationKind.newDeviceLogin,
        id: '6',
        actor: null,
        itemName: null,
      ),
      note(
        NotificationKind.passwordChanged,
        id: '7',
        actor: null,
        itemName: null,
      ),
      note(
        NotificationKind.quotaWarning,
        id: '8',
        actor: null,
        itemName: null,
        detail: '90%',
      ),
      note(NotificationKind.collaboratorDeleted, id: '9', itemName: null),
    ]);

    expect(find.text(' moved a file to the Recycle Bin'), findsOneWidget);
    expect(find.text(' asks to restore a file'), findsOneWidget);
    expect(find.text(' approved your request'), findsOneWidget);
    expect(find.text(' rejected your request'), findsOneWidget);
    expect(find.text(' wants to make you the owner'), findsOneWidget);
    expect(find.text('New login on your account'), findsOneWidget);
    expect(find.text('Your password was changed'), findsOneWidget);
    expect(find.text('Your storage is almost full'), findsOneWidget);
    expect(find.text(' deleted their account'), findsOneWidget);
    expect(find.textContaining('You used 90% of your storage'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an event about a file shows the file as a chip', (tester) async {
    await pump(tester, [note(NotificationKind.fileDeleted)]);

    expect(find.text('Budget.xlsx'), findsOneWidget);
    expect(find.byIcon(Icons.attach_file), findsOneWidget);
  });

  group('unread', () {
    testWidgets('an unread one has a dot and the tab count includes it', (
      tester,
    ) async {
      final container = await pump(tester, [
        note(NotificationKind.fileDeleted, id: 'a'),
        note(NotificationKind.restoreApproved, id: 'b', read: true),
      ]);

      expect(unreadDots(), findsOneWidget);
      expect(container.read(unreadNotificationCountProvider), 1);
    });

    testWidgets('tapping a card marks it as read', (tester) async {
      final container = await pump(tester, [
        note(NotificationKind.fileDeleted, id: 'a'),
      ]);

      await tester.tap(find.text('Karim Benali'));
      await tester.pump();

      expect(unreadDots(), findsNothing);
      expect(container.read(unreadNotificationCountProvider), 0);
    });

    testWidgets('"Mark all as read" clears them and then is disabled', (
      tester,
    ) async {
      final container = await pump(tester, [
        note(NotificationKind.fileDeleted, id: 'a'),
        note(NotificationKind.quotaWarning, id: 'b', actor: null),
      ]);

      await tester.tap(find.byTooltip('Mark all as read'));
      await tester.pump();

      expect(container.read(unreadNotificationCountProvider), 0);
      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.done_all),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('a request still counts until it is answered', (tester) async {
      final container = await pump(tester, [
        note(NotificationKind.restoreRequested, id: 'a', read: true),
      ]);

      expect(container.read(unreadNotificationCountProvider), 1);
    });
  });

  group('answering', () {
    testWidgets('a restore request is approved or rejected on its card', (
      tester,
    ) async {
      final container = await pump(tester, [
        note(NotificationKind.restoreRequested, id: 'a'),
      ]);

      expect(find.text('Reject'), findsOneWidget);
      await tester.tap(find.text('Approve'));
      await tester.pump();

      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      expect(container.read(unreadNotificationCountProvider), 0);
    });

    testWidgets('an ownership proposal is accepted or declined', (
      tester,
    ) async {
      await pump(tester, [note(NotificationKind.ownershipProposed, id: 'a')]);

      await tester.tap(find.text('Decline'));
      await tester.pump();

      expect(find.text('Declined'), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
    });

    testWidgets('events that ask nothing have no buttons', (tester) async {
      await pump(tester, [
        note(NotificationKind.fileDeleted, id: 'a'),
        note(NotificationKind.restoreApproved, id: 'b'),
      ]);

      expect(find.byType(CardActionButtons), findsNothing);
    });
  });

  group('invitations in the feed', () {
    testWidgets('are cards with their buttons and a badge count', (
      tester,
    ) async {
      final container = await pump(tester, sampleNotifications(now));

      expect(find.byType(InvitationCard), findsWidgets);
      expect(find.text('Q4 report.pdf'), findsOneWidget);
      expect(container.read(unreadNotificationCountProvider), greaterThan(0));
    });

    testWidgets('accepting shows that access is being prepared', (
      tester,
    ) async {
      await pump(tester, sampleNotifications(now));

      await tester.tap(find.text('Accept').first);
      await tester.pump();

      expect(find.text('Preparing access…'), findsOneWidget);
    });

    testWidgets('declining removes the invitation', (tester) async {
      final container = await pump(tester, sampleNotifications(now));
      final before = container.read(notificationsProvider).length;

      await tester.tap(find.text('Decline').first);
      await tester.pump();

      expect(container.read(notificationsProvider).length, before - 1);
    });
  });

  testWidgets('with nothing in the feed it says so', (tester) async {
    await pump(tester, const [], preview: const PreviewContent());

    expect(find.text('No notifications'), findsOneWidget);
  });

  testWidgets('with no backend and no example content it says coming soon', (
    tester,
  ) async {
    await pump(tester, const []);

    expect(find.text('Coming soon'), findsOneWidget);
    expect(find.text('No notifications'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // Nothing to mark.
    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.done_all),
    );
    expect(button.onPressed, isNull);
  });

  test('the feed is empty unless example content is given', () {
    final bare = ProviderContainer();
    addTearDown(bare.dispose);
    expect(bare.read(notificationsProvider), isEmpty);
    expect(bare.read(unreadNotificationCountProvider), 0);

    final preview = ProviderContainer(
      overrides: [
        previewContentProvider.overrideWithValue(
          PreviewContent(notifications: sampleNotifications),
        ),
      ],
    );
    addTearDown(preview.dispose);
    expect(preview.read(notificationsProvider), isNotEmpty);
  });

  testWidgets('a long name is cut and what they did stays visible', (
    tester,
  ) async {
    const long = 'Maximilian Alexander von Hohenzollern-Sigmaringen';
    await pump(tester, [
      note(NotificationKind.fileDeleted, actor: const Collaborator(long)),
    ]);

    final name = tester.widget<Text>(find.text(long));
    expect(name.maxLines, 1);
    expect(name.overflow, TextOverflow.ellipsis);
    final nameBox = tester.getRect(find.text(long));
    final verb = tester.getRect(find.text(' moved a file to the Recycle Bin'));
    expect(nameBox.right, lessThanOrEqualTo(verb.left));
    expect(tester.takeException(), isNull);
  });

  test('every block in the feed has the same corners as an invitation', () {
    expect(NotificationCard.cardRadius, InvitationCard.cardRadius);
    expect(
      NotificationCard.cardRadius,
      CardActionButtons.radius + 16,
      reason: 'outer radius = inner radius (the buttons) + the padding',
    );
  });
}
