import 'package:path/path.dart' as p;

/// A folder and file name, both lowercase.
typedef FileKey = ({String folder, String name});

/// A file selected for renaming.
class RenameFileItem {
  RenameFileItem({
    required this.path,
    String? originalName,
  }) : originalName = originalName ?? p.basename(path);

  /// Absolute path to the file on disk.
  final String path;

  /// Basename at the time the file was added (or last applied rename).
  final String originalName;

  late final String directory = p.dirname(path);

  /// Identifies this file regardless of letter case. Kept with the item
  /// because the preview needs it for every file on every edit.
  late final FileKey key =
      (folder: p.normalize(directory).toLowerCase(), name: _nameOf(path));

  static String _nameOf(String path) => p.basename(path).toLowerCase();

  RenameFileItem copyWith({String? path, String? originalName}) {
    return RenameFileItem(
      path: path ?? this.path,
      originalName: originalName ?? this.originalName,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RenameFileItem &&
          runtimeType == other.runtimeType &&
          path == other.path &&
          originalName == other.originalName;

  @override
  int get hashCode => Object.hash(path, originalName);
}
