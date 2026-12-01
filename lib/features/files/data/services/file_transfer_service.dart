import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'package:om_cryfio/core/crypto/dek_envelope.dart';
import 'package:om_cryfio/core/crypto/file_container.dart';
import 'package:om_cryfio/core/crypto/file_crypto.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/datasources/object_store_client.dart';

/// A transfer could not be done, for a reason the user can be told.
final class FileTransferException implements Exception {
  const FileTransferException(this.message);

  final String message;

  @override
  String toString() => 'FileTransferException: $message';
}

final class UploadedFile {
  const UploadedFile({
    required this.resourceId,
    required this.versionId,
    required this.encryptedSizeBytes,
    required this.parts,
  });
  final String resourceId;
  final String versionId;
  final int encryptedSizeBytes;

  /// How many requests the object took: 1 for a single upload.
  final int parts;
}

/// Encrypts a file on the phone and uploads it, and downloads and decrypts one.
///
/// Upload: encrypt with a fresh key, put the key in an envelope for the owner,
/// ask the backend to start the upload, send the ciphertext to the pre-signed
/// URLs (in 16 MiB parts above that size), then ask the backend to finish,
/// which checks the size and SHA-256 of what was stored.
///
/// Download: ask the backend for the envelope and a URL, read the ciphertext,
/// open the envelope and decrypt.
///
/// This first version holds the whole file in memory, so it refuses files over
/// [maxBytes]. Streaming for large files comes later. Pure Dart.
final class FileTransferService {
  FileTransferService({
    required this.api,
    required this.store,
    FileCrypto? crypto,
    DekEnvelope? envelopes,
  }) : _crypto = crypto ?? FileCrypto(),
       _envelopes = envelopes ?? DekEnvelope();

  /// The largest file this version handles, in plain bytes.
  static const maxBytes = 50 * 1024 * 1024;

  final FilesApi api;
  final ObjectStoreClient store;
  final FileCrypto _crypto;
  final DekEnvelope _envelopes;

  /// Encrypts [plaintext] and uploads it as [fileName] into [parentFolderId]
  /// (the top level when null). [accountId] and [publicKey] are the signed-in
  /// account's: the envelope is made for them.
  Future<UploadedFile> upload({
    required Uint8List plaintext,
    required String fileName,
    String? parentFolderId,
    required String accountId,
    required Uint8List publicKey,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    if (plaintext.length > maxBytes) {
      throw const FileTransferException(
        'This version can only send files up to 50 MB.',
      );
    }

    final key = await _crypto.newFileVersionKey();
    final dek = Uint8List.fromList(await key.extractBytes());
    try {
      final encrypted = await _crypto.encryptBytes(plaintext, fileKey: key);
      final object = FileContainer.encode(encrypted);
      final sha256 = await Sha256().hash(object);
      final envelope = await _envelopes.seal(
        dek: dek,
        recipientPublicKey: publicKey,
        recipientAccountId: accountId,
      );

      final plan = await api.initializeUpload(
        parentFolderId: parentFolderId,
        fileName: fileName,
        plaintextSizeBytes: plaintext.length,
        encryptedSizeBytes: object.length,
        ciphertextSha256: base64UrlEncode(sha256.bytes).replaceAll('=', ''),
        chunkCount: encrypted.chunks.length,
        recipientAccountId: accountId,
        encryptedDek: base64UrlEncode(envelope).replaceAll('=', ''),
      );

      final completed = <CompletedPart>[];
      var sent = 0;
      for (final part in plan.parts) {
        final start = plan.multipart
            ? (part.partNumber - 1) * plan.partSizeBytes
            : 0;
        final end = start + part.expectedSizeBytes;
        if (end > object.length || part.expectedSizeBytes <= 0) {
          throw const FileTransferException(
            'The server asked for parts that do not match the file.',
          );
        }
        final eTag = await store.putPart(
          part.uploadUrl,
          Uint8List.sublistView(object, start, end),
        );
        completed.add(CompletedPart(partNumber: part.partNumber, eTag: eTag));
        sent += part.expectedSizeBytes;
        onProgress?.call(sent, object.length);
      }
      if (sent != object.length) {
        throw const FileTransferException(
          'The server asked for a different number of bytes than the file has.',
        );
      }

      await api.completeUpload(
        versionId: plan.versionId,
        parts: plan.multipart ? completed : const [],
      );
      return UploadedFile(
        resourceId: plan.resourceId,
        versionId: plan.versionId,
        encryptedSizeBytes: object.length,
        parts: plan.parts.length,
      );
    } finally {
      dek.fillRange(0, dek.length, 0);
    }
  }

  /// Downloads the file [resourceId] and returns its decrypted content.
  Future<Uint8List> download({
    required String resourceId,
    required IdentityKeyPair identity,
    required String accountId,
  }) async {
    final plan = await api.prepareDownload(resourceId);
    if (plan.plaintextSizeBytes > maxBytes) {
      throw const FileTransferException(
        'This version can only open files up to 50 MB.',
      );
    }

    final object = await store.get(plan.downloadUrl);
    if (object.length != plan.encryptedSizeBytes) {
      throw const FileTransferException(
        'The downloaded file is not the size the server announced.',
      );
    }
    final EncryptedFile encrypted;
    try {
      encrypted = FileContainer.decode(object);
    } on FormatException catch (error) {
      throw FileTransferException(error.message);
    }
    if (encrypted.chunks.length != plan.chunkCount ||
        encrypted.header.plainSize != plan.plaintextSizeBytes) {
      throw const FileTransferException(
        'The file does not match what the server announced.',
      );
    }

    final dek = await _envelopes.open(
      envelope: Uint8List.fromList(
        base64Url.decode(base64Url.normalize(plan.encryptedDek)),
      ),
      identity: identity,
      accountId: accountId,
    );
    try {
      return await _crypto.decryptBytes(encrypted, fileKey: SecretKey(dek));
    } on SecretBoxAuthenticationError {
      throw const FileTransferException(
        'The file is damaged or was changed: it could not be decrypted.',
      );
    } finally {
      dek.fillRange(0, dek.length, 0);
    }
  }
}
