import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:om_cryfio/features/auth/application/logout_flow_providers.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/services/sessions_providers.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage_provider.dart';

const testEmail = String.fromEnvironment('CRYFIO_TEST_EMAIL');
const testPassword = String.fromEnvironment('CRYFIO_TEST_PASSWORD');

/// Observe the same session state provider the future UI will use.
void observeSession(ProviderContainer container) {
  container.listen(sessionStateProvider, (previous, next) {
    final state = next.value;

    if (state != null) {
      debugPrint('Session state: ${state.phase.name}');
    }
  }, fireImmediately: true);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real backend session lifecycle', (tester) async {
    final completed = await tester.runAsync(() async {
      expect(
        testEmail,
        isNotEmpty,
        reason: 'Provide CRYFIO_TEST_EMAIL when running the test.',
      );
      expect(
        testPassword,
        isNotEmpty,
        reason: 'Provide CRYFIO_TEST_PASSWORD when running the test.',
      );

      var container = ProviderContainer();

      try {
        // STEP 1: Start with clean local session storage.
        debugPrint('\nSTEP 1: Checking local session storage');

        final storage = container.read(tokenStorageProvider);

        expect(
          await storage.readRefreshToken(),
          isNull,
          reason: 'This test expects no existing saved session.',
        );
        expect(
          await storage.isRefreshPending(),
          isFalse,
          reason: 'A pending refresh marker already exists.',
        );

        observeSession(container);

        final initiallyRestored = await container.read(
          sessionRestoreProvider.future,
        );

        expect(initiallyRestored, isFalse);
        debugPrint('PASS: No saved session was found.');

        // STEP 2: Log in against the real backend.
        debugPrint('\nSTEP 2: Logging in');

        final session = container.read(sessionServiceProvider);

        await session.login(
          email: testEmail,
          password: testPassword,
          deviceName: 'Android emulator integration test',
        );

        expect(session.state.phase, SessionPhase.authenticated);
        expect(session.accessToken, isNotEmpty);
        expect(await storage.readRefreshToken(), isNotEmpty);

        debugPrint('PASS: Login succeeded and a refresh token was saved.');

        // STEP 3: Make an authenticated request.
        debugPrint('\nSTEP 3: Listing backend sessions');

        final sessions = await container
            .read(sessionApiProvider)
            .listSessions();

        expect(
          sessions.any((item) => item.isCurrent),
          isTrue,
          reason: 'The backend should identify the current session.',
        );

        debugPrint('PASS: Authenticated session request succeeded.');

        // STEP 4: Refresh the session explicitly.
        debugPrint('\nSTEP 4: Refreshing the session');

        final previousRefreshToken = await storage.readRefreshToken();

        await session.refreshSession();

        final refreshedToken = await storage.readRefreshToken();

        expect(session.state.phase, SessionPhase.authenticated);
        expect(session.accessToken, isNotEmpty);
        expect(refreshedToken, isNotEmpty);
        expect(await storage.isRefreshPending(), isFalse);

        debugPrint('PASS: Refresh succeeded and the token was saved.');
        debugPrint(
          'Refresh token changed: ${previousRefreshToken != refreshedToken}',
        );

        // STEP 5: Recreate the service and restore from Android storage.
        debugPrint('\nSTEP 5: Restoring with a new session service');

        container.dispose();
        container = ProviderContainer();

        observeSession(container);

        final restored = await container.read(sessionRestoreProvider.future);

        final restoredSession = container.read(sessionServiceProvider);

        expect(restored, isTrue);
        expect(restoredSession.state.phase, SessionPhase.authenticated);

        debugPrint('PASS: The saved session was restored.');

        // STEP 6: Log out against the backend and clear local storage.
        debugPrint('\nSTEP 6: Logging out');

        final logout = container.read(logoutFlowProvider);
        final result = await logout();

        expect(result.remoteAttempted, isTrue);
        expect(result.remoteRevoked, isTrue);
        expect(result.localTokenDeleted, isTrue);
        expect(result.markerCleared, isTrue);

        final restoredStorage = container.read(tokenStorageProvider);

        expect(await restoredStorage.readRefreshToken(), isNull);
        expect(await restoredStorage.isRefreshPending(), isFalse);
        expect(restoredSession.state.phase, SessionPhase.signedOut);

        debugPrint('PASS: Backend logout and local cleanup succeeded.');

        // STEP 7: A new service should find no saved session.
        debugPrint('\nSTEP 7: Checking the session after logout');

        container.dispose();
        container = ProviderContainer();

        observeSession(container);

        final restoredAfterLogout = await container.read(
          sessionRestoreProvider.future,
        );

        expect(restoredAfterLogout, isFalse);

        debugPrint('PASS: No session was restored after logout.');
        debugPrint('\nALL LIVE SESSION STEPS PASSED.');

        return true;
      } finally {
        container.dispose();
      }
    });

    expect(completed, isTrue);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
