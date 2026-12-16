import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/core/network/api_response.dart';

/// The signed-in account, from `GET /api/v1/account/profile
final class AccountInfo {
  const AccountInfo({
    required this.accountId,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.quotaBytes,
    this.usedBytes = 0,
    this.username,
  });

  factory AccountInfo.fromJson(Map<String, dynamic> json) {
    final username = json['username'] as String?;
    return AccountInfo(
      accountId: json['accountId'] as String,
      email: json['email'] as String,
      firstName: json['firstName'] as String,
      lastName: json['lastName'] as String,
      username: username == null || username.isEmpty ? null : username,
      quotaBytes: (json['quotaBytes'] as num).toInt(),
      usedBytes: (json['usedBytes'] as num?)?.toInt() ?? 0,
    );
  }

  final String accountId;
  final String email;
  final String firstName;
  final String lastName;
  final String? username;
  final int quotaBytes;

  /// The encrypted bytes of the account's files that count against
  /// [quotaBytes].
  final int usedBytes;
}

/// The account's public identity key and its encrypted private key backup,
/// from `GET /api/v1/account/encryption-material`

final class EncryptionMaterial {
  const EncryptionMaterial({
    required this.schemaVersion,
    required this.publicKey,
    required this.privateKeyBackup,
  });

  factory EncryptionMaterial.fromJson(Map<String, dynamic> json) {
    final identity = Map<String, dynamic>.from(
      json['encryptionIdentity'] as Map,
    );
    if (identity['algorithm'] != 'X25519') {
      throw const FormatException('Unsupported identity key algorithm.');
    }
    final publicKey = decodeBase64Url(identity['publicKey']);
    if (publicKey.length != 32) {
      throw const FormatException('Invalid identity public key.');
    }
    return EncryptionMaterial(
      schemaVersion: json['schemaVersion'] as int,
      publicKey: publicKey,
      privateKeyBackup: EncryptedIdentityBackup.fromJson(
        Map<String, dynamic>.from(json['privateKeyBackup'] as Map),
      ),
    );
  }

  final int schemaVersion;
  final Uint8List publicKey;
  final EncryptedIdentityBackup privateKeyBackup;
}

/// Account calls. Give it the authenticated Dio.
final class AccountApi {
  AccountApi(this._dio);

  final Dio _dio;

  Future<AccountInfo> getProfile() =>
      _get('/api/v1/account/profile', AccountInfo.fromJson);

  Future<EncryptionMaterial> getEncryptionMaterial() =>
      _get('/api/v1/account/encryption-material', EncryptionMaterial.fromJson);

  Future<T> _get<T>(
    String path,
    T Function(Map<String, dynamic> json) parse,
  ) async {
    final Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(path);
    } on DioException catch (error) {
      throw apiExceptionFromDio(error);
    }
    final data = envelopeDataMap(response);
    try {
      return parse(data);
    } on FormatException catch (error) {
      throw ApiException(
        message: 'The server sent invalid account data.',
        statusCode: response.statusCode,
        cause: error,
      );
    }
  }
}
