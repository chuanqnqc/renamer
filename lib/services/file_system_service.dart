import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

class RenameMapping {
  const RenameMapping({required this.fromPath, required this.toPath});

  final String fromPath;
  final String toPath;
}

class RenameBatchResult {
  const RenameBatchResult({
    required this.succeeded,
    required this.failed,
    this.stranded = const [],
  });

  final List<RenameMapping> succeeded;
  final List<RenameFailure> failed;

  /// Files that could be neither renamed nor put back, and so still sit under
  /// a temporary name ([RenameMapping.toPath]). Also counted in [failed].
  final List<RenameMapping> stranded;

  bool get ok => failed.isEmpty;
  int get successCount => succeeded.length;
  int get failureCount => failed.length;
}

class RenameFailure {
  const RenameFailure({required this.path, required this.message});

  final String path;
  final String message;
}

class FolderListing {
  const FolderListing({
    required this.paths,
    this.hiddenItems = 0,
    this.skippedFolders = 0,
  });

  final List<String> paths;

  /// Hidden files and folders that were left out.
  final int hiddenItems;

  /// Folders that could not be read, for example for lack of permission.
  final int skippedFolders;
}

/// Performs batch renames with a two-phase strategy to avoid Windows clobbering.
class FileSystemService {
  static const _tempPrefix = '.filerenamer_tmp_';

