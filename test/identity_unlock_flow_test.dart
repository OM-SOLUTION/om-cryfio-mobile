import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/keys/application/identity_providers.dart';
import 'package:om_cryfio/features/keys/data/key_backup_store.dart';
import 'package:om_cryfio/features/keys/presentation/unlock_dialog.dart';

const _account = '2d4a131c-fb62-4ed0-860c-2614d867609f';
const _backup = StoredKeyBackup(publicKey: 'AAAA', backup: {'version': 1});

/// A store with one backup, or one whose reads fail.
final class _Store implements KeyBackupStore {
  _Store({this.broken = false});
  final bool broken;

  @override
  Future<void> save({
    required String accountId,
    required StoredKeyBackup keyBackup,
  }) async {}

  @override
  Future<StoredKeyBackup?> load(String accountId) async {
    if (broken) throw StateError('Keystore entry is unreadable');
    return _backup;
  }
}

/// Opens "backups" without Argon2: each call waits for the test to finish it.
final class _ControlledOpener {
  final calls = <Completer<IdentityKeyPair>>[];

  Future<IdentityKeyPair> call(
    String password,
    String accountId,
    Map<String, dynamic> backup,
  ) {
    final completer = Completer<IdentityKeyPair>();
    calls.add(completer);
    return completer.future;
  }
}

void main() {
  late IdentityKeyPair identity;

  setUpAll(() async => identity = await IdentityCrypto().generateIdentity());

  List<Override> overrides(_ControlledOpener opener, {bool broken = false}) => [
    keyBackupStoreProvider.overrideWithValue(_Store(broken: broken)),
    accountIdSourceProvider.overrideWithValue(() => _account),
    authGateProvider.overrideWithValue(AuthGate.signedIn),
    keyBackupOpenerProvider.overrideWithValue(opener.call),
  ];

  ProviderContainer containerFor(
    _ControlledOpener opener, {
    bool broken = false,
  }) {
    final container = ProviderContainer(
      overrides: overrides(opener, broken: broken),
    );
    addTearDown(container.dispose);
    container.listen(identityProvider, (_, _) {});
    return container;
  }

  group('a second unlock while one is running', () {
    test('waits for the running one and gets its result', () async {
      final opener = _ControlledOpener();
      final container = containerFor(opener);
      final notifier = container.read(identityProvider.notifier);

      final first = notifier.unlockWithPassword('the password');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(identityProvider), isA<IdentityUnlocking>());
      expect(notifier.running, isNotNull);

      final second = notifier.unlockWithPassword('typed again');
      opener.calls.single.complete(identity);

      expect(await first, isA<IdentityUnlocked>());
      expect(await second, isA<IdentityUnlocked>());
      // Only one opening ran.
      expect(opener.calls, hasLength(1));
      expect(notifier.running, isNull);
    });
  });

  group('failures never escape', () {
    test(
      'an unreadable store fails with a message, not an exception',
      () async {
        final container = containerFor(_ControlledOpener(), broken: true);
        final notifier = container.read(identityProvider.notifier);

        final state = await notifier.unlockWithPassword('the password');

        expect(state, isA<IdentityUnlockFailed>());
        expect(
          (state as IdentityUnlockFailed).message,
          contains('could not be read'),
        );
        // Still asks for the password rather than claiming there is no key.
        expect(await notifier.hasBackup(), isTrue);
      },
    );

    test(
      'a wrong password and a damaged backup have their own messages',
      () async {
        final opener = _ControlledOpener();
        final container = containerFor(opener);
        final notifier = container.read(identityProvider.notifier);

        final wrong = notifier.unlockWithPassword('nope');
        await Future<void>.delayed(Duration.zero);
        opener.calls.last.completeError(
          const KeyBackupOpenException(wrongPassword: true),
        );
        expect(
          ((await wrong) as IdentityUnlockFailed).message,
          contains('not right'),
        );

        final damaged = notifier.unlockWithPassword('the password');
        await Future<void>.delayed(Duration.zero);
        opener.calls.last.completeError(
          const KeyBackupOpenException(wrongPassword: false),
        );
        expect(
          ((await damaged) as IdentityUnlockFailed).message,
          contains('damaged'),
        );

        final odd = notifier.unlockWithPassword('the password');
        await Future<void>.delayed(Duration.zero);
        opener.calls.last.completeError(StateError('anything else'));
        expect(await odd, isA<IdentityUnlockFailed>());
      },
    );
  });

  group('the unlock prompt', () {
    Future<WidgetRef> pumpHost(
      WidgetTester tester,
      _ControlledOpener opener,
      void Function(IdentityUnlocked?) onResult, {
      bool broken = false,
    }) async {
      late WidgetRef captured;
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(opener, broken: broken),
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                captured = ref;
                return Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () async =>
                          onResult(await ensureUnlocked(context, ref)),
                      child: const Text('Go'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      return captured;
    }

    testWidgets('right after login it waits for the running unlock, with no '
        'password prompt', (tester) async {
      final opener = _ControlledOpener();
      IdentityUnlocked? result;
      final ref = await pumpHost(tester, opener, (r) => result = r);

      // The unlock the login started.
      ref.read(identityProvider.notifier).unlockWithPassword('the password');
      await tester.pump();

      await tester.tap(find.text('Go'));
      await tester.pump();
      expect(find.text('Unlock your files'), findsNothing);

      opener.calls.single.complete(identity);
      await tester.pumpAndSettle();

      expect(find.text('Unlock your files'), findsNothing);
      expect(result, isA<IdentityUnlocked>());
    });

    testWidgets('if the running unlock fails, it asks for the password', (
      tester,
    ) async {
      final opener = _ControlledOpener();
      final ref = await pumpHost(tester, opener, (_) {});

      ref.read(identityProvider.notifier).unlockWithPassword('wrong');
      await tester.pump();
      await tester.tap(find.text('Go'));
      await tester.pump();
      opener.calls.single.completeError(
        const KeyBackupOpenException(wrongPassword: true),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unlock your files'), findsOneWidget);
    });

    testWidgets('a store that cannot be read shows a message and the dialog '
        'can still be closed', (tester) async {
      var finished = false;
      await pumpHost(
        tester,
        _ControlledOpener(),
        (_) => finished = true,
        broken: true,
      );

      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(find.text('Unlock your files'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'the password');
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(find.textContaining('could not be read'), findsOneWidget);
      final cancel = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Cancel'),
      );
      expect(cancel.onPressed, isNotNull);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(finished, isTrue);
      expect(find.text('Unlock your files'), findsNothing);
    });
  });
}
