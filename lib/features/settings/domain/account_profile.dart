/// Who is signed in and how much storage they have, from
/// `GET /api/v1/account/profile`.
class AccountProfile {
  const AccountProfile({
    required this.firstName,
    required this.lastName,
    required this.email,
    this.username,
    required this.usedBytes,
    required this.quotaBytes,
  });

  final String firstName;
  final String lastName;
  final String email;

  /// Optional: not everyone picks one at registration.
  final String? username;

  /// Encrypted bytes stored (a little more than the files' own sizes), and the
  /// most the account may store.
  final int usedBytes;
  final int quotaBytes;

  String get fullName => '$firstName $lastName'.trim();

  /// How much of the quota is used, from 0 to 1.
  double get usedFraction =>
      quotaBytes <= 0 ? 0 : (usedBytes / quotaBytes).clamp(0.0, 1.0);
}
