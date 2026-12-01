import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:om_cryfio/app/app_shell.dart';
import 'package:om_cryfio/app/dev_tools.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/presentation/login_screen.dart';
import 'package:om_cryfio/features/auth/presentation/register_screen.dart';
import 'package:om_cryfio/features/auth/presentation/session_status_screens.dart';
import 'package:om_cryfio/features/files/presentation/file_browser_screen.dart';
import 'package:om_cryfio/features/notifications/presentation/notifications_screen.dart';
import 'package:om_cryfio/features/settings/presentation/profile_screen.dart';
import 'package:om_cryfio/features/settings/presentation/settings_screen.dart';
import 'package:om_cryfio/features/sharing/presentation/shared_screen.dart';

abstract final class AppRoutes {
  static const files = '/files';
  static const shared = '/shared';
  static const notifications = '/notifications';
  static const settings = '/settings';
  static const profile = '/settings/profile';
  static const login = '/login';
  static const register = '/register';
  static const starting = '/starting';
  static const unavailable = '/unavailable';
}

/// Where to send the user for the current [gate], or null to stay put.
///
/// Signed-out users can only see the login and registration screens, and
/// signed-in users never see the login, registration, startup or unavailable
/// screens.
@visibleForTesting
String? authRedirect(AuthGate gate, String location) {
  switch (gate) {
    case AuthGate.loading:
      return location == AppRoutes.starting ? null : AppRoutes.starting;
    case AuthGate.unavailable:
      return location == AppRoutes.unavailable ? null : AppRoutes.unavailable;
    case AuthGate.signedOut:
      const signedOutScreens = {AppRoutes.login, AppRoutes.register};
      return signedOutScreens.contains(location) ? null : AppRoutes.login;
    case AuthGate.signedIn:
      const authOnly = {
        AppRoutes.login,
        AppRoutes.register,
        AppRoutes.starting,
        AppRoutes.unavailable,
      };
      return authOnly.contains(location) ? AppRoutes.files : null;
  }
}

/// The app starts on the Files tab. While the session is being restored or
/// when nobody is signed in, [authRedirect] sends the user elsewhere.
final routerProvider = Provider<GoRouter>((ref) {
  // Tells the router to run its redirect again when the session changes.
  final sessionChanged = ValueNotifier<AuthGate>(ref.read(authGateProvider));
  ref.listen(authGateProvider, (_, gate) => sessionChanged.value = gate);

  final router = GoRouter(
    initialLocation: AppRoutes.files,
    refreshListenable: sessionChanged,
    redirect: (context, state) =>
        authRedirect(ref.read(authGateProvider), state.uri.path),
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => LoginScreen(
          initialEmail: state.extra as String?,
          onCreateAccount: () => context.go(AppRoutes.register),
        ),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => RegisterScreen(
          onBackToLogin: () => context.go(AppRoutes.login),
          onFinished: (email) => context.go(AppRoutes.login, extra: email),
        ),
      ),
      GoRoute(
        path: AppRoutes.starting,
        builder: (context, state) => const StartingScreen(),
      ),
      GoRoute(
        path: AppRoutes.unavailable,
        builder: (context, state) => const ServerUnavailableScreen(),
      ),
      // Each tab keeps its own navigation stack and scroll position.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.files,
                builder: (context, state) => const FileBrowserScreen(),
                routes: [
                  // A folder, with its name passed along for the app bar.
                  GoRoute(
                    path: 'folder/:id',
                    builder: (context, state) => FileBrowserScreen(
                      folderId: state.pathParameters['id'],
                      title: state.extra is String
                          ? state.extra! as String
                          : 'Folder',
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.shared,
                builder: (context, state) => const SharedScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.notifications,
                builder: (context, state) => const NotificationsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
                routes: [
                  GoRoute(
                    path: 'profile',
                    builder: (context, state) => const ProfileScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      ...devRoutes(),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    sessionChanged.dispose();
  });
  return router;
});
