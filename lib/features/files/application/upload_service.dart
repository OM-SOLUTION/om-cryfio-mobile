import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:om_cryfio/core/crypto/encrypted_file_format.dart';
import 'package:om_cryfio/core/crypto/file_crypto.dart';
import 'package:om_cryfio/core/crypto/file_key_envelope.dart';
import 'package:om_cryfio/features/files/data/azure_blob_uploader.dart';
import 'package:om_cryfio/features/files/data/uploads_api.dart';

final class UploadException implements Exception {
  const UploadException(this.message);

  final String message;

  @override
  String toString() => 'UploadException: $message';
}

final class UploadResult {
  const UploadResult({required this.resourceId, required this.versionId});

  final String resourceId;
  final String versionId;
}

/// A file after it was encrypted on the phone and its key wrapped, ready to be
/// announced to the backend and sent.
final class PreparedUpload {
  const PreparedUpload({
    required this.blob,
    required this.sha256,
    required this.chunkCount,
    required this.wrappedKey,
  });

  final Uint8List blob;
  final List<int> sha256;
  final int chunkCount;
  final List<int> wrappedKey;
}

/// Encrypts a file on the phone and uploads it : init, Azure
/// blocks, commit, complete, then poll until the server has checked it.
final class UploadService {
  UploadService({
    required UploadsApi api,
    required AzureBlobUploader azure,
    FileCrypto? fileCrypto,
    FileKeyEnvelope? envelope,
    Future<PreparedUpload> Function(Uint8List bytes, List<int> publicKey)?
    encryptWith,
    DateTime Function()? clock,
    Future<void> Function(Duration delay)? wait,
  })
      : _api = api,
        _azure = azure,
        _fileCrypto = fileCrypto ?? FileCrypto(),
        _envelope = envelope ?? FileKeyEnvelope(),
        _prepare = encryptWith,
        _clock = clock ?? DateTime.now,
        _wait = wait ?? Future<void>.delayed;
  static const maxFileBytes = 100 * 1024 * 1024;
  static const maxFileNameLength = 255;
  static const heartbeatInterval = Duration(minutes: 3);
  static const urlRefreshMargin = Duration(minutes: 1);
  static const poolInterval = Duration(seconds: 3);
  static const maxPolls = 60;

  final UploadsApi _api;
  final AzureBlobUploader _azure;
  final FileCrypto _fileCrypto;
  final FileKeyEnvelope _envelope;
  final Future<PreparedUpload> Function(Uint8List bytes, List<int> publicKey)?
  _prepare;
  final DateTime Function() _clock;
  final Future<void> Function(Duration delay) _wait;

  /// Encrypts [bytes] under a new file key and wraps that key for
  /// [recipientPublicKey]. It is a plain function of its arguments, so the app
  /// can run it in another isolate and the screen keeps moving.
  static Future<PreparedUpload> prepareUpload(
    Uint8List bytes,
    List<int> recipientPublicKey, {
    FileCrypto? fileCrypto,
    FileKeyEnvelope? envelope,
  }) async {
    final crypto = fileCrypto ?? FileCrypto();
    final fileKey = await crypto.newFileVersionKey();
    final encrypted = await crypto.encryptBytes(bytes, fileKey: fileKey);
    final blob = EncryptedFileFormat.encode(encrypted);
    final sha256 = await Sha256().hash(blob);
    final wrappedKey = await (envelope ?? FileKeyEnvelope()).wrap(
      fileKey: fileKey,
      recipientPublicKey: recipientPublicKey,
    );
    return PreparedUpload(
      blob: blob,
      sha256: sha256.bytes,
      chunkCount: encrypted.chunks.length,
      wrappedKey: wrappedKey,
    );
  }

