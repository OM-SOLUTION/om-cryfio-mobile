import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/account_deletion/application/account_deletion.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/auth_links_row.dart';
import 'package:om_cryfio/ui/widgets/code_input.dart';
import 'package:om_cryfio/ui/widgets/dark_pill_button.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

/// Settings → Delete account. First it explains what deleting does (before
/// anything is sent), then it asks for the code emailed to the account. After
/// a confirmed deletion this phone signs out and the router leaves the screen.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _code = TextEditingController();
  late final ProviderContainer _container;
  Timer? _tick;

  /// The countdown last drawn, so the timer redraws only while it changes.
  int _shownSecondsLeft = 0;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    // Redraws the "Resend in 42s" countdown.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = ref.read(accountDeletionControllerProvider);
      final left = state.step == AccountDeletionStep.codeSent
          ? state.resendSecondsLeft(DateTime.now())
          : 0;
      if (left != _shownSecondsLeft) {
        _shownSecondsLeft = left;
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    // Leaving the screen starts over, so coming back shows the rules again.
    // Not during the build that removes this screen.
    final container = _container;
    scheduleMicrotask(() {
      try {
        container.read(accountDeletionControllerProvider.notifier).reset();
      } on StateError {
        // The whole app is closing and the providers are already gone.
      }
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accountDeletionControllerProvider);
    final controller = ref.read(accountDeletionControllerProvider.notifier);
    // The bottom bar floats over the list.
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(title: const Text('Delete account')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.lg + bottom,
        ),
        children: [
          if (state.error != null) ...[
            StatusBanner(message: state.error!, kind: StatusKind.error),
            const SizedBox(height: AppSpacing.md),
          ],
          switch (state.step) {
            AccountDeletionStep.start => _start(state, controller),
            AccountDeletionStep.codeSent => _codeSent(state, controller),
            AccountDeletionStep.scheduled => const _Scheduled(),
          },
        ],
      ),
    );
  }

  Widget _start(AccountDeletionState state, AccountDeletionController c) {
    final email = ref.watch(accountProfileProvider).value?.email;
    final days = AccountDeletionRules.gracePeriod.inDays;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Delete your account?', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Read this first. It starts a $days-day countdown.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _RulesCard(
          title: 'What happens',
          rules: [
            _Rule(
              Icons.schedule,
              'Your account will be deleted for good after $days days.',
            ),
            const _Rule(
              Icons.devices_outlined,
              'Every device is signed out right away, this phone included.',
            ),
            _Rule(
              Icons.undo,
              'Logging in again within those $days days cancels the '
              'deletion.',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _RulesCard(
          title: 'After $days days this is erased for good',
          danger: true,
          rules: const [
            _Rule(
              Icons.folder_outlined,
              'All your files and folders, the Recycle Bin included.',
            ),
            _Rule(Icons.key_outlined, 'Your encryption keys.'),
            _Rule(Icons.person_outline, 'Your profile and your sessions.'),
          ],
          footer:
              'Your files are encrypted with keys only you had, so nobody, '
              'OM-Cryfio included, can restore them. Download anything you '
              'want to keep first.',
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'To confirm, we email a ${AccountDeletionRules.codeLength}-digit '
          'code to ${email ?? 'your account email'}. It works for '
          '${AccountDeletionRules.codeValidFor.inMinutes} minutes.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.lg),
        DarkPillButton.destructive(
          label: 'Send the code',
          loadingLabel: 'Sending the code…',
          loading: state.busy,
          onPressed: c.sendCode,
        ),
      ],
    );
  }

  Widget _codeSent(AccountDeletionState state, AccountDeletionController c) {
    final theme = Theme.of(context);
    final left = state.resendSecondsLeft(DateTime.now());
    _shownSecondsLeft = left;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Enter the code', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text.rich(
          TextSpan(
            text: 'We sent a ${AccountDeletionRules.codeLength}-digit code to ',
            children: [
              TextSpan(
                text: state.email ?? 'your email',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(
                text:
                    '. It works for '
                    '${AccountDeletionRules.codeValidFor.inMinutes} minutes, '
                    'and ${AccountDeletionRules.maxCodeAttempts} wrong tries '
                    'need a new one.',
              ),
            ],
          ),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        CodeInput(
          controller: _code,
          length: AccountDeletionRules.codeLength,
          enabled: !state.busy,
          onSubmitted: (_) => c.confirm(_code.text),
        ),
        const SizedBox(height: AppSpacing.lg),
        DarkPillButton.destructive(
          label: 'Delete my account',
          loadingLabel: 'Deleting…',
          loading: state.busy,
          onPressed: () => c.confirm(_code.text),
        ),
        const SizedBox(height: AppSpacing.sm),
        AuthLinksRow(
          prompt: "Didn't get it?",
          action: left > 0 ? 'Resend in ${left}s' : 'Resend code',
          onAction: state.busy || left > 0
              ? null
              : () {
                  _code.clear();
                  c.sendCode();
                },
          alignment: WrapAlignment.center,
        ),
      ],
    );
  }
}

/// One line of a rules card: a small icon and the sentence.
class _Rule {
  const _Rule(this.icon, this.text);

  final IconData icon;
  final String text;
}

/// A soft card with a heading and a list of rules, like the other cards.
/// [danger] draws the heading and icons in the error color.
class _RulesCard extends StatelessWidget {
  const _RulesCard({
    required this.title,
    required this.rules,
    this.footer,
    this.danger = false,
  });

  final String title;
  final List<_Rule> rules;
  final String? footer;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = danger ? scheme.error : scheme.onSurfaceVariant;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: danger ? scheme.error : null,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.gap12),
            for (final (i, rule) in rules.indexed) ...[
              if (i > 0) const SizedBox(height: AppSpacing.gap10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(rule.icon, size: 20, color: accent),
                  ),
                  const SizedBox(width: AppSpacing.gap12),
                  Expanded(
                    child: Text(rule.text, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ],
            if (footer != null) ...[
              const SizedBox(height: AppSpacing.gap12),
              Text(
                footer!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shown for the moment between a confirmed deletion and the router leaving
/// the screen (this phone signs out).
class _Scheduled extends StatelessWidget {
  const _Scheduled();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Center(
        child: CircularProgressIndicator(semanticsLabel: 'Signing you out'),
      ),
    );
  }
}
