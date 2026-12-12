import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/auth/application/access_token.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/registration_flow.dart';
import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';
import 'package:om_cryfio/features/auth/data/registration_crypto_service.dart';
import 'package:om_cryfio/features/keys/application/identity_providers.dart';
import 'package:om_cryfio/features/keys/data/key_backup_store.dart';
import 'package:om_cryfio/features/keys/presentation/unlock_dialog.dart';

final class MemoryKeyBackupStore implements KeyBackupStore {
  final saved = <String, StoredKeyBackup>{};

  @override
  Future<void> save({
    required String accountId,
    required StoredKeyBackup keyBackup,
  }) async => saved[accountId] = keyBackup;

  @override
  Future<StoredKeyBackup?> load(String accountId) async => saved[accountId];
}

/// A signed-in or signed-out switch the tests can flip.
final class _Gate extends Notifier<AuthGate> {
  @override
  AuthGate build() => AuthGate.signedIn;
  void set(AuthGate gate) => state = gate;
}

final _gateProvider = NotifierProvider<_Gate, AuthGate>(_Gate.new);

String _token(Map<String, dynamic> claims) {
  String part(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part(claims)}.signature';
}

void main() {
  const account = '2d4a131c-fb62-4ed0-860c-2614d867609f';
  const email = 'someone@example.com';
  const password = 'a test password for the demo';

  group('accountIdFromAccessToken', () {
    test('reads the sub claim', () {
      expect(accountIdFromAccessToken(_token({'sub': account})), account);
    });

    test('gives null for anything that is not such a token', () {
      expect(accountIdFromAccessToken(''), isNull);
      expect(accountIdFromAccessToken('a.b'), isNull);
      expect(accountIdFromAccessToken('a.!!!.c'), isNull);
      expect(accountIdFromAccessToken(_token({'name': 'x'})), isNull);
      expect(accountIdFromAccessToken(_token({'sub': 5})), isNull);
      expect(accountIdFromAccessToken(_token({'sub': ''})), isNull);
    });
  });

  // One real key backup for all the tests below: making it runs Argon2.
  late Map<String, dynamic> payload;
  late StoredKeyBackup backup;

  setUpAll(() async {
    payload = await RegistrationCryptoService().createRegistrationPayload(
      email: email,
      password: password,
      accountId: account,
    );
    backup = StoredKeyBackup(
      publicKey: (payload['encryptionIdentity'] as Map)['publicKey'] as String,
      backup: Map<String, dynamic>.from(payload['privateKeyBackup'] as Map),
    );
  });

  ProviderContainer containerFor(
    MemoryKeyBackupStore store, {
    String? signedInAs = account,
  }) {
    final container = ProviderContainer(
      overrides: [
        keyBackupStoreProvider.overrideWithValue(store),
        accountIdSourceProvider.overrideWithValue(() => signedInAs),
        authGateProvider.overrideWith((ref) => ref.watch(_gateProvider)),
      ],
    );
    addTearDown(container.dispose);
    // Keep it alive, as the app does.
    container.listen(identityProvider, (_, _) {});
    return container;
  }

  group('the identity key', () {
    test('starts locked, and has a backup only if one was saved', () async {
      final store = MemoryKeyBackupStore();
      final container = containerFor(store);

      expect(container.read(identityProvider), isA<IdentityLocked>());
      expect(
        await container.read(identityProvider.notifier).hasBackup(),
        isFalse,
      );

      store.saved[account] = backup;
      expect(
        await container.read(identityProvider.notifier).hasBackup(),
        isTrue,
      );
    });

    test('opens with the right password, in memory', () async {
      final store = MemoryKeyBackupStore()..saved[account] = backup;
      final container = containerFor(store);

      final state = await container
          .read(identityProvider.notifier)
          .unlockWithPassword(password);

      expect(state, isA<IdentityUnlocked>());
      final unlocked = state as IdentityUnlocked;
      expect(unlocked.accountId, account);
      expect(base64UrlEncode(unlocked.identity.publicKey), backup.publicKey);
      expect(container.read(identityProvider), same(state));
    });

    test('a wrong password fails and leaves it closed', () async {
      final store = MemoryKeyBackupStore()..saved[account] = backup;
      final container = containerFor(store);

      final state = await container
          .read(identityProvider.notifier)
          .unlockWithPassword('not the password');

      expect(state, isA<IdentityUnlockFailed>());
      expect((state as IdentityUnlockFailed).message, contains('not right'));
    });

    test('with no backup on this phone it is unavailable', () async {
      final container = containerFor(MemoryKeyBackupStore());

      final state = await container
          .read(identityProvider.notifier)
          .unlockWithPassword(password);

      expect(state, isA<IdentityUnavailable>());
    });

    test('a damaged backup is reported, not crashed on', () async {
      final store = MemoryKeyBackupStore()
        ..saved[account] = StoredKeyBackup(
          publicKey: backup.publicKey,
          backup: {'version': 1},
        );
      final container = containerFor(store);

      final state = await container
          .read(identityProvider.notifier)
          .unlockWithPassword(password);

      expect(state, isA<IdentityUnlockFailed>());
    });

    test('nobody signed in cannot unlock', () async {
      final store = MemoryKeyBackupStore()..saved[account] = backup;
      final container = containerFor(store, signedInAs: null);

      final state = await container
          .read(identityProvider.notifier)
          .unlockWithPassword(password);

      expect(state, isA<IdentityUnlockFailed>());
    });

    test('locking wipes the key and closes it', () async {
      final store = MemoryKeyBackupStore()..saved[account] = backup;
      final container = containerFor(store);
      final notifier = container.read(identityProvider.notifier);
      final unlocked =
          await notifier.unlockWithPassword(password) as IdentityUnlocked;
      final privateKey = unlocked.identity.privateKey;
      expect(privateKey.any((b) => b != 0), isTrue);

      notifier.lock();

      expect(container.read(identityProvider), isA<IdentityLocked>());
      expect(privateKey.every((b) => b == 0), isTrue);
    });

    test('signing out locks it and wipes the key', () async {
      final store = MemoryKeyBackupStore()..saved[account] = backup;
      final container = containerFor(store);
      final unlocked =
          await container
                  .read(identityProvider.notifier)
                  .unlockWithPassword(password)
              as IdentityUnlocked;
      final privateKey = unlocked.identity.privateKey;

      container.read(_gateProvider.notifier).set(AuthGate.signedOut);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(identityProvider), isA<IdentityLocked>());
      expect(privateKey.every((b) => b == 0), isTrue);
    });

    test('asking again while it is open does not run Argon2 again', () async {
      final store = MemoryKeyBackupStore()..saved[account] = backup;
      final container = containerFor(store);
      final notifier = container.read(identityProvider.notifier);
      final first = await notifier.unlockWithPassword(password);

      final second = await notifier.unlockWithPassword('anything');

      expect(second, same(first));
    });
  });

  group('registering keeps the backup on the phone', () {
    // A server that accepts the key material and answers like the real one.
    Dio fakeServer() {
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = _Adapter((options) {
        expect(options.path, '/api/v1/registrations/encryption-material');
        return {
          'success': true,
          'data': {
            'accountId': account,
            'status': 'ACTIVE',
            'activatedAt': '2026-12-01T10:00:00Z',
          },
        };
      });
      return dio;
    }

    test('after the upload, the backup and public key are saved', () async {
      final store = MemoryKeyBackupStore();
      final flow = RegistrationFlow(
        RegistrationApi(fakeServer()),
        backupStore: store,
      );

      final completed = await flow.completeRegistration(
        verified: const VerifiedRegistration(
          accountId: account,
          email: email,
          status: 'EMAIL_VERIFIED',
          registrationToken: 'token',
        ),
        password: password,
      );

      expect(completed.status, 'ACTIVE');
      final saved = store.saved[account]!;
      expect(base64Url.decode(base64Url.normalize(saved.publicKey)).length, 32);
      expect(saved.backup['version'], 1);
      // What is saved is the encrypted backup, never a plain private key.
      expect(jsonEncode(saved.backup), isNot(contains('"privateKey"')));
    });

    test('a failing store does not fail the registration', () async {
      final flow = RegistrationFlow(
        RegistrationApi(fakeServer()),
        backupStore: _BrokenStore(),
      );

      final completed = await flow.completeRegistration(
        verified: const VerifiedRegistration(
          accountId: account,
          email: email,
          status: 'EMAIL_VERIFIED',
          registrationToken: 'token',
        ),
        password: password,
      );

      expect(completed.status, 'ACTIVE');
    });
  });

  group('the unlock prompt', () {
    Future<void> pumpHost(
      WidgetTester tester,
      MemoryKeyBackupStore store,
      void Function(IdentityUnlocked?) onResult,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            keyBackupStoreProvider.overrideWithValue(store),
            accountIdSourceProvider.overrideWithValue(() => account),
            authGateProvider.overrideWithValue(AuthGate.signedIn),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async =>
                        onResult(await ensureUnlocked(context, ref)),
                    child: const Text('Go'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('no key on this phone: it explains and gives nothing', (
      tester,
    ) async {
      IdentityUnlocked? result;
      var called = false;
      await pumpHost(tester, MemoryKeyBackupStore(), (r) {
        called = true;
        result = r;
      });

      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(find.text('No key on this phone'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(called, isTrue);
      expect(result, isNull);
    });

    testWidgets('cancel gives nothing', (tester) async {
      IdentityUnlocked? result;
      var called = false;
      await pumpHost(tester, MemoryKeyBackupStore()..saved[account] = backup, (
        r,
      ) {
        called = true;
        result = r;
      });

      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(find.text('Unlock your files'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(called, isTrue);
      expect(result, isNull);
    });

    testWidgets('an empty password is refused in the dialog', (tester) async {
      await pumpHost(
        tester,
        MemoryKeyBackupStore()..saved[account] = backup,
        (_) {},
      );

      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unlock'));
      await tester.pump();

      expect(find.text('Enter your password.'), findsOneWidget);
    });
  });
}

/// A Dio adapter that answers every request from [respond].
final class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);

  final Map<String, dynamic> Function(RequestOptions options) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = jsonEncode(respond(options));
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _BrokenStore implements KeyBackupStore {
  @override
  Future<void> save({
    required String accountId,
    required StoredKeyBackup keyBackup,
  }) => throw StateError('storage is unavailable');

  @override
  Future<StoredKeyBackup?> load(String accountId) async => null;
}
