import 'dart:convert';
import 'dart:typed_data';

import 'package:om_cryfio/core/crypto/file_crypto.dart';

/// Turns an [EncryptedFile] into the bytes stored in the object store and
/// back. The stored object is everything needed to decrypt the file once the
/// key is known, and it is what the backend measures and hashes.
///
/// Layout:
///
///     "OMCF" (4) | container version (1) | header length (4, big endian) |
///     header (the canonical JSON of [FileHeader]) |
///     for each chunk: ciphertext | 16-byte tag
///
/// Chunk sizes are not stored: they follow from the header's plain size and
/// chunk size. The header is hashed into every chunk's AAD (see [FileCrypto]),
/// so changing it makes every chunk fail to open.
abstract final class FileContainer {
  static const containerVersion = 1;
  static const tagLength = 16;

  static const _magic = [0x4F, 0x4D, 0x43, 0x46]; // "OMCF"
  static const _prefixLength = 4 + 1 + 4;
  static const _maxHeaderLength = 1024;

  /// The size [encode] gives for [file], without building it.
  static int encodedLength(EncryptedFile file) {
    var total = _prefixLength + file.header.toCanonicalBytes().length;
    for (final chunk in file.chunks) {
      total += chunk.ciphertext.length + tagLength;
    }
    return total;
  }

  static Uint8List encode(EncryptedFile file) {
    final header = file.header.toCanonicalBytes();
    final out = BytesBuilder(copy: false)
      ..add(_magic)
      ..addByte(containerVersion)
      ..add(
        (ByteData(
          4,
        )..setUint32(0, header.length, Endian.big)).buffer.asUint8List(),
      )
      ..add(header);
    for (final chunk in file.chunks) {
      out
        ..add(chunk.ciphertext)
        ..add(chunk.tag);
    }
    return out.toBytes();
  }

  /// Reads [bytes] back into an [EncryptedFile]. Throws a [FormatException] if
  /// they are not exactly a container this version wrote: a wrong or cut-off
  /// file is refused here, before any decryption.
  static EncryptedFile decode(Uint8List bytes) {
    Never bad(String why) => throw FormatException('Not a valid file: $why.');

    if (bytes.length < _prefixLength) bad('too short');
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) bad('wrong marker');
    }
    if (bytes[4] != containerVersion) bad('unsupported version');

    final headerLength = ByteData.sublistView(
      bytes,
      5,
      9,
    ).getUint32(0, Endian.big);
    if (headerLength == 0 || headerLength > _maxHeaderLength) {
      bad('bad header size');
    }
    final headerEnd = _prefixLength + headerLength;
    if (bytes.length < headerEnd) bad('cut off in the header');

    final headerBytes = Uint8List.sublistView(bytes, _prefixLength, headerEnd);
    final FileHeader header;
    try {
      final decoded = jsonDecode(utf8.decode(headerBytes));
      if (decoded is! Map<String, dynamic>) bad('bad header');
      header = FileHeader.fromJson(decoded);
    } on FormatException {
      bad('bad header');
    }
    // Only the canonical form is accepted, since that is what was hashed.
    final canonical = header.toCanonicalBytes();
    if (canonical.length != headerBytes.length) bad('header is not canonical');
    for (var i = 0; i < canonical.length; i++) {
      if (canonical[i] != headerBytes[i]) bad('header is not canonical');
    }
    if (header.plainSize < 0 || header.chunkSize <= 0) bad('bad header values');

    final count = FileCrypto.chunkCountFor(
      plainSize: header.plainSize,
      chunkSize: header.chunkSize,
    );
    final chunks = <EncryptedChunk>[];
    var offset = headerEnd;
    for (var index = 0; index < count; index++) {
      final remaining = header.plainSize - index * header.chunkSize;
      final plainLength = remaining < header.chunkSize
          ? remaining
          : header.chunkSize;
      if (offset + plainLength + tagLength > bytes.length) {
        bad('cut off in chunk $index');
      }
      chunks.add(
        EncryptedChunk(
          index: index,
          isFinal: index == count - 1,
          ciphertext: Uint8List.sublistView(
            bytes,
            offset,
            offset + plainLength,
          ),
          tag: Uint8List.sublistView(
            bytes,
            offset + plainLength,
            offset + plainLength + tagLength,
          ),
        ),
      );
      offset += plainLength + tagLength;
    }
    if (offset != bytes.length) bad('extra bytes at the end');
    return EncryptedFile(header: header, chunks: List.unmodifiable(chunks));
  }
}
