import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/ui/widgets/app_toast.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/auth/data/datasources/sessions_api.dart';
import 'package:om_cryfio/features/auth/data/services/sessions_providers.dart';
import 'package:om_cryfio/features/settings/application/active_sessions_provider.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';

/// The devices signed in to the account (Settings → Sessions), this one
/// first. Any other device can be signed out, one at a time or all together;
/// this one is signed out with Log out in Settings.
class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loaded = ref.watch(activeSessionsProvider);
    // The bottom bar floats over the list.
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(title: const Text('Sessions')),
      body: loaded.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load your sessions',
          message: error is ApiException
              ? error.message
              : 'Check your connection and try again.',
          action: FilledButton(
            onPressed: () => ref.invalidate(activeSessionsProvider),
            child: const Text('Try again'),
          ),
        ),
        data: (sessions) {
          final others = [
            for (final session in sessions)
              if (!session.isCurrent) session,
          ];
          final now = DateTime.now();

          return RefreshIndicator(
            onRefresh: () => ref.refresh(activeSessionsProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: AppSpacing.lg + bottom),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Text(
                    'The devices signed in to your account. Sign out any you '
                    'do not recognize.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                for (final session in sessions)
                  _SessionTile(session: session, now: now),
                if (others.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      'No other device is signed in.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                else if (others.length > 1)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign out all other devices'),
                      onPressed: () => _signOut(context, others),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// One signed-in device, drawn like a file row: a soft card with the device
/// icon on a small tile, the name and when it signed in, a dotted line, then
/// "This device" or when it was last active at the start and Sign out at the
/// end. Corner rule: the card's radius is the tile's (and the button's) radius
/// plus the card's padding.
class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, required this.now});

  final ActiveSession session;
  final DateTime now;

  static const _padding = FileListTile.padding;
  static const _innerRadius = 12.0;
  static const _tile = 44.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final created = DateTime.tryParse(session.createdAt ?? '')?.toLocal();
    final active = DateTime.tryParse(session.lastActivityAt ?? '')?.toLocal();
    final name = session.deviceName?.trim().isNotEmpty ?? false
        ? session.deviceName!.trim()
        : 'Unknown device';

    final start = session.isCurrent
        ? _ThisDeviceChip(color: scheme)
        : active == null
        ? null
        : Text('Active ${formatActivityTime(active, now)}', style: muted);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FileListTile.cardRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          _padding,
          _padding - 4,
          _padding,
          _padding - 2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: _tile,
                  height: _tile,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(_innerRadius),
                  ),
                  child: Icon(
                    session.isCurrent
                        ? Icons.smartphone
                        : Icons.devices_other_outlined,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (created != null)
                        Text(
                          'Signed in ${formatActivityTime(created, now)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (start != null || !session.isCurrent)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const DottedDivider(),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ?start,
                        if (!session.isCurrent)
                          TextButton(
                            onPressed: () => _signOut(context, [session]),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              textStyle: theme.textTheme.labelLarge?.copyWith(
                                fontSize: 13,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  _innerRadius,
                                ),
                              ),
                            ),
                            child: const Text('Sign out'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The small "This device" label, in the same shape as the role chips.
class _ThisDeviceChip extends StatelessWidget {
  const _ThisDeviceChip({required this.color});

  final ColorScheme color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color.secondaryContainer,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          'This device',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: color.onSecondaryContainer),
        ),
      ),
    );
  }
}

/// Asks first, then signs [sessions] out one by one and reloads the list.
Future<void> _signOut(
  BuildContext context,
  List<ActiveSession> sessions,
) async {
  final one = sessions.length == 1;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        one ? 'Sign out this device?' : 'Sign out all other devices?',
      ),
      content: Text(
        one
            ? '"${sessions.first.deviceName ?? 'Unknown device'}" will have to '
                  'log in again.'
            : 'Every device except this one will have to log in again.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final container = ProviderScope.containerOf(context, listen: false);
  final api = container.read(sessionApiProvider);
  String? failure;
  for (final session in sessions) {
    try {
      await api.revokeSession(session.sessionId);
    } on ApiException catch (error) {
      // Already gone is what was wanted.
      if (error.code != ApiErrorCode.notFound) failure ??= error.message;
    }
  }
  container.invalidate(activeSessionsProvider);
  final text =
      failure ?? (one ? 'Device signed out.' : 'Other devices signed out.');
  AppToast.show(
    text,
    kind: failure == null ? StatusKind.success : StatusKind.error,
  );
}
