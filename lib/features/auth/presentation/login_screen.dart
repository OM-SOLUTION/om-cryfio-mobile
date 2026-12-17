import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/account_deletion/presentation/deletion_notice_banner.dart';
import 'package:om_cryfio/features/auth/application/login_error_message.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/presentation/server_address_hint.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/auth_links_row.dart';
import 'package:om_cryfio/ui/widgets/auth_scaffold.dart';
import 'package:om_cryfio/ui/widgets/coming_soon.dart';
import 'package:om_cryfio/ui/widgets/dark_pill_button.dart';
import 'package:om_cryfio/ui/widgets/pill_text_field.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

/// Signs the user in. On success the session becomes authenticated and the
/// router moves to the app by itself, so this screen never navigates.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.initialEmail,
    this.onCreateAccount,
    this.onBack,
  });

  /// Filled in the email field, for example right after registration.
  final String? initialEmail;

  /// Opens the registration screens. Without it, there is no link to them.
  final VoidCallback? onCreateAccount;

  /// Goes back to the welcome page. Without it there is no back arrow.
  final VoidCallback? onBack;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  bool _hidePassword = true;
  bool _signingIn = false;
  String? _error;

  /// The last attempt got no answer from the server at all.
  bool _unreachable = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_signingIn || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _signingIn = true;
      _error = null;
      _unreachable = false;
    });
    // Let the spinner draw first: the password step is heavy on the CPU.
    await WidgetsBinding.instance.endOfFrame;

    final session = ref.read(sessionServiceProvider);
    try {
      await session.login(
        email: _email.text,
        password: _password.text,
        deviceName: 'OM-Cryfio ${defaultTargetPlatform.name}',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _signingIn = false;
        _error = loginErrorMessage(error);
        _unreachable = isServerUnreachable(error);
        _password.clear();
      });
    }
    // On success the router leaves this screen, so there is nothing to reset.
  }

  /// Why the user is here, when it was not their own choice.
  (String, StatusKind)? _notice(SessionState? state) {
    return switch (state?.issue) {
      SessionIssue.refreshRejected => (
        'Your session ended. Log in again.',
        StatusKind.warning,
      ),
      SessionIssue.refreshUncertain => (
        'We could not confirm your session. Log in again.',
        StatusKind.warning,
      ),
      SessionIssue.remoteLogoutUnconfirmed => (
        'You are logged out on this phone. The server could not be told, so '
            'check your sessions from another device.',
        StatusKind.info,
      ),
      SessionIssue.localLogoutIncomplete => (
        'Logging out did not finish cleanly on this phone. Log in again, then '
            'log out once more.',
        StatusKind.warning,
      ),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice(ref.watch(sessionStateProvider).value);

    return AuthScaffold(
      titleLead: 'Welcome',
      titleAccent: 'Back',
      subtitle: 'Log in to open your files.',
      onBack: _signingIn ? null : widget.onBack,
      topGap: 0.06,
      bottom: AuthLinksRow(
        prompt: "Don't have an account?",
        action: 'Sign up',
        onAction: _signingIn ? null : widget.onCreateAccount,
        alignment: WrapAlignment.center,
      ),
      children: [
        const DeletionNoticeBanner(),
        if (_error != null) ...[
          StatusBanner(message: _error!, kind: StatusKind.error),
          if (_unreachable) ...[
            const SizedBox(height: AppSpacing.sm),
            const ServerAddressHint(),
          ],
          const SizedBox(height: AppSpacing.md),
        ] else if (notice != null) ...[
          StatusBanner(message: notice.$1, kind: notice.$2),
          const SizedBox(height: AppSpacing.md),
        ],
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PillTextField(
                  label: 'Email',
                  hint: 'example@gmail.com',
                  icon: Icons.mail_outline,
                  controller: _email,
                  enabled: !_signingIn,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Enter your email.'
                      : null,
                ),
                const SizedBox(height: AppSpacing.md),
                PillTextField(
                  label: 'Password',
                  hint: '••••••••',
                  icon: Icons.lock_outline,
                  controller: _password,
                  enabled: !_signingIn,
                  obscureText: _hidePassword,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  autocorrect: false,
                  enableSuggestions: false,
                  onFieldSubmitted: (_) => _submit(),
                  trailing: PillTrailingButton(
                    tooltip: _hidePassword ? 'Show password' : 'Hide password',
                    icon: _hidePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    onPressed: () =>
                        setState(() => _hidePassword = !_hidePassword),
                  ),
                  validator: (value) => (value == null || value.isEmpty)
                      ? 'Enter your password.'
                      : null,
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: AuthLink(
                    label: 'Forgot password?',
                    quiet: true,
                    onPressed: _signingIn
                        ? null
                        : () => showComingSoon(context),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                DarkPillButton(
                  label: 'Log in',
                  loadingLabel: 'Logging in…',
                  loading: _signingIn,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
