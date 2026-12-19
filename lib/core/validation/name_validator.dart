import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/preview_row.dart';
import '../models/rename_file.dart';

/// Validates preview names for emptiness, illegal characters, and collisions.
class NameValidator {
  static final RegExp _illegal = RegExp(r'[<>:"/\\|?*\x00-\x1F]');

  /// Device names Windows reserves, with or without an extension.
  static final RegExp _reserved = RegExp(
    r'^(CON|PRN|AUX|NUL|CONIN\$|CONOUT\$|(COM|LPT)[1-9¹²³]) *(\.|$)',
    caseSensitive: false,
  );

  final Map<String, Set<String>> _namesByFolder = {};

  /// Drops remembered folder contents, so the next check rereads the disk.
  void forgetDisk() => _namesByFolder.clear();

  /// Returns a parallel list of error messages (null when valid).
  ///
  /// Each folder is read once and then remembered until [forgetDisk], which
  /// keeps repeated checks of large batches fast.
  List<String?> validate({
    required List<RenameFileItem> files,
    required List<String> newNames,
    bool checkDisk = true,
  }) {
    assert(files.length == newNames.length);

    final errors = List<String?>.filled(files.length, null);
    final targetBuckets = <FileKey, List<int>>{};

    for (var i = 0; i < files.length; i++) {
      final name = newNames[i];
      final intrinsic = _intrinsicError(name);
      if (intrinsic != null) {
        errors[i] = intrinsic;
        continue;
      }

      (targetBuckets[_targetKey(files[i], name)] ??= []).add(i);
    }

    for (final indexes in targetBuckets.values) {
      if (indexes.length < 2) continue;
      for (final i in indexes) {
        errors[i] ??= 'Duplicate target name';
      }
    }

    if (checkDisk) {
      final indexByKey = {
        for (var i = 0; i < files.length; i++) files[i].key: i,
      };
      for (var i = 0; i < files.length; i++) {
        if (errors[i] != null) continue;
        final file = files[i];
        final newName = newNames[i];
        if (newName == file.originalName) continue;

        final target = _targetKey(file, newName);
        if (target == file.key) continue;
        if (!_namesIn(file).contains(_diskName(newName))) continue;

        final occupant = indexByKey[target];
        final occupantLeaving = occupant != null &&
            newNames[occupant] != files[occupant].originalName;
        if (!occupantLeaving) {
          errors[i] = 'File already exists';
        }
      }
    }

    return errors;
  }

  FileKey _targetKey(RenameFileItem file, String newName) =>
      (folder: file.key.folder, name: newName.toLowerCase());

  /// Names that differ only by case are separate files on Linux.
  String _diskName(String name) =>
      Platform.isLinux ? name : name.toLowerCase();

  /// Names of everything in the same folder as [file].
  Set<String> _namesIn(RenameFileItem file) =>
      _namesByFolder[file.directory] ??= _readNames(file.directory);

  Set<String> _readNames(String folder) {
    try {
      return {
        for (final entity in Directory(folder).listSync(followLinks: false))
          _diskName(p.basename(entity.path)),
      };
    } on FileSystemException {
      // Unreadable or missing. Renaming still refuses to overwrite a file.
      return const {};
    }
  }

  String? _intrinsicError(String name) {
    if (name.isEmpty) return 'Name is empty';
    if (name == '.' || name == '..') return 'Invalid name';
    if (_illegal.hasMatch(name)) return 'Contains illegal characters';
    if (name.endsWith(' ') || name.endsWith('.')) {
      return 'Cannot end with space or period';
    }
    if (_reserved.hasMatch(name)) return 'Reserved by Windows';
    return null;
  }

  List<PreviewRow> annotate(List<PreviewRow> rows, {bool checkDisk = true}) {
    final errors = validate(
      files: rows.map((r) => r.file).toList(growable: false),
      newNames: rows.map((r) => r.newName).toList(growable: false),
      checkDisk: checkDisk,
    );
    return [
      for (var i = 0; i < rows.length; i++)
        PreviewRow(
          file: rows[i].file,
          newName: rows[i].newName,
          error: errors[i],
        ),
    ];
  }
}
