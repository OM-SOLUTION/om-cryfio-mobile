import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/account_deletion/application/account_deletion.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "January 15, 2027".
String formatDeletionDate(DateTime date) =>
    '${_months[date.month - 1]} ${date.day}, ${date.year}';

/// Tells the user, on the welcome and login screens, that the account they just
/// deleted on this phone is scheduled for deletion and that logging in before
/// then cancels it. Nothing (no space either) when there is no such notice.
class DeletionNoticeBanner extends ConsumerWidget {
  const DeletionNoticeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deleteAt = ref.watch(accountDeletionNoticeProvider);
    if (deleteAt == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: StatusBanner(
        kind: StatusKind.warning,
        title: 'Account scheduled for deletion',
        message:
            'Your account will be deleted on ${formatDeletionDate(deleteAt)}. '
            'Log in before then to cancel.',
        onDismiss: () =>
            ref.read(accountDeletionNoticeProvider.notifier).dismiss(),
      ),
    );
  }
}
