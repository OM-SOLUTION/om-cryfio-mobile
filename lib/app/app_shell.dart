import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:om_cryfio/features/files/presentation/transfer_banner.dart';
import 'package:om_cryfio/features/notifications/application/notifications_providers.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/app_toast.dart';
import 'package:om_cryfio/ui/widgets/expanding_nav_bar.dart';
import 'package:om_cryfio/ui/widgets/fab_menu.dart';

/// The logged-in frame: the active tab above a bottom navigation bar.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // What still needs the user, as a badge on the Notifications tab.
    final unread = ref.watch(unreadNotificationCountProvider);
    // How an upload or download ended is a toast, wherever the user is.
    announceTransferResults(ref);

    // Toasts rest above the bar and above the Add button over it.
    return ToastInset(
      inset: ExpandingNavBar.height + FabMenu.buttonSize + AppSpacing.md,
      child: Scaffold(
        // The screens run under the bar, which fades into them; each keeps
        // the bottom padding it is given (the bar's height) at the end of its
        // content, and a button that floats at the bottom sits above it.
        extendBody: true,
        body: navigationShell,
        // Only the open tab shows its name; the others are icons.
        bottomNavigationBar: ExpandingNavBar(
          selectedIndex: navigationShell.currentIndex,
          // Tapping the active tab returns it to its first screen.
          onSelected: (index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          items: [
            const NavBarItem(
              icon: Icons.folder_outlined,
              selectedIcon: Icons.folder,
              label: 'Files',
            ),
            const NavBarItem(
              icon: Icons.people_outline,
              selectedIcon: Icons.people,
              label: 'Shared',
            ),
            NavBarItem(
              icon: Icons.notifications_outlined,
              selectedIcon: Icons.notifications,
              label: 'Notifications',
              badgeCount: unread,
            ),
            const NavBarItem(
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings,
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
