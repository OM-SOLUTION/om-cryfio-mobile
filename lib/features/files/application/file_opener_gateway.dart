import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// What happened when a file was handed to the system to be opened.
enum OpenOutcome {
  opened,

  /// No app on the phone opens this kind of file.
  noApp,
  failed,
}

/// How the app shows a decrypted file: it writes it to a temporary place and
/// hands it to whichever app opens that kind of file. Tests use a fake.
abstract interface class FileOpenerGateway {
  Future<OpenOutcome> open({required String name, required Uint8List bytes});

  /// Deletes every file written by [open]. Decrypted files do not stay on the
  /// phone (SC-04): this runs when the app starts and when the user signs out.
  Future<void> clear();
}

/// [FileOpenerGateway] over the phone's cache folder and its app chooser.
///
/// [cacheDirectory] and [launch] are what the phone provides (its cache folder
/// and the call that opens a file); tests give their own so nothing is really
/// opened.
final class DeviceFileOpener implements FileOpenerGateway {
  DeviceFileOpener({
    Future<Directory> Function()? cacheDirectory,
    Future<OpenResult> Function(String path)? launch,
  }) : _cacheDirectory = cacheDirectory ?? getTemporaryDirectory,
       _launch = launch ?? OpenFilex.open;

  static const _folderName = 'opened';

  final Future<Directory> Function() _cacheDirectory;
  final Future<OpenResult> Function(String path) _launch;

  Future<Directory> _root() async {
    final cache = await _cacheDirectory();
    return Directory('${cache.path}${Platform.pathSeparator}$_folderName');
  }

  /// A name safe to write to disk: no folders, no characters a file system
  /// refuses.
  static String safeFileName(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
        .trim();
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') return 'file';
    return cleaned.length > 200 ? cleaned.substring(0, 200) : cleaned;
  }

  @override
  Future<OpenOutcome> open({
    required String name,
    required Uint8List bytes,
  }) async {
    try {
      final root = await _root();
      // The folder is made on first use; createTemp needs it to exist.
      await root.create(recursive: true);
      // One folder per file, so two files with the same name do not collide.
      final folder = await root.createTemp('f');
      final file = File(
        '${folder.path}${Platform.pathSeparator}${safeFileName(name)}',
      );
      await file.writeAsBytes(bytes, flush: true);
      final result = await _launch(file.path);
      return switch (result.type) {
        ResultType.done => OpenOutcome.opened,
        ResultType.noAppToOpen => OpenOutcome.noApp,
        _ => OpenOutcome.failed,
      };
    } on FileSystemException {
      return OpenOutcome.failed;
    }
  }

  @override
  Future<void> clear() async {
    try {
      final root = await _root();
      if (await root.exists()) await root.delete(recursive: true);
    } on FileSystemException {
      // Nothing more can be done.
    }
  }
}

final fileOpenerProvider = Provider<FileOpenerGateway>(
  (ref) => DeviceFileOpener(),
);