  /// Uploads [bytes] as [fileName] into [parentFolderId] (null is the root).
  /// [accountId] and [identityPublicKey] are the uploader's own: the file key
  /// is wrapped for them. [onProgress] gets the encrypted bytes sent so far.
  Future<UploadResult> uploadFile({
    required String fileName,
    required Uint8List bytes,
    required String accountId,
    required List<int> identityPublicKey,
    String? parentFolderId,
    void Function(int sntBytes,int totalbytes)? onProgress
}) async {
    final name = fileName.trim();
    if (name.isEmpty || name.length > maxFileNameLength) {
      throw const UploadException('The file name must be 1 to 255 characters.');
    }
    if (bytes.length > maxFileBytes) {
      throw const UploadException('Files over 100 MB are not supported yet.');
    }
    // Step 1: encrypt locally and wrap the file key for ourselves.
    final prepared =
        await (_prepare?.call(bytes, identityPublicKey) ??
            prepareUpload(
              bytes,
              identityPublicKey,
              fileCrypto: _fileCrypto,
              envelope: _envelope,
            ));
    final blob = prepared.blob;
    // Step 2: init.
    var target = await _api.init(
      UploadRequest(
          fileName: name,
          parentFolderId: parentFolderId,
          plaintextSizeBytes: bytes.length,
          encryptedSizeBytes: blob.length,
          ciphertextSha256: prepared.sha256,
          chunkCount: prepared.chunkCount,
          keyEnvelopes: [KeyEnvelope(recipientAccountId: accountId, encryptedDek: prepared.wrappedKey)])
    );
    final versionId = target.versionId;
    final blockSize = target.blockSizeBytes;
    if(blockSize <= 0){
      throw const UploadException('The server sent an invalid block size.');
    }
    final blockCount = (blob.length + blockSize -1) ~/ blockSize;
    if(blockCount != target.blockCount){
      throw const UploadException('The server expects a different file size.');
    }
    // Step 3: the blocks, keeping the URL fresh and the upload alive.
    var lastHearBeat = _clock();
    Future<void> keepAlive() async {
      if(_clock().isAfter(target.uploadUrlExpiresAt.subtract(urlRefreshMargin))){
        target = await _api.refreshUrl(versionId);
      }
      if(_clock().difference(lastHearBeat) >= heartbeatInterval){
        await _api.heartbeat(versionId);
        lastHearBeat = _clock();
      }
    }

    Future<void> toAzure(Future<void> Function() send) async {
      await keepAlive();
      try{
        await send();
      } on AzureUploadException catch(error){
        if(!error.isAuthorizationError) rethrow;
        target = await _api.refreshUrl(versionId);
        await send();
      }
    }
    final blockIds = <String>[];
    for(var index = 0;index < blockCount; index++){
      final start = index * blockSize;
      final end = start + blockSize < blob.length ? start + blockSize : blob.length;
      final id = AzureBlobUploader.blockId(index);
      await toAzure(
          () => _azure.putBlock(
              uploadUrl: target.uploadUrl,
              storageServiceVersion: target.storageServiceVersion,
              blockId: id,
              bytes: Uint8List.sublistView(blob,start,end)
          )
      );
      blockIds.add(id);
      onProgress?.call(end,blob.length);
    }
    await toAzure(
        () => _azure.commitBlockList(
            uploadUrl: target.uploadUrl,
            storageServiceVersion: target.storageServiceVersion,
            blockIds: blockIds
        )
    );

    // Steps 4 and 5: complete, then wait while the server checks the bytes.
    var state = await _api.complete(versionId);
    for(var polls = 0; state.status == UploadStatus.verifying && polls< maxPolls;polls++){
      await _wait(poolInterval);
      state = await _api.status(versionId);
    }
    switch(state.status){
      case UploadStatus.active:
        return UploadResult(
          resourceId: target.resourceId,
          versionId: versionId,
        );
      case UploadStatus.verifying:
        throw const UploadException('The server is still checking the file. Look again later.',);
      case UploadStatus.failed:
        throw const UploadException('The server found a size or checksum mismatch. Upload it again.',);
      case UploadStatus.pendingUpload:
      case UploadStatus.cleanupPending:
      case UploadStatus.cleaned:
      case UploadStatus.unknown:
        throw UploadException('The upload did not finish (status: ${state.status.name}).',);

    }
  }
}
