import 'dart:convert';
import 'dart:typed_data';

import 'package:om_cryfio/core/crypto/file_crypto.dart';

/// The bytes stored in the cloud for one encrypted file (format v1):
///
///   "OMCF" | header length (4 bytes, big-endian) | header JSON |
///   chunk 0 ciphertext | chunk 0 tag (16) | chunk 1 ... | last chunk
///
/// The header is [FileHeader.toCanonicalBytes]. Chunk sizes follow from the
/// header's plainSize and chunkSize, so they are not stored.
abstract final class EncryptedFileFormat {
  static const magic = [0x4F, 0x4D, 0x43, 0x46];
  static const tagLength = 16;
  static const maxHeaderLength = 4096;

  static Uint8List encode(EncryptedFile file) {
    final header = file.header.toCanonicalBytes();
    final length = ByteData(4)..setUint32(0, header.length, Endian.big);
    final builder = BytesBuilder(copy: false)
      ..add(magic)
      ..add(length.buffer.asUint8List())
      ..add(header);
    for (final chunk in file.chunks) {
      builder
        ..add(chunk.ciphertext)
        ..add(chunk.tag);
    }
    return builder.toBytes();
  }

  /// Splits stored bytes back into a header and chunks. Throws a
  /// [FormatException] when anything is missing, extra or malformed.
  static EncryptedFile decode(List<int> input) {
    final bytes = input is Uint8List ? input : Uint8List.fromList(input);
    if (bytes.length < 8) {
      throw const FormatException('Encrypted file is too short.');
    }
    for (var i = 0; i < magic.length; i++) {
      if (bytes[i] != magic[i]) {
        throw const FormatException('Not an OM-Cryfio encrypted file.');
      }
    }
    final headerLength = ByteData.sublistView(bytes, 4, 8).getUint32(0);
    if (headerLength == 0 ||
        headerLength > maxHeaderLength ||
        8 + headerLength > bytes.length) {
      throw const FormatException('Invalid encrypted file header length.');
    }
    final headerBytes = Uint8List.sublistView(bytes, 8, 8 + headerLength);
    final header = _parseHeader(headerBytes);
    final chunkCount = header.plainSize == 0
        ? 1
        : (header.plainSize + header.chunkSize - 1) ~/ header.chunkSize;
    final chunks = <EncryptedChunk>[];
    var offset = 8 + headerLength;
    for (var index = 0; index < chunkCount; index++) {
      final remaining = header.plainSize - index * header.chunkSize;
      final plainLength = remaining < header.chunkSize
          ? remaining
          : header.chunkSize;
      final end = offset + plainLength + tagLength;
      if (end > bytes.length) {
        throw const FormatException('Encrypted file is truncated.');
      }
      chunks.add(
        EncryptedChunk(
          index: index,
          isFinal: index == chunkCount - 1,
          ciphertext: Uint8List.fromList(
            Uint8List.sublistView(bytes, offset, offset + plainLength),
          ),
          tag: Uint8List.fromList(
            Uint8List.sublistView(bytes, offset + plainLength, end),
          ),
        ),
      );
      offset = end;
    }
    if (offset != bytes.length) {
      throw const FormatException('Encrypted file has extra bytes.');
    }
    return EncryptedFile(header: header, chunks: List.unmodifiable(chunks));
  }

  static FileHeader _parseHeader(Uint8List headerBytes) {
    final Map<String, dynamic> json;
    try {
      json = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(headerBytes)) as Map,
      );
    } on Object {
      throw const FormatException('Invalid encrypted file header.');
    }
    if (json['format'] != 'om-cryfio-file' ||
        json['algorithm'] != 'AES-256-GCM') {
      throw const FormatException('Unsupported encrypted file format.');
    }
    final header = FileHeader(
      version: json['version'] as int,
      plainSize: json['plainSize'] as int,
      chunkSize: json['chunkSize'] as int,
      fileVersionId: _decode(json['fileVersionId']),
      noncePrefix: _decode(json['noncePrefix']),
    );
    if (header.plainSize < 0 || header.chunkSize <= 0) {
      throw const FormatException('Invalid encrypted file sizes.');
    }
    final canonical = header.toCanonicalBytes();
    if (canonical.length != headerBytes.length) {
      throw const FormatException('Encrypted file header is not canonical.');
    }
    for (var i = 0; i < canonical.length; i++) {
      if (canonical[i] != headerBytes[i]) {
        throw const FormatException('Encrypted file header is not canonical.');
      }
    }
    return header;
  }

  static Uint8List _decode(Object? value) {
    if (value is! String) {
      throw const FormatException('Invalid encrypted file header field.');
    }
    return Uint8List.fromList(base64Url.decode(base64Url.normalize(value)));
  }
}
