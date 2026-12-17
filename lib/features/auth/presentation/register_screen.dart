import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/features/auth/application/registration_error_message.dart';
import 'package:om_cryfio/features/auth/application/registration_flow_providers.dart';
import 'package:om_cryfio/features/auth/application/registration_rules.dart';
import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/auth_links_row.dart';
import 'package:om_cryfio/ui/widgets/auth_scaffold.dart';
import 'package:om_cryfio/ui/widgets/code_input.dart';
import 'package:om_cryfio/ui/widgets/consent_checkbox.dart';
import 'package:om_cryfio/ui/widgets/dark_pill_button.dart';
import 'package:om_cryfio/ui/widgets/pill_text_field.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';
import 'package:url_launcher/url_launcher.dart';

enum RegisterStep { details, code, password, done }

/// Creates an account in three steps: your details, the code sent by email, and
/// a password. Nothing is signed in afterwards; the last step sends the user to
/// the login screen.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({
    super.key,
    required this.onBackToLogin,
    this.onFinished,
    this.onBack,
  });

  /// Leaves the registration without creating an account.
  final VoidCallback onBackToLogin;

  /// Called with the new account's email once registration is complete.
  final ValueChanged<String>? onFinished;

  /// The back arrow and the system back button: returns to the welcome page.
  /// Without it they do the same as [onBackToLogin].
  final VoidCallback? onBack;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _detailsKey = GlobalKey<FormState>();
  final _codeKey = GlobalKey<FormState>();
  final _passwordKey = GlobalKey<FormState>();

  final _email = TextEditingController();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _username = TextEditingController();
  final _inviteCode = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  RegisterStep _step = RegisterStep.details;
  PendingRegistration? _pending;
  VerifiedRegistration? _verified;
  bool _busy = false;
  bool _hidePassword = true;
  // Kept only in the app: the backend has no field for it.
  bool _agreed = false;
  String? _error;

  /// How long the backend makes the user wait between two codes.
  static const _resendCooldown = Duration(minutes: 1);

  /// When another code may be asked for, and a tick that redraws the countdown
  /// until then.
  DateTime? _resendAt;
  Timer? _resendTick;
  bool _resending = false;

  @override
  void dispose() {
    _resendTick?.cancel();
    for (final controller in [
      _email,
      _firstName,
      _lastName,
      _username,
      _inviteCode,
      _code,
      _password,
      _confirmation,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Runs one step. The spinner gets a frame first, because the last step is
  /// heavy on the CPU.
  Future<void> _run(
    GlobalKey<FormState> key,
    Future<RegisterStep> Function() action,
  ) async {
    if (_busy || !key.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    await WidgetsBinding.instance.endOfFrame;
    try {
      final next = await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _step = next;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = registrationErrorMessage(error);
      });
    }
  }

  Future<void> _submitDetails() {
    if (!_agreed) return Future.value();
    return _run(_detailsKey, _startRegistration);
  }

  Future<RegisterStep> _startRegistration() async {
    final flow = ref.read(registrationFlowProvider);
    _pending = await flow.startRegistration(
      email: _email.text.trim(),
      firstName: _firstName.text.trim(),
      lastName: _lastName.text.trim(),
      username: _username.text.trim(),
      inviteCode: _inviteCode.text.trim(),
    );
    _startResendCooldown();
    return RegisterStep.code;
  }

  /// Seconds left before another code may be asked for; 0 when it may.
  int get _resendSecondsLeft {
    final at = _resendAt;
    if (at == null) return 0;
    final left = at.difference(DateTime.now());
    return left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  }

  void _startResendCooldown() {
    _resendAt = DateTime.now().add(_resendCooldown);
    _resendTick?.cancel();
    _resendTick = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      if (_resendSecondsLeft == 0) timer.cancel();
      setState(() {});
    });
  }

  /// Asks the backend to email a new code; the old one stops working.
  Future<void> _resendCode() async {
    final pending = _pending;
    if (pending == null || _resending || _busy) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      await ref
          .read(registrationFlowProvider)
          .resendVerificationCode(accountId: pending.accountId);
      if (!mounted) return;
      _code.clear();
      _startResendCooldown();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('We sent a new code to ${pending.email}.')),
        );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = registrationErrorMessage(error));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _submitCode() => _run(_codeKey, () async {
    final flow = ref.read(registrationFlowProvider);
    _verified = await flow.verifyEmail(
      accountId: _pending!.accountId,
      code: _code.text.trim(),
    );
    return RegisterStep.password;
  });

  Future<void> _submitPassword() => _run(_passwordKey, () async {
    final flow = ref.read(registrationFlowProvider);
    await flow.completeRegistration(
      verified: _verified!,
      password: _password.text,
    );
    // The password is not needed again; do not keep it around.
    _password.clear();
    _confirmation.clear();
    return RegisterStep.done;
  });

  void _leave() => (widget.onBack ?? widget.onBackToLogin)();

  @override
  Widget build(BuildContext context) {
    final (lead, accent, subtitle) = switch (_step) {
      RegisterStep.details => ('Create Your', 'Account', 'Add your details'),
      RegisterStep.code => ('Check Your', 'Email', 'Enter the code we sent'),
      RegisterStep.password => (
        'Choose Your',
        'Password',
        'It protects your encryption keys',
      ),
      RegisterStep.done => ('Account', 'Created', 'You can log in now'),
    };

    // The system back button leaves the registration, like the "Log in" link.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _leave();
      },
      child: AuthScaffold(
        titleLead: lead,
        titleAccent: accent,
        subtitle: subtitle,
        onBack: _busy ? null : _leave,
        backdropVariant: 1,
        topGap: 0,
        bottom: _step == RegisterStep.done
            ? null
            : AuthLinksRow(
                prompt: 'Already have an account?',
                action: 'Log in',
                onAction: _busy ? null : widget.onBackToLogin,
                alignment: WrapAlignment.center,
              ),
        children: [
          if (_error != null) ...[
            StatusBanner(message: _error!, kind: StatusKind.error),
            const SizedBox(height: AppSpacing.md),
          ],
          switch (_step) {
            RegisterStep.details => _detailsForm(),
            RegisterStep.code => _codeForm(),
            RegisterStep.password => _passwordForm(),
            RegisterStep.done => _doneView(),
          },
        ],
      ),
    );
  }

  Widget _detailsForm() {
    return Form(
      key: _detailsKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PillTextField(
              label: 'Email',
              hint: 'example@gmail.com',
              icon: Icons.mail_outline,
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              validator: RegistrationRules.email,
            ),
            const SizedBox(height: AppSpacing.gap10),
            PillTextField(
              label: 'First name',
              hint: 'Ana',
              icon: Icons.person_outline,
              controller: _firstName,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.givenName],
              validator: (value) =>
                  RegistrationRules.name(value, label: 'first name'),
            ),
            const SizedBox(height: AppSpacing.gap10),
            PillTextField(
              label: 'Last name',
              hint: 'Lopez',
              icon: Icons.person_outline,
              controller: _lastName,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.familyName],
              validator: (value) =>
                  RegistrationRules.name(value, label: 'last name'),
            ),
            const SizedBox(height: AppSpacing.gap10),
            PillTextField(
              label: 'Username (optional)',
              hint: 'ana_99',
              icon: Icons.alternate_email,
              controller: _username,
              enabled: !_busy,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              validator: RegistrationRules.username,
            ),
            const SizedBox(height: AppSpacing.gap10),
            // Production only lets invited people register; a server that is
            // not invite-only ignores it.
            PillTextField(
              label: 'Invite code (optional)',
              hint: 'From who invited you',
              icon: Icons.confirmation_number_outlined,
              controller: _inviteCode,
              enabled: !_busy,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: [
                LengthLimitingTextInputFormatter(
                  RegistrationRules.maxInviteCodeLength,
                ),
              ],
              onFieldSubmitted: (_) => _submitDetails(),
              validator: RegistrationRules.inviteCode,
            ),
            const SizedBox(height: AppSpacing.xs),
            ConsentCheckbox(
              value: _agreed,
              onChanged: _busy ? null : (v) => setState(() => _agreed = v),
              onTerms: () => launchUrl(
                Uri.parse('https://omcryfio.online/terms'),
                mode: LaunchMode.externalApplication,
              ),
              onPrivacy: () => launchUrl(
                Uri.parse('https://omcryfio.online/privacy'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            DarkPillButton(
              label: 'Continue',
              loadingLabel: 'Sending the code…',
              loading: _busy,
              onPressed: _agreed ? _submitDetails : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _codeForm() {
    final theme = Theme.of(context);

    return Form(
      key: _codeKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              text: 'We sent a ${RegistrationRules.codeLength}-digit code to ',
              children: [
                TextSpan(
                  text: _pending?.email ?? _email.text.trim(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          CodeInput(
            controller: _code,
            length: RegistrationRules.codeLength,
            enabled: !_busy,
            onSubmitted: (_) => _submitCode(),
            validator: RegistrationRules.code,
          ),
          const SizedBox(height: AppSpacing.md),
          DarkPillButton(
            label: 'Verify email',
            loadingLabel: 'Checking…',
            loading: _busy,
            onPressed: _submitCode,
          ),
          const SizedBox(height: AppSpacing.sm),
          AuthLinksRow(
            prompt: "Didn't get the code?",
            action: _resending
                ? 'Sending…'
                : _resendSecondsLeft > 0
                ? 'Resend in ${_resendSecondsLeft}s'
                : 'Resend code',
            onAction: _busy || _resending || _resendSecondsLeft > 0
                ? null
                : _resendCode,
            alignment: WrapAlignment.center,
          ),
        ],
      ),
    );
  }

  Widget _passwordForm() {
    final theme = Theme.of(context);

    return Form(
      key: _passwordKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Your files are encrypted with keys that this password '
              'protects. Choose one you will remember, at least '
              '${RegistrationRules.minPasswordLength} characters.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            PillTextField(
              label: 'Password',
              hint: '••••••••',
              icon: Icons.lock_outline,
              controller: _password,
              enabled: !_busy,
              obscureText: _hidePassword,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              autocorrect: false,
              enableSuggestions: false,
              trailing: PillTrailingButton(
                tooltip: _hidePassword ? 'Show password' : 'Hide password',
                icon: _hidePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                onPressed: () => setState(() => _hidePassword = !_hidePassword),
              ),
              validator: RegistrationRules.password,
            ),
            const SizedBox(height: AppSpacing.md),
            PillTextField(
              label: 'Repeat password',
              hint: '••••••••',
              icon: Icons.lock_outline,
              controller: _confirmation,
              enabled: !_busy,
              obscureText: _hidePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              autocorrect: false,
              enableSuggestions: false,
              onFieldSubmitted: (_) => _submitPassword(),
              validator: (value) =>
                  RegistrationRules.confirmation(value, _password.text),
            ),
            const SizedBox(height: AppSpacing.md),
            DarkPillButton(
              label: 'Create account',
              loadingLabel: 'Creating your keys…',
              loading: _busy,
              onPressed: _submitPassword,
            ),
          ],
        ),
      ),
    );
  }

  Widget _doneView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StatusBanner(
          message: 'Your account is ready. Log in to open your files.',
          kind: StatusKind.success,
        ),
        const SizedBox(height: AppSpacing.md),
        DarkPillButton(
          label: 'Log in',
          onPressed: () => (widget.onFinished ?? (_) => widget.onBackToLogin())(
            _pending?.email ?? _email.text.trim(),
          ),
        ),
      ],
    );
  }
}
