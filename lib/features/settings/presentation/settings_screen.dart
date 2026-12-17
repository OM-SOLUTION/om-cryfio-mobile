import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:om_cryfio/app/dev_tools.dart';
import 'package:om_cryfio/app/router.dart';
import 'package:om_cryfio/features/auth/application/logout_flow_providers.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';
import 'package:om_cryfio/features/settings/presentation/profile_screen.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/coming_soon.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          'You will need your password to open your files again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // The router moves to the login screen once the session is signed out.
    await ref.read(logoutFlowProvider)();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void soon() => showComingSoon(context);
    // The rest of Settings (log out above all) works while the profile loads
    // or when it cannot be loaded.
    final loaded = ref.watch(accountProfileProvider);
    final profile = loaded.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          if (profile != null)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              leading: CollaboratorAvatars(
                collaborators: [Collaborator(profile.fullName)],
                size: 48,
                semanticLabel: profile.fullName,
              ),
              title: Text(profile.fullName),
              subtitle: Text(profile.email),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(AppRoutes.profile),
            )
          else if (loaded.hasError)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              leading: const Icon(Icons.cloud_off_outlined),
              title: const Text('Could not load your profile'),
              subtitle: const Text('Tap to try again'),
              onTap: () => ref.invalidate(accountProfileProvider),
            )
          else
            const ListTile(
              contentPadding: EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              leading: SizedBox.square(
                dimension: 48,
                child: Center(child: CircularProgressIndicator()),
              ),
              title: Text('Loading your profile…'),
            ),
          const _SectionHeader('Security'),
          _NavTile(
            icon: Icons.devices_outlined,
            title: 'Sessions',
            onTap: () => context.push(AppRoutes.sessions),
          ),
          _NavTile(
            icon: Icons.lock_outline,
            title: 'Password and recovery',
            onTap: soon,
          ),
          const _SectionHeader('Preferences'),
          _NavTile(
            icon: Icons.notifications_outlined,
            title: 'Notification preferences',
            onTap: soon,
          ),
          const _SectionHeader('Storage'),
          if (profile != null)
            StorageUsage(profile: profile)
          else if (loaded.isLoading)
            const ListTile(subtitle: LinearProgressIndicator()),
          _NavTile(
            icon: Icons.delete_outline,
            title: 'Recycle Bin',
            onTap: () => context.push(AppRoutes.recycleBin),
          ),
          const _SectionHeader('Account'),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Log out'),
            onTap: () => _confirmLogout(context, ref),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_forever_outlined,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(
              'Delete account',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            onTap: () => context.push(AppRoutes.deleteAccount),
          ),
          ...devSettingsTiles(context),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
