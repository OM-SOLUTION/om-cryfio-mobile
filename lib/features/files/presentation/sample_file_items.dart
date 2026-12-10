import 'package:om_cryfio/features/files/data/files_repository.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/features/files/presentation/edge_case_items.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';

// Static rows for layout work; replaced by real data later. A file's kind comes
// from its name, so the many extensions below show how each type looks: known
// ones get their kind's color, anything else gets the generic icon with its own
// extension and color. Times are relative to when the app starts, so "Today"
// and "Yesterday" always show.
const _amina = Collaborator('Amina Rahal');
const _youssef = Collaborator('Youssef Berrada');
const _sara = Collaborator('Sara Idrissi');
const _omar = Collaborator('Omar Tazi');
const _lina = Collaborator('Lina Chraibi');

FileActivity _did(FileActivityKind kind, Duration ago) =>
    FileActivity(kind, DateTime.now().subtract(ago));

List<FileItem> sampleFileItems() => [
  FileItem(
    name: 'Documents',
    kind: FileKind.folder,
    details: '12 files',
    activity: _did(FileActivityKind.edited, const Duration(minutes: 25)),
    collaborators: const [_amina, _youssef],
  ),
  FileItem(
    name: 'Photos',
    kind: FileKind.folder,
    details: '48 files',
    activity: _did(FileActivityKind.shared, const Duration(days: 1, hours: 2)),
    collaborators: const [_sara, _omar, _lina, _amina, _youssef],
  ),
  FileItem.file(
    name: 'Contract.pdf',
    details: '1.2 MB',
    activity: _did(FileActivityKind.edited, const Duration(minutes: 40)),
    collaborators: const [_amina, _omar, _sara],
  ),
  FileItem.file(
    name: 'Holiday.jpg',
    details: '3.4 MB',
    activity: _did(FileActivityKind.shared, const Duration(days: 1)),
    collaborators: const [_lina],
  ),
  FileItem.file(
    name: 'Notes.txt',
    details: '4 KB',
    activity: _did(FileActivityKind.renamed, const Duration(days: 3)),
    favorite: true,
  ),
  FileItem.file(
    name: 'Backup.zip',
    details: '220 MB',
    activity: _did(FileActivityKind.uploaded, const Duration(days: 9)),
  ),
  FileItem.file(
    name: 'Report.docx',
    details: '86 KB',
    activity: _did(FileActivityKind.edited, const Duration(hours: 3)),
    collaborators: const [_youssef, _sara],
  ),
  FileItem.file(
    name: 'Budget.xlsx',
    details: '54 KB',
    activity: _did(FileActivityKind.edited, const Duration(days: 1, hours: 5)),
    collaborators: const [_omar],
  ),
  FileItem.file(
    name: 'Slides.pptx',
    details: '12 MB',
    activity: _did(FileActivityKind.moved, const Duration(days: 8)),
    collaborators: const [_amina, _lina, _sara, _omar],
  ),
  FileItem.file(
    name: 'Setup.apk',
    details: '48 MB',
    activity: _did(FileActivityKind.downloaded, const Duration(days: 15)),
  ),
  FileItem.file(
    name: 'config.json',
    details: '2 KB',
    activity: _did(FileActivityKind.edited, const Duration(hours: 1)),
  ),
  FileItem.file(
    name: 'Movie.mkv',
    details: '1.4 GB',
    activity: _did(FileActivityKind.uploaded, const Duration(days: 40)),
    collaborators: const [_youssef],
  ),
  FileItem.file(
    name: 'Song.flac',
    details: '32 MB',
    activity: _did(FileActivityKind.downloaded, const Duration(days: 33)),
  ),
  FileItem.file(
    name: 'ubuntu.torrent',
    details: '18 KB',
    activity: _did(FileActivityKind.uploaded, const Duration(days: 4)),
  ),
  FileItem.file(
    name: 'Disk.iso',
    details: '4.7 GB',
    activity: _did(FileActivityKind.uploaded, const Duration(days: 45)),
  ),
  FileItem.file(
    name: 'Data.sqlite3',
    details: '2.1 MB',
    activity: _did(FileActivityKind.edited, const Duration(days: 1, hours: 8)),
    collaborators: const [_sara, _amina],
  ),
  FileItem.file(
    name: 'README',
    details: '1 KB',
    activity: _did(FileActivityKind.edited, const Duration(days: 10)),
  ),
  // After the normal samples: the smallest and largest of everything, to see
  // the layouts at their limits.
  ...edgeCaseItems(),
];

/// A [FilesRepository] over the sample rows above, in memory: for tests and for
/// looking at the layouts without a backend. Folders it creates are added to
/// the list.
class SampleFilesRepository implements FilesRepository {
  SampleFilesRepository() : _items = sampleFileItems();

  final List<FileItem> _items;

  @override
  Future<List<FileItem>> list({String? parentFolderId}) async =>
      List.unmodifiable(_items);

  @override
  Future<FileItem> createFolder({
    required String name,
    String? parentFolderId,
  }) async {
    final folder = FileItem(
      name: name,
      kind: FileKind.folder,
      details: '',
      activity: FileActivity(FileActivityKind.created, DateTime.now()),
    );
    _items.insert(0, folder);
    return folder;
  }

  /// Renames the item with [id]. The samples have no id, so the app never
  /// gets here with them (renaming one says "Coming soon").
  @override
  Future<void> rename({required String id, required String name}) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final old = _items[index];
    _items[index] = FileItem(
      id: old.id,
      name: name,
      kind: old.isFolder ? FileKind.folder : fileKindForName(name),
      details: old.details,
      activity: old.activity,
      collaborators: old.collaborators,
      favorite: old.favorite,
    );
  }
}
