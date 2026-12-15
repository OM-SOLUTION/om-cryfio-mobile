/// Field rules for the registration form. They mirror the backend's checks so
/// that mistakes are caught before a request is sent; the backend still has the
/// last word.
abstract final class RegistrationRules {
  static const maxEmailLength = 320;
  static const maxNameLength = 100;
  static const codeLength = 6;
  static const maxInviteCodeLength = 64;

  /// The backend sets no password rule, so this one is ours: long enough that
  /// guessing the key backup's password is slow even if it leaks.
  static const minPasswordLength = 10;

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _username = RegExp(r'^[a-zA-Z0-9_]{3,30}$');
  static final _code = RegExp(r'^\d{6}$');

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter your email.';
    if (text.length > maxEmailLength || !_email.hasMatch(text)) {
      return 'Enter a valid email.';
    }
    return null;
  }

  static String? name(String? value, {required String label}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter your $label.';
    if (text.length > maxNameLength) {
      return 'Use at most $maxNameLength characters.';
    }
    return null;
  }

  /// The username is optional.
  static String? username(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (!_username.hasMatch(text)) {
      return 'Use 3 to 30 letters, numbers or underscores.';
    }
    return null;
  }

  /// The invite code is optional here: only an invite-only server (production)
  /// asks for it, and it says so when it is missing or wrong.
  static String? inviteCode(String? value) {
    final text = value?.trim() ?? '';
    if (text.length > maxInviteCodeLength) {
      return 'Use at most $maxInviteCodeLength characters.';
    }
    return null;
  }

  static String? code(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter the code from the email.';
    if (!_code.hasMatch(text)) return 'The code has $codeLength digits.';
    return null;
  }

  static String? password(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Choose a password.';
    if (text.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters.';
    }
    return null;
  }

  static String? confirmation(String? value, String password) {
    if (value == null || value.isEmpty) return 'Type the password again.';
    if (value != password) return 'The passwords do not match.';
    return null;
  }
}