  /// Lists the files in [folder], then those of its subfolders if [recursive].
  ///
  /// Links are not followed, which also rules out endless loops.
  Future<FolderListing> listFiles(
    String folder, {
    bool recursive = false,
    bool includeHidden = false,
  }) async {
    final paths = <String>[];
    var hidden = 0;
    var skipped = 0;

    Future<void> visit(Directory dir) async {
      final files = <String>[];
      final subfolders = <Directory>[];
      try {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is! File && (entity is! Directory || !recursive)) {
            continue;
          }
          if (!includeHidden && _isHidden(entity.path)) {
            hidden++;
            continue;
          }
          if (entity is File) files.add(entity.path);
          if (entity is Directory) subfolders.add(entity);
        }
      } on FileSystemException {
        skipped++;
      }
      paths.addAll(files..sort());
      subfolders.sort((a, b) => a.path.compareTo(b.path));
      for (final subfolder in subfolders) {
        await visit(subfolder);
      }
    }

    await visit(Directory(folder));
    return FolderListing(
      paths: paths,
      hiddenItems: hidden,
      skippedFolders: skipped,
    );
  }

  /// Dot names, plus the system files Windows itself keeps in folders. Dart
  /// cannot read the Windows "hidden" attribute.
  bool _isHidden(String path) {
    final name = p.basename(path).toLowerCase();
    return name.startsWith('.') || name == 'desktop.ini' || name == 'thumbs.db';
  }

  /// Renames each `fromPath` basename to the matching `newNames` entry.
  ///
  /// Files that no longer exist are reported as failed and skipped. When names
  /// overlap (swaps, shifts) the remaining files succeed or fail as a group:
  /// any failure puts every file back under its original name.
  Future<RenameBatchResult> renameAll({
    required List<String> fromPaths,
    required List<String> newNames,
  }) async {
    assert(fromPaths.length == newNames.length);

    final plan = <_PlanItem>[];
    final failed = <RenameFailure>[];
    for (var i = 0; i < fromPaths.length; i++) {
      final from = p.normalize(fromPaths[i]);
      final to = p.normalize(p.join(p.dirname(from), newNames[i]));
      // Case-only changes still need a rename.
      if (from == to) continue;
      if (!pathExists(from)) {
        failed.add(
          RenameFailure(path: from, message: 'File no longer exists'),
        );
        continue;
      }
      plan.add(_PlanItem(from: from, to: to));
    }

    if (!_needsTwoPhase(plan)) {
      final succeeded = <RenameMapping>[];
      for (final item in plan) {
        try {
          await _moveWithoutOverwriting(item.from, item.to);
          succeeded.add(RenameMapping(fromPath: item.from, toPath: item.to));
        } catch (e) {
          failed.add(RenameFailure(path: item.from, message: _describe(e)));
        }
      }
      return RenameBatchResult(succeeded: succeeded, failed: failed);
    }

    final hops = [for (final item in plan) _Hop(item)];
    _Hop? active;
    try {
      // Phase 1: move to unique temps in the same directory.
      for (final hop in hops) {
        active = hop;
        await _moveHop(hop, _uniqueTempPath(hop.original));
      }
      // Phase 2: temps → final names.
      for (final hop in hops) {
        active = hop;
        await _moveHop(hop, hop.finalPath);
      }
    } catch (e) {
      failed.add(RenameFailure(path: active!.original, message: _describe(e)));
      await _rollBack(hops);
    }

    final failedPaths = {for (final f in failed) f.path};

    // Report where each file actually is, even if the rollback was incomplete.
    final succeeded = <RenameMapping>[];
    final stranded = <RenameMapping>[];
    for (final hop in hops) {
      final mapping =
          RenameMapping(fromPath: hop.original, toPath: hop.current);
      if (hop.current == hop.finalPath) {
        succeeded.add(mapping);
        failed.removeWhere((f) => f.path == hop.original);
        continue;
      }
      if (hop.current != hop.original) stranded.add(mapping);
      if (!failedPaths.contains(hop.original)) {
        failed.add(
          RenameFailure(
            path: hop.original,
            message: 'Not renamed because another file in the batch failed',
          ),
        );
      }
    }
    return RenameBatchResult(
      succeeded: succeeded,
      failed: failed,
      stranded: stranded,
    );
  }

  /// Whether anything (file, folder or link) occupies [path].
  bool pathExists(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  /// Whether [path] is a temporary name left behind by an interrupted rename.
  bool isTempPath(String path) => p.basename(path).startsWith(_tempPrefix);

  /// The raw disk rename. Overridden in tests to simulate locked files.
  Future<void> moveFile(String from, String to) => File(from).rename(to);

  /// [File.rename] silently replaces an existing target, so check first.
  Future<void> _moveWithoutOverwriting(String from, String to) async {
    final caseOnly = from.toLowerCase() == to.toLowerCase();
    if (!caseOnly && pathExists(to)) {
      throw FileSystemException('"${p.basename(to)}" already exists', to);
    }
    await moveFile(from, to);
  }

  Future<void> _moveHop(_Hop hop, String to) async {
    await _moveWithoutOverwriting(hop.current, to);
    hop.current = to;
  }

  String _describe(Object error) => error is FileSystemException
      ? error.osError?.message ?? error.message
      : '$error';

  bool _needsTwoPhase(List<_PlanItem> plan) {
    final sources = {
      for (final item in plan) item.from.toLowerCase(),
    };
    for (final item in plan) {
      final targetKey = item.to.toLowerCase();
      if (sources.contains(targetKey) &&
          item.from.toLowerCase() != targetKey) {
        return true;
      }
    }
    // Also use two-phase for any overlapping destination graph.
    final destinations = <String>{};
    for (final item in plan) {
      final key = item.to.toLowerCase();
      if (!destinations.add(key)) return true;
    }
    return false;
  }

  String _uniqueTempPath(String from) {
    final dir = p.dirname(from);
    final rand = Random();
    for (var attempt = 0; attempt < 20; attempt++) {
      final name =
          '$_tempPrefix${DateTime.now().microsecondsSinceEpoch}_${rand.nextInt(1 << 20)}';
      final candidate = p.join(dir, name);
      if (!File(candidate).existsSync() && !Directory(candidate).existsSync()) {
        return candidate;
      }
    }
    throw StateError('Could not allocate temp name near $from');
  }

  /// Best effort: a file that cannot be moved keeps its [_Hop.current] path.
  Future<void> _rollBack(List<_Hop> hops) async {
    // Vacate the final names first, since they may be other files' originals.
    for (final hop in hops) {
      if (hop.current != hop.finalPath) continue;
      try {
        await _moveHop(hop, _uniqueTempPath(hop.original));
      } catch (_) {}
    }
    for (final hop in hops) {
      if (hop.current == hop.original || hop.current == hop.finalPath) {
        continue;
      }
      try {
        await _moveHop(hop, hop.original);
      } catch (_) {}
    }
  }
}

class _PlanItem {
  const _PlanItem({required this.from, required this.to});
  final String from;
  final String to;
}

/// Tracks where a file is during a two-phase rename.
class _Hop {
  _Hop(_PlanItem item)
      : original = item.from,
        finalPath = item.to,
        current = item.from;

  final String original;
  final String finalPath;
  String current;
}
