import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/network/api_providers.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/account_deletion/data/account_deletion_api.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/identity_providers.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';

/// What deleting an account does, as the backend applies it. The screens
/// explain these to the user before they confirm.
abstract final class AccountDeletionRules {
  /// How long the account waits before it is deleted for good. Logging in
  /// during this time cancels the deletion.
  static const gracePeriod = Duration(days: 30);

  /// The emailed code: its digits, how long it works and how many wrong tries
  /// the backend accepts before a new one is needed.
  static const codeLength = 6;
  static const codeValidFor = Duration(minutes: 10);
  static const maxCodeAttempts = 5;

  /// How long the app waits before it offers to send another code.
  static const resendCooldown = Duration(minutes: 1);
}

/// What to tell the user when a deletion step fails.
String accountDeletionErrorMessage(Object error) {
  if (error is! ApiException) {
    return 'Something went wrong. Try again.';
  }
  if (error.isNetworkError) {
    return 'Could not reach the server. Check your connection and try again.';
  }
  return switch (error.code) {
    ApiErrorCode.verificationCodeInvalid =>
      'This code is not right. Check the email and try again.',
    ApiErrorCode.verificationCodeExpired =>
      'This code has expired. Ask for a new one.',
    ApiErrorCode.verificationAttemptsExceeded =>
      'Too many wrong codes. Ask for a new one.',
    ApiErrorCode.rateLimitExceeded =>
      'Too many tries. Wait a few minutes and try again.',
    // The endpoints are public, so a refused or unknown path means this
    // server does not have account deletion yet (backend PR #42).
    _ when const {401, 403, 404, 405}.contains(error.statusCode) =>
      'Deleting an account is not available yet. Try again after the next '
          'update.',
    _ => error.message,
  };
}

final accountDeletionApiProvider = Provider<AccountDeletionApi>(
  (ref) => AccountDeletionApi(ref.watch(apiClientProvider).dio),
);

enum AccountDeletionStep {
  /// Nothing sent yet: the screen explains the rules and offers to send a
  /// code.
  start,

  /// The code was emailed; the screen asks for it.
  codeSent,

  /// The deletion is scheduled and this phone is signed out.
  scheduled,
}

/// Where deleting the signed-in account stands.
final class AccountDeletionState {
  const AccountDeletionState({
    this.step = AccountDeletionStep.start,
    this.busy = false,
    this.email,
    this.codeSentAt,
    this.deleteAt,
    this.error,
  });

  final AccountDeletionStep step;

  /// A request is on its way: disable the buttons.
  final bool busy;

  /// Where the code was sent, for "We sent a code to ...".
  final String? email;
  final DateTime? codeSentAt;

  /// When the account will be deleted for good, once [step] is scheduled.
  final DateTime? deleteAt;

  /// What went wrong with the last step, ready to show.
  final String? error;

  /// Seconds before another code may be asked for; 0 when it may.
  int resendSecondsLeft(DateTime now) {
    final sent = codeSentAt;
    if (sent == null) return 0;
    final left = sent.add(AccountDeletionRules.resendCooldown).difference(now);
    return left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  }

  AccountDeletionState copyWith({
    AccountDeletionStep? step,
    bool? busy,
    String? email,
    DateTime? codeSentAt,
    DateTime? deleteAt,
    String? error,
  }) => AccountDeletionState(
    step: step ?? this.step,
    busy: busy ?? this.busy,
    email: email ?? this.email,
    codeSentAt: codeSentAt ?? this.codeSentAt,
    deleteAt: deleteAt ?? this.deleteAt,
    error: error,
  );
}

/// Deletes the signed-in account in two steps: [sendCode] emails a code to the
/// account's address, [confirm] sends it back. On success the account is
/// scheduled for deletion, every session is signed out by the backend, and
/// this phone forgets its keys and tokens; the router then shows the welcome
/// page, where [accountDeletionNoticeProvider] still has the date.
class AccountDeletionController extends Notifier<AccountDeletionState> {
  @override
  AccountDeletionState build() {
    // Starts over at every login and logout, so the next account never sees
    // the previous one's steps.
    ref.watch(authGateProvider);
    return const AccountDeletionState();
  }

  /// Emails a deletion code to the signed-in account. Also used to send a new
  /// one.
  Future<void> sendCode() async {
    if (state.busy) return;
    state = state.copyWith(busy: true);
    try {
      final email =
          state.email ?? (await ref.read(accountProfileProvider.future)).email;
      await ref.read(accountDeletionApiProvider).requestCode(email);
      state = state.copyWith(
        step: AccountDeletionStep.codeSent,
        busy: false,
        email: email,
        codeSentAt: DateTime.now(),
      );
    } catch (error) {
      state = state.copyWith(
        busy: false,
        error: accountDeletionErrorMessage(error),
      );
    }
  }

  /// Confirms the deletion with the emailed [code].
  Future<void> confirm(String code) async {
    final email = state.email;
    if (state.busy || email == null) return;
    final digits = code.trim();
    if (!RegExp('^\\d{${AccountDeletionRules.codeLength}}\$')
        .hasMatch(digits)) {
      state = state.copyWith(
        error:
            'Enter the ${AccountDeletionRules.codeLength}-digit code from '
            'the email.',
      );
      return;
    }
    state = state.copyWith(busy: true);
    final DateTime deleteAt;
    try {
      deleteAt = await ref
          .read(accountDeletionApiProvider)
          .confirm(email: email, code: digits);
    } catch (error) {
      state = state.copyWith(
        busy: false,
        error: accountDeletionErrorMessage(error),
      );
      return;
    }
    ref.read(accountDeletionNoticeProvider.notifier).show(deleteAt.toLocal());
    state = state.copyWith(
      step: AccountDeletionStep.scheduled,
      busy: false,
      deleteAt: deleteAt.toLocal(),
    );
    await ref.read(signOutThisPhoneProvider)();
  }

  /// Back to the start, for example when the user leaves the screen.
  void reset() => state = const AccountDeletionState();
}

/// Signs this phone out after the backend has already ended every session (a
/// confirmed deletion does): tokens, device key and the identity key are
/// forgotten, and the opened files are cleared when the auth gate leaves
/// signedIn. Unlike Log out it tells the backend nothing. Tests override it.
final signOutThisPhoneProvider = Provider<Future<void> Function()>((ref) {
  final session = ref.watch(sessionServiceProvider);
  final identity = ref.watch(identityServiceProvider);
  return () async {
    await session.logout(revokeRemote: () async {});
    try {
      await identity.clear();
    } catch (_) {
      // Storage failed. The next login overwrites the saved key.
    }
  };
});

final accountDeletionControllerProvider =
    NotifierProvider<AccountDeletionController, AccountDeletionState>(
      AccountDeletionController.new,
    );

/// When the account that was just deleted on this phone will be deleted for
/// good, for the welcome and login screens to say so ("log in before then to
/// cancel"). Null when there is nothing to tell. It is cleared at the next
/// login, which cancels the deletion. Memory only: an app restart forgets it.
class AccountDeletionNotice extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    ref.listen(authGateProvider, (previous, next) {
      if (next == AuthGate.signedIn && previous != AuthGate.signedIn) {
        state = null;
      }
    });
    return null;
  }

  void show(DateTime deleteAt) => state = deleteAt;

  void dismiss() => state = null;
}

final accountDeletionNoticeProvider =
    NotifierProvider<AccountDeletionNotice, DateTime?>(
      AccountDeletionNotice.new,
    );
