import 'dart:io';

import 'package:filerenamer/services/file_system_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  final service = FileSystemService();

  test('renames files and supports swaps via two-phase', () async {
    final dir = Directory.systemTemp.createTempSync('filerenamer_fs_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    final a = File(p.join(dir.path, 'a.txt'))..writeAsStringSync('A');
    final b = File(p.join(dir.path, 'b.txt'))..writeAsStringSync('B');
    final c = File(p.join(dir.path, 'c.txt'))..writeAsStringSync('C');

    final result = await service.renameAll(
      fromPaths: [a.path, b.path, c.path],
      newNames: ['b.txt', 'a.txt', 'c_renamed.txt'],
    );

    expect(result.ok, isTrue);
    expect(File(p.join(dir.path, 'a.txt')).readAsStringSync(), 'B');
    expect(File(p.join(dir.path, 'b.txt')).readAsStringSync(), 'A');
    expect(File(p.join(dir.path, 'c_renamed.txt')).readAsStringSync(), 'C');
    expect(File(p.join(dir.path, 'c.txt')).existsSync(), isFalse);
  });

  late Directory dir;

  /// Creates files whose content is their original name.
  String create(String name) {
    final file = File(p.join(dir.path, name))..writeAsStringSync(name);
    return file.path;
  }

  Map<String, String> contents() => {
        for (final f in dir.listSync().whereType<File>())
          p.basename(f.path): f.readAsStringSync(),
      };

  setUp(() => dir = Directory.systemTemp.createTempSync('filerenamer_fs_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('lists subfolder files only when asked', () async {
    Directory(p.join(dir.path, 'sub', 'deep')).createSync(recursive: true);
    Directory(p.join(dir.path, 'empty')).createSync();
    create('b.txt');
    create('a.txt');
    create(p.join('sub', 'c.txt'));
    create(p.join('sub', 'deep', 'd.txt'));

    Future<List<String>> list({required bool recursive}) async {
      final listing = await service.listFiles(dir.path, recursive: recursive);
      expect(listing.skippedFolders, 0);
      return [
        for (final path in listing.paths) p.relative(path, from: dir.path),
      ];
    }

    expect(await list(recursive: false), ['a.txt', 'b.txt']);
    expect(await list(recursive: true), [
      'a.txt',
      'b.txt',
      p.join('sub', 'c.txt'),
      p.join('sub', 'deep', 'd.txt'),
    ]);
  });

  test('leaves out hidden items unless asked', () async {
    Directory(p.join(dir.path, '.git', 'sub')).createSync(recursive: true);
    create('a.txt');
    create('.lock');
    create('Desktop.ini');
    create(p.join('.git', 'sub', 'b.txt'));

    final normal = await service.listFiles(dir.path, recursive: true);
    expect(normal.paths.map(p.basename), ['a.txt']);
    expect(normal.hiddenItems, 3);

    final all = await service.listFiles(
      dir.path,
      recursive: true,
      includeHidden: true,
    );
    expect(all.paths, hasLength(4));
    expect(all.hiddenItems, 0);
  });

  test('counts a folder that cannot be read', () async {
    final listing = await service.listFiles(p.join(dir.path, 'missing'));
    expect(listing.paths, isEmpty);
    expect(listing.skippedFolders, 1);
  });

  test('never overwrites an existing file', () async {
    final a = create('a.txt');
    create('taken.txt');

    final result =
        await service.renameAll(fromPaths: [a], newNames: ['taken.txt']);

    expect(result.succeeded, isEmpty);
    expect(result.failed.single.message, contains('already exists'));
    expect(contents(), {'a.txt': 'a.txt', 'taken.txt': 'taken.txt'});
  });

  test('second-phase failure puts every file back', () async {
    final paths = [create('a.txt'), create('b.txt'), create('c.txt')];
    create('taken.txt');

    final result = await service.renameAll(
      fromPaths: paths,
      newNames: ['b.txt', 'a.txt', 'taken.txt'],
    );

    expect(result.succeeded, isEmpty);
    expect(result.stranded, isEmpty);
    expect(result.failureCount, 3);
    expect(contents(), {
      for (final n in ['a.txt', 'b.txt', 'c.txt', 'taken.txt']) n: n,
    });
  });

  test('reports files that cannot be put back', () async {
    final a = create('a.txt');
    final b = create('b.txt');
    final locked = _LockingFileSystem()..locked = {'a.txt', 'b.txt'};

    final result = await locked.renameAll(
      fromPaths: [a, b],
      newNames: ['b.txt', 'a.txt'],
    );

    expect(result.succeeded, isEmpty);
    expect(result.stranded.map((m) => m.fromPath), [a, b]);
    for (final m in result.stranded) {
      expect(locked.isTempPath(m.toPath), isTrue);
      expect(File(m.toPath).readAsStringSync(), p.basename(m.fromPath));
    }
  });

  test('a missing file does not hold back an overlapping batch', () async {
    final a = create('a.txt');
    final result = await service.renameAll(
      fromPaths: [a, p.join(dir.path, 'b.txt')],
      newNames: ['b.txt', 'a.txt'],
    );
    expect(result.successCount, 1);
    expect(result.failed.single.message, 'File no longer exists');
    expect(contents(), {'b.txt': 'a.txt'});
  });
}

/// Refuses renames to any basename in [locked].
class _LockingFileSystem extends FileSystemService {
  Set<String> locked = {};

  @override
  Future<void> moveFile(String from, String to) {
    if (locked.contains(p.basename(to))) {
      throw FileSystemException('locked', to);
    }
    return super.moveFile(from, to);
  }
}
