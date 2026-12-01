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

/// A file encrypted and ready to send: the object to store, how big the
/// original was, how many chunks it has, its SHA-256 and the key envelope
/// (both base64url, as the backend wants them).
final class PreparedUpload {
  const PreparedUpload({
    required this.object,
    required this.plaintextSizeBytes,
    required this.chunkCount,
    required this.ciphertextSha256,
    required this.encryptedDek,
  });
  final Uint8List object;
  final int plaintextSizeBytes;
  final int chunkCount;
  final String ciphertextSha256;
  final String encryptedDek;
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
  FileTransferService({required this.api, required this.store});

  /// The largest file this version handles, in plain bytes.
  static const maxBytes = 50 * 1024 * 1024;

  final FilesApi api;
  final ObjectStoreClient store;

  /// The slow part of an upload, with no network: encrypts [plaintext] with a
  /// fresh key and builds the stored object, its SHA-256 and its envelope. It
  /// only uses its arguments, so it can run in another isolate
  /// (`Isolate.run(() => FileTransferService.prepareUpload(...))`) to keep the
  /// screen moving while a big file is encrypted.
  static Future<PreparedUpload> prepareUpload({
    required Uint8List plaintext,
    required String accountId,
    required Uint8List publicKey,
  }) async {
    if (plaintext.length > maxBytes) {
      throw const FileTransferException(
        'This version can only send files up to 50 MB.',
      );
    }
    final crypto = FileCrypto();
    final key = await crypto.newFileVersionKey();
    final dek = Uint8List.fromList(await key.extractBytes());
    try {
      final encrypted = await crypto.encryptBytes(plaintext, fileKey: key);
      final object = FileContainer.encode(encrypted);
      final sha256 = await Sha256().hash(object);
      final envelope = await DekEnvelope().seal(
        dek: dek,
        recipientPublicKey: publicKey,
        recipientAccountId: accountId,
      );
      return PreparedUpload(
        object: object,
        plaintextSizeBytes: plaintext.length,
        chunkCount: encrypted.chunks.length,
        ciphertextSha256: _base64Unpadded(sha256.bytes),
        encryptedDek: _base64Unpadded(envelope),
      );
    } finally {
      dek.fillRange(0, dek.length, 0);
    }
  }

