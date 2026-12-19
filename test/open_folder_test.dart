import 'package:file_picker/file_picker.dart';
import 'package:filerenamer/services/file_system_service.dart';
import 'package:filerenamer/state/rename_session.dart';
import 'package:filerenamer/ui/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  late _FakePicker picker;
  late _RecordingSession session;

  Future<void> openDialog(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    FilePicker.platform = picker = _FakePicker();
    session = _RecordingSession();
    await tester.pumpWidget(
      ChangeNotifierProvider<RenameSession>(
        create: (_) => session,
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await tester.tap(find.text('Open folder').first);
    await tester.pumpAndSettle();
    expect(find.text('Include subfolders'), findsOneWidget);
    expect(picker.opened, 0);
  }

  testWidgets('Cancel does not open the folder picker', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(picker.opened, 0);
    expect(session.added, isEmpty);
  });

  testWidgets('OK leaves subfolders out by default', (tester) async {
    await openDialog(tester);
    expect(find.textContaining('are ignored'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(picker.opened, 1);
    expect(session.added, [(r'C:\picked', false, false)]);
  });

  testWidgets('ticking the box includes subfolders', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text('Include subfolders'));
    await tester.pumpAndSettle();
    expect(find.textContaining('every folder inside it'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(session.added, [(r'C:\picked', true, false)]);
    expect(
      find.text('Found 1 file. Left out 2 hidden items.'),
      findsOneWidget,
    );
  });

  testWidgets('hidden files can be included', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text('Include hidden files'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(session.added, [(r'C:\picked', false, true)]);
  });
}

class _FakePicker extends FilePicker {
  int opened = 0;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async {
    opened++;
    return r'C:\picked';
  }
}

class _RecordingSession extends RenameSession {
  final List<(String, bool, bool)> added = [];

  @override
  Future<FolderListing> addFolder(
    String folder, {
    bool includeSubfolders = false,
    bool includeHidden = false,
  }) async {
    added.add((folder, includeSubfolders, includeHidden));
    return const FolderListing(
      paths: [r'C:\picked\a.txt'],
      hiddenItems: 2,
    );
  }
}
