import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';
import 'package:om_cryfio/features/settings/domain/account_profile.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/storage_size.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/coming_soon.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';

/// The signed-in user's profile: a large picture with the name, then the
/// details and the storage used. It shows placeholder data until the backend
/// has a profile endpoint (see [accountProfileProvider]).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(accountProfileProvider);
    final theme = Theme.of(context);
    void soon() => showComingSoon(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        // Room to scroll clear of the bottom bar, which the list runs under.
        padding: EdgeInsets.only(
          bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _Header(profile: profile),
          _Field(
            icon: Icons.badge_outlined,
            label: 'Name',
            value: profile.fullName,
            onEdit: soon,
          ),
          _Field(
            icon: Icons.alternate_email,
            label: 'Username',
            value: profile.username ?? 'Not set',
            muted: profile.username == null,
            onEdit: soon,
          ),
          _Field(
            icon: Icons.mail_outline,
            label: 'Email',
            value: profile.email,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Semantics(
              header: true,
              child: Text(
                'Storage',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
          StorageUsage(profile: profile),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.profile});

  final AccountProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      child: Column(
        children: [
          CollaboratorAvatars(
            collaborators: [Collaborator(profile.fullName)],
            size: 88,
            semanticLabel: profile.fullName,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            profile.fullName,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          if (profile.username != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '@${profile.username}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.icon,
    required this.label,
    required this.value,
    this.muted = false,
    this.onEdit,
  });

  final IconData icon;
  final String label;
  final String value;

  /// The value is a stand-in ("Not set"), drawn softer.
  final bool muted;

  /// Null for what cannot be changed here, like the email.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(
        value,
        style: TextStyle(color: muted ? scheme.onSurfaceVariant : null),
      ),
      trailing: onEdit == null ? null : const Icon(Icons.edit_outlined),
      onTap: onEdit,
    );
  }
}

/// "2.4 GB of 5 GB used" with a bar. Used by the profile and by Settings.
class StorageUsage extends StatelessWidget {
  const StorageUsage({super.key, required this.profile});

  final AccountProfile profile;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(
        '${formatStorageSize(profile.usedBytes)} of '
        '${formatStorageSize(profile.quotaBytes)} used',
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: LinearProgressIndicator(
          value: profile.usedFraction,
          semanticsLabel: 'Storage used',
        ),
      ),
    );
  }
}