  static String _base64Unpadded(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  /// Encrypts [plaintext] and uploads it as [fileName] into [parentFolderId]
  /// (the top level when null). [accountId] and [publicKey] are the signed-in
  /// account's: the envelope is made for them.
  ///
  /// [prepare] is how the encrypting is run: by default right here, but the app
  /// passes a function that runs [prepareUpload] in another isolate.
  /// [onProgress] gets the bytes sent so far and the total.
  Future<UploadedFile> upload({
    required Uint8List plaintext,
    required String fileName,
    String? parentFolderId,
    required String accountId,
    required Uint8List publicKey,
    void Function(int sentBytes, int totalBytes)? onProgress,
    Future<PreparedUpload> Function(
      Uint8List plaintext,
      String accountId,
      Uint8List publicKey,
    )?
    prepare,
  }) async {
    final prepared = await (prepare ?? _prepareHere)(
      plaintext,
      accountId,
      publicKey,
    );
    return send(
      prepared,
      fileName: fileName,
      parentFolderId: parentFolderId,
      accountId: accountId,
      onProgress: onProgress,
    );
  }

  static Future<PreparedUpload> _prepareHere(
    Uint8List plaintext,
    String accountId,
    Uint8List publicKey,
  ) => prepareUpload(
    plaintext: plaintext,
    accountId: accountId,
    publicKey: publicKey,
  );

  /// Sends an already prepared upload: starts it, sends the parts to their
  /// pre-signed URLs (one request up to 16 MiB, then 16 MiB parts) and tells
  /// the backend to finish, which checks the size and SHA-256 of what arrived.
  Future<UploadedFile> send(
    PreparedUpload prepared, {
    required String fileName,
    String? parentFolderId,
    required String accountId,
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final object = prepared.object;
    final plan = await api.initializeUpload(
      parentFolderId: parentFolderId,
      fileName: fileName,
      plaintextSizeBytes: prepared.plaintextSizeBytes,
      encryptedSizeBytes: object.length,
      ciphertextSha256: prepared.ciphertextSha256,
      chunkCount: prepared.chunkCount,
      recipientAccountId: accountId,
      encryptedDek: prepared.encryptedDek,
    );

    final completed = <CompletedPart>[];
    var sentBefore = 0;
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
      final doneBefore = sentBefore;
      final eTag = await store.putPart(
        part.uploadUrl,
        Uint8List.sublistView(object, start, end),
        onProgress: (sent) =>
            onProgress?.call(doneBefore + sent, object.length),
      );
      completed.add(CompletedPart(partNumber: part.partNumber, eTag: eTag));
      sentBefore += part.expectedSizeBytes;
      onProgress?.call(sentBefore, object.length);
    }
    if (sentBefore != object.length) {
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
  }

  /// The first part of a download, which is only waiting for the network: asks
  /// the backend for the file's envelope and URL and reads the encrypted object.
  /// [onProgress] gets the bytes received so far and the total.
  Future<DownloadedObject> fetch(
    String resourceId, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final plan = await api.prepareDownload(resourceId);
    if (plan.plaintextSizeBytes > maxBytes) {
      throw const FileTransferException(
        'This version can only open files up to 50 MB.',
      );
    }

    final object = await store.get(plan.downloadUrl, onProgress: onProgress);
    if (object.length != plan.encryptedSizeBytes) {
      throw const FileTransferException(
        'The downloaded file is not the size the server announced.',
      );
    }
    return DownloadedObject(
      object: object,
      encryptedDek: Uint8List.fromList(
        base64Url.decode(base64Url.normalize(plan.encryptedDek)),
      ),
      plaintextSizeBytes: plan.plaintextSizeBytes,
      chunkCount: plan.chunkCount,
    );
  }

  /// The slow part of a download, with no network: opens the envelope with the
  /// account's key and decrypts the object. It only uses its arguments, so it
  /// can run in another isolate to keep the screen moving.
  static Future<Uint8List> decryptDownloaded(
    DownloadedObject downloaded, {
    required IdentityKeyPair identity,
    required String accountId,
  }) async {
    final EncryptedFile encrypted;
    try {
      encrypted = FileContainer.decode(downloaded.object);
    } on FormatException catch (error) {
      throw FileTransferException(error.message);
    }
    if (encrypted.chunks.length != downloaded.chunkCount ||
        encrypted.header.plainSize != downloaded.plaintextSizeBytes) {
      throw const FileTransferException(
        'The file does not match what the server announced.',
      );
    }

    final Uint8List dek;
    try {
      dek = await DekEnvelope().open(
        envelope: downloaded.encryptedDek,
        identity: identity,
        accountId: accountId,
      );
    } on DekEnvelopeException {
      throw const FileTransferException(
        'This phone\'s key cannot open this file.',
      );
    }
    try {
      return await FileCrypto().decryptBytes(
        encrypted,
        fileKey: SecretKey(dek),
      );
    } on SecretBoxAuthenticationError {
      throw const FileTransferException(
        'The file is damaged or was changed: it could not be decrypted.',
      );
    } finally {
      dek.fillRange(0, dek.length, 0);
    }
  }

  /// Downloads the file [resourceId] and returns its decrypted content.
  /// [decrypt] is how the decrypting is run: right here by default, or in
  /// another isolate when the app passes one.
  Future<Uint8List> download({
    required String resourceId,
    required IdentityKeyPair identity,
    required String accountId,
    void Function(int receivedBytes, int totalBytes)? onProgress,
    Future<Uint8List> Function(DownloadedObject downloaded)? decrypt,
  }) async {
    final downloaded = await fetch(resourceId, onProgress: onProgress);
    return (decrypt ??
        (d) => decryptDownloaded(d, identity: identity, accountId: accountId))(
      downloaded,
    );
  }
}

/// What a download brings before it is decrypted.
final class DownloadedObject {
  const DownloadedObject({
    required this.object,
    required this.encryptedDek,
    required this.plaintextSizeBytes,
    required this.chunkCount,
  });

  /// The stored object (see `FileContainer`).
  final Uint8List object;

  /// The key envelope, decoded.
  final Uint8List encryptedDek;
  final int plaintextSizeBytes;
  final int chunkCount;
}
