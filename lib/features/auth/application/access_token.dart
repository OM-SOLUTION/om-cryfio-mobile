import 'dart:convert';

/// The account id inside an access token: its `sub` claim. The app only reads
/// it to know whose files it is showing; it does not check the signature (the
/// backend does that on every call). Null when [token] is not a token with a
/// text `sub`.
String? accountIdFromAccessToken(String token) {
  final subject = _claims(token)?['sub'];
  return subject is String && subject.isNotEmpty ? subject : null;
}

/// When an access token stops being accepted: its `exp` claim (seconds since
/// 1970, UTC). Read without checking the signature, only to renew the token
/// before it is refused. Null when [token] has no numeric `exp`.
DateTime? accessTokenExpiry(String token) => _time(token, 'exp');

/// When the server issued an access token: its `iat` claim, by the server's
/// clock. Null when [token] has no numeric `iat`.
DateTime? accessTokenIssueTime(String token) => _time(token, 'iat');

DateTime? _time(String token, String claim) {
  final seconds = _claims(token)?[claim];
  if (seconds is! num) return null;
  return DateTime.fromMillisecondsSinceEpoch(
    (seconds * 1000).round(),
    isUtc: true,
  );
}

Map<dynamic, dynamic>? _claims(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final claims = jsonDecode(payload);
    return claims is Map ? claims : null;
  } on FormatException {
    return null;
  }
}
