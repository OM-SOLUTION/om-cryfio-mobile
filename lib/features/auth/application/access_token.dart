import 'dart:convert';

/// The account id inside an access token: its `sub` claim. The app only reads
/// it to know whose files it is showing; it does not check the signature (the
/// backend does that on every call). Null when [token] is not a token with a
/// text `sub`.
String? accountIdFromAccessToken(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final claims = jsonDecode(payload);
    if (claims is! Map) return null;
    final subject = claims['sub'];
    return subject is String && subject.isNotEmpty ? subject : null;
  } on FormatException {
    return null;
  }
}
