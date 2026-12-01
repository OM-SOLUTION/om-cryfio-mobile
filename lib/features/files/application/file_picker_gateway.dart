import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';

/// A file the user chose to upload. Its content is read only when needed, so
/// its [size] can be checked first without loading a huge file.
final class PickedFile {
  const PickedFile({
    required this.name,
    required this.size,
    required this.readBytes,
  });

  final String name;

  /// In bytes, or null when the place the file comes from does not say (some
  /// cloud and document providers). [readBytes] then stops at the size limit.
  final int? size;

  /// Reads the whole file. It throws [FileTransferException] instead of reading
  /// past [FileTransferService.maxBytes], so a file of unknown size cannot fill
  /// the phone's memory.
  final Future<Uint8List> Function() readBytes;
}

/// How the app asks the user to choose a file. Tests use a fake.
abstract interface class FilePickerGateway {
  /// Null when the user cancels.
  Future<PickedFile?> pick();
}

/// Reads [stream] into one buffer, but gives up with [FileTransferException]
/// as soon as it would hold more than [limit] bytes.
Future<Uint8List> readWithLimit(Stream<List<int>> stream, int limit) async {
  final builder = BytesBuilder(copy: false);
  await for (final piece in stream) {
    if (builder.length + piece.length > limit) {
      throw const FileTransferException(
        'This version can only send files up to 50 MB.',
      );
    }
    builder.add(piece);
  }
  return builder.takeBytes();
}

/// The system's file chooser.
final class DeviceFilePicker implements FilePickerGateway {
  const DeviceFilePicker();

  @override
  Future<PickedFile?> pick() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    return PickedFile(
      name: file.name,
      size: await file.length(),
      readBytes: () =>
          readWithLimit(file.readAsByteStream(), FileTransferService.maxBytes),
    );
  }
}

final filePickerProvider = Provider<FilePickerGateway>(
  (ref) => const DeviceFilePicker(),
);
