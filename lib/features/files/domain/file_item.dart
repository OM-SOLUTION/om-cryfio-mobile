import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';

/// A file or folder as the Files screens show it.
class FileItem {
  const FileItem({
    this.id,
    this.parentId,
    required this.name,
    required this.kind,
    required this.details,
    this.activity,
    this.collaborators = const [],
    this.favorite = false,
  });

  /// A file (not a folder), whose kind is worked out from its name.
  factory FileItem.file({
    String? id,
    String? parentId,
    required String name,
    required String details,
    FileActivity? activity,
    List<Collaborator> collaborators = const [],
    bool favorite = false,
  }) {
    return FileItem(
      id: id,
      parentId: parentId,
      name: name,
      kind: fileKindForName(name),
      details: details,
      activity: activity,
      collaborators: collaborators,
      favorite: favorite,
    );
  }

  /// The backend's id. Sample items have none.
  final String? id;

  /// The id of the folder it is in, or null at the top level (and for sample
  /// items).
  final String? parentId;

  final String name;
  final FileKind kind;

  /// A file's size such as "1.2 MB", or "12 files" for a folder.
  final String details;

  /// The last thing done to it and when, if known.
  final FileActivity? activity;

  /// The people who have some kind of access, apart from the owner.
  final List<Collaborator> collaborators;
  final bool favorite;

  /// The same item with other people having access.
  FileItem copyWith({List<Collaborator>? collaborators}) => FileItem(
    id: id,
    parentId: parentId,
    name: name,
    kind: kind,
    details: details,
    activity: activity,
    collaborators: collaborators ?? this.collaborators,
    favorite: favorite,
  );

  bool get isFolder => kind == FileKind.folder;
  bool get shared => collaborators.isNotEmpty;
}
