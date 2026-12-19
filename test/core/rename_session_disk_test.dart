import 'dart:io';

import 'package:filerenamer/core/models/preview_row.dart';
import 'package:filerenamer/core/models/rename_rule.dart';
import 'package:filerenamer/core/models/undo_batch.dart';
import 'package:filerenamer/core/validation/name_validator.dart';
import 'package:filerenamer/services/file_system_service.dart';
import 'package:filerenamer/services/undo_store.dart';
import 'package:filerenamer/state/rename_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  late _MemoryUndoStore undo;
  late _LockingFileSystem disk;
  late _CountingValidator validator;
  late RenameSession session;

  String at(String name) => p.join(dir.path, name);

  /// Creates files whose content is their original name, and lists them.
  void addFiles(List<String> names) {
    for (final name in names) {
      File(at(name)).writeAsStringSync(name);
    }
    session.addPaths(names.map(at));
  }

  Map<String, String> contents() => {
        for (final f in dir.listSync().whereType<File>())
          p.basename(f.path): f.readAsStringSync(),
      };

  Map<String, String> originals(List<String> names) =>
      {for (final n in names) n: n};

  setUp(() {
    dir = Directory.systemTemp.createTempSync('filerenamer_session_');
    undo = _MemoryUndoStore();
    disk = _LockingFileSystem();
    validator = _CountingValidator();
    session = RenameSession(
      fileSystem: disk,
      undoStore: undo,
      validator: validator,
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// Numbers stems: with start 2, "1.txt" → "2.txt", "2.txt" → "3.txt".
  void shiftRules() => session
    ..addRule(ClearNameRule(id: 'clear'))
    ..addRule(NumberingRule(id: 'num', start: 2, separator: ''));

  test('apply then undo restores names and clears the record', () async {
    addFiles(['1.txt', '2.txt']);
    shiftRules();

    expect((await session.applyRenames())!.ok, isTrue);
    expect(contents(), {'2.txt': '1.txt', '3.txt': '2.txt'});

    expect((await session.undoLast())!.ok, isTrue);
    expect(contents(), originals(['1.txt', '2.txt']));
    expect(session.files.map((f) => f.originalName), ['1.txt', '2.txt']);
    expect(session.canUndo, isFalse);
    expect(undo.saved, isNull);
  });

  test('retrying a partial undo restores only the remaining files', () async {
    addFiles(['a.txt', 'b.txt', 'c.txt']);
    session.addRule(PrefixRule(id: '1', prefix: 'new_'));
    await session.applyRenames();

    disk.locked = {'b.txt'};
    final first = await session.undoLast();
    expect(first!.successCount, 2);
    expect(first.failureCount, 1);
    expect(session.undoCount, 1);
    expect(undo.saved!.mappings.single.fromPath, at('b.txt'));

    disk.locked = {};
    expect((await session.undoLast())!.ok, isTrue);
    expect(contents(), originals(['a.txt', 'b.txt', 'c.txt']));
    expect(session.canUndo, isFalse);
  });

  test('undo skips files the user already renamed back', () async {
    addFiles(['a.txt', 'b.txt']);
    session.addRule(PrefixRule(id: '1', prefix: 'new_'));
    await session.applyRenames();
    File(at('new_a.txt')).renameSync(at('a.txt'));

    expect((await session.undoLast())!.ok, isTrue);
    expect(contents(), originals(['a.txt', 'b.txt']));
    expect(session.canUndo, isFalse);
  });

  test('undo recovers files left under a temporary name', () async {
    addFiles(['1.txt', '2.txt']);
    shiftRules();
    disk.locked = {'1.txt', '2.txt', '3.txt'};

    final result = await session.applyRenames();
    expect(result!.stranded, hasLength(2));
    expect(undo.saved!.mappings, hasLength(2));

    // A later batch must not discard the only record of those names.
    disk.locked = {};
    session
      ..clearFiles()
      ..clearRules()
      ..addRule(PrefixRule(id: '1', prefix: 'new_'));
    addFiles(['other.txt']);
    await session.applyRenames();
    expect(session.undoCount, 3);

    expect((await session.undoLast())!.ok, isTrue);
    expect(contents(), originals(['1.txt', '2.txt', 'other.txt']));
  });

  test('preview is computed once until files or rules change', () {
    addFiles(['a.txt']);
    final rule = PrefixRule(id: '1', prefix: 'x_');
    session.addRule(rule);
    validator.calls = 0;

    void redraw() {
      session.preview;
      session.canApply;
      session.hasPreviewErrors;
      session.changeCount;
    }

    redraw();
    redraw();
    expect(validator.calls, 1);

    rule.prefix = 'y_';
    session.touchRules();
    redraw();
    expect(session.preview.single.newName, 'y_a.txt');
    expect(validator.calls, 2);
  });

  test('apply rechecks the disk and refuses a new collision', () async {
    addFiles(['a.txt']);
    session.addRule(PrefixRule(id: '1', prefix: 'x_'));
    expect(session.canApply, isTrue);
    File(at('x_a.txt')).writeAsStringSync('precious');

    expect(await session.applyRenames(), isNull);
    expect(session.statusMessage, startsWith('Nothing renamed'));
    expect(contents(), {'a.txt': 'a.txt', 'x_a.txt': 'precious'});
  });
}

class _MemoryUndoStore extends UndoStore {
  UndoBatch? saved;

  @override
  Future<UndoBatch?> load() async => saved;

  @override
  Future<void> save(UndoBatch batch) async => saved = batch;

  @override
  Future<void> clear() async => saved = null;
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

class _CountingValidator extends NameValidator {
  int calls = 0;

  @override
  List<PreviewRow> annotate(List<PreviewRow> rows, {bool checkDisk = true}) {
    calls++;
    return super.annotate(rows, checkDisk: checkDisk);
  }
}
