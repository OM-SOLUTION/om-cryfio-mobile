import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:om_cryfio/core/crypto/encrypted_file_format.dart';
import 'package:om_cryfio/core/crypto/file_crypto.dart';
import 'package:om_cryfio/core/crypto/file_key_envelope.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/files/application/upload_service.dart';
import 'package:om_cryfio/features/files/data/azure_blob_downloader.dart';
import 'package:om_cryfio/features/files/data/files_api.dart';

final class DownloadException implements Exception {
  const DownloadException(this.message);

  final String message;

  @override
  String toString() => 'DownloadException: $message';
}

/// Downloads a file from Azure and decrypts it on the phone:
/// download info, Azure GET, unwrap the file key, decrypt, check sizes.
final class DownloadService {
  DownloadService({
    required FilesApi api,
    required AzureBlobDownloader azure,
    FileCrypto? fileCrypto,
    FileKeyEnvelope? envelope,
    Future<Uint8List> Function(
      EncryptedFile encrypted,
      List<int> envelope,
      IdentityKeyPair identity,
    )?
    decryptWith,
    DateTime Function()? clock,
  }) : _api = api,
       _azure = azure,
       _fileCrypto = fileCrypto ?? FileCrypto(),
       _envelope = envelope ?? FileKeyEnvelope(),
       _decrypt = decryptWith,
       _clock = clock ?? DateTime.now;
  static const maxFileBytes = UploadService.maxFileBytes;
  static const urlRefreshMargin = Duration(minutes: 1);

  final FilesApi _api;
  final AzureBlobDownloader _azure;
  final FileCrypto _fileCrypto;
  final FileKeyEnvelope _envelope;
  final Future<Uint8List> Function(
    EncryptedFile encrypted,
    List<int> envelope,
    IdentityKeyPair identity,
  )?
  _decrypt;
  final DateTime Function() _clock;

  /// Opens the file key in [envelope] with [identity] and decrypts [encrypted].
  /// It is a plain function of its arguments, so the app can run it in another
  /// isolate; its failures are [DownloadException]s, which cross isolates.
  static Future<Uint8List> decryptBlob(
    EncryptedFile encrypted,
    List<int> envelope,
    IdentityKeyPair identity, {
    FileCrypto? fileCrypto,
    FileKeyEnvelope? envelopeReader,
  }) async {
    try {
      final fileKey = await (envelopeReader ?? FileKeyEnvelope()).unwrap(
        envelope: envelope,
        recipient: identity,
      );
      return await (fileCrypto ?? FileCrypto()).decryptBytes(
        encrypted,
        fileKey: fileKey,
      );
    } on FormatException {
      throw const DownloadException('The stored file is damaged.');
    } on SecretBoxAuthenticationError {
      throw const DownloadException(
        'The file could not be decrypted with this account\'s key.',
      );
    }
  }

  Future<Uint8List> downloadFile({
    required String fileId,
    required IdentityKeyPair identity,
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    var info = await _api.getDownload(fileId);
    if (info.plaintextSizeBytes > maxFileBytes) {
      throw const DownloadException(
        'Files over 100 MB can\'t be opened on the phone yet.',
      );
    }
    if (_clock().isAfter(
      info.downloadUrlExpiresAt.subtract(urlRefreshMargin),
    )) {
      info = await _api.getDownload(fileId);
    }
    Uint8List blob;
    try {
      blob = await _azure.download(info.downloadUrl, onProgress: onProgress);
    } on AzureDownloadException catch (error) {
      if (!error.isAuthorizationError) rethrow;
      info = await _api.getDownload(fileId);
      blob = await _azure.download(info.downloadUrl, onProgress: onProgress);
    }
    if (blob.length != info.encryptedSizeBytes) {
      throw const DownloadException(
        'The downloaded file has the wrong size. Try again.',
      );
    }
    final EncryptedFile encrypted;
    try {
      encrypted = EncryptedFileFormat.decode(blob);
    } on FormatException {
      throw const DownloadException('The stored file is damaged.');
    }
    if (encrypted.chunks.length != info.chunkCount ||
        encrypted.header.plainSize != info.plaintextSizeBytes) {
      throw const DownloadException(
        'The stored file does not match its details.',
      );
    }
    final plain =
        await (_decrypt?.call(encrypted, info.encryptedDek, identity) ??
            decryptBlob(
              encrypted,
              info.encryptedDek,
              identity,
              fileCrypto: _fileCrypto,
              envelopeReader: _envelope,
            ));
    if (plain.length != info.plaintextSizeBytes) {
      throw const DownloadException('The decrypted file has the wrong size.');
    }
    return plain;
  }
}
