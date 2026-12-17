import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:om_cryfio/app/app_shell.dart';
import 'package:om_cryfio/app/dev_tools.dart';
import 'package:om_cryfio/features/account_deletion/presentation/delete_account_screen.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/presentation/login_screen.dart';
import 'package:om_cryfio/features/auth/presentation/register_screen.dart';
import 'package:om_cryfio/features/auth/presentation/session_status_screens.dart';
import 'package:om_cryfio/features/auth/presentation/welcome_screen.dart';
import 'package:om_cryfio/features/files/presentation/file_browser_screen.dart';
import 'package:om_cryfio/features/files/presentation/recycle_bin_screen.dart';
import 'package:om_cryfio/features/maintenance/application/maintenance_provider.dart';
import 'package:om_cryfio/features/maintenance/presentation/maintenance_screen.dart';
import 'package:om_cryfio/features/notifications/presentation/notifications_screen.dart';
import 'package:om_cryfio/features/settings/presentation/profile_screen.dart';
import 'package:om_cryfio/features/settings/presentation/sessions_screen.dart';
import 'package:om_cryfio/features/settings/presentation/settings_screen.dart';
import 'package:om_cryfio/features/sharing/presentation/shared_screen.dart';

abstract final class AppRoutes {
  static const files = '/files';
  static const recycleBin = '/files/recycle-bin';
  static const shared = '/shared';
  static const notifications = '/notifications';
  static const settings = '/settings';
  static const profile = '/settings/profile';
  static const sessions = '/settings/sessions';
  static const deleteAccount = '/settings/delete-account';
  static const welcome = '/welcome';
  static const login = '/login';
  static const register = '/register';
  static const starting = '/starting';
  static const unavailable = '/unavailable';
  static const maintenance = '/maintenance';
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
      const signedOutScreens = {
        AppRoutes.welcome,
        AppRoutes.login,
        AppRoutes.register,
      };
      return signedOutScreens.contains(location) ? null : AppRoutes.welcome;
    case AuthGate.signedIn:
      const authOnly = {
        AppRoutes.welcome,
        AppRoutes.login,
        AppRoutes.register,
        AppRoutes.starting,
        AppRoutes.unavailable,
        AppRoutes.maintenance,
      };
      return authOnly.contains(location) ? AppRoutes.files : null;
  }
}

/// The app starts on the Files tab. While the session is being restored or
/// when nobody is signed in, [authRedirect] sends the user elsewhere.
/// Maintenance comes first: while it is on, only its screen can be seen.
final routerProvider = Provider<GoRouter>((ref) {
  // Tells the router to run its redirect again when the session changes or
  // maintenance starts or ends.
  final redirectChanged = ValueNotifier(0);
  ref.listen(authGateProvider, (_, _) => redirectChanged.value++);
  ref.listen(
    maintenanceProvider.select((status) => status.active),
    (_, _) => redirectChanged.value++,
  );

  final router = GoRouter(
    initialLocation: AppRoutes.files,
    refreshListenable: redirectChanged,
    redirect: (context, state) {
      if (ref.read(maintenanceProvider).active) {
        return state.uri.path == AppRoutes.maintenance
            ? null
            : AppRoutes.maintenance;
      }
      return authRedirect(ref.read(authGateProvider), state.uri.path);
    },
    routes: [
      GoRoute(
        path: AppRoutes.maintenance,
        builder: (context, state) => const MaintenanceScreen(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => WelcomeScreen(
          onLogin: () => context.push(AppRoutes.login),
          onRegister: () => context.push(AppRoutes.register),
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => LoginScreen(
          initialEmail: state.extra as String?,
          onCreateAccount: () => context.pushReplacement(AppRoutes.register),
          onBack: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.welcome),
        ),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => RegisterScreen(
          onBackToLogin: () => context.pushReplacement(AppRoutes.login),
          onFinished: (email) =>
              context.pushReplacement(AppRoutes.login, extra: email),
          onBack: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.welcome),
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
                  // A folder, with the names of the way there passed along for the breadcrumb.
                  GoRoute(
                    path: 'folder/:id',
                    builder: (context, state) => FileBrowserScreen(
                      folderId: state.pathParameters['id'],
                      title: state.extra is List<String>
                          ? (state.extra! as List<String>).last
                          : 'Folder',
                      path: state.extra is List<String>
                          ? state.extra! as List<String>
                          : null,
                    ),
                  ),
                  GoRoute(
                    path: 'recycle-bin',
                    builder: (context, state) => const RecycleBinScreen(),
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
                  GoRoute(
                    path: 'sessions',
                    builder: (context, state) => const SessionsScreen(),
                  ),
                  GoRoute(
                    path: 'delete-account',
                    builder: (context, state) => const DeleteAccountScreen(),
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
    redirectChanged.dispose();
  });
  return router;
});
