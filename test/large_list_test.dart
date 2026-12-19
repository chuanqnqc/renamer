import 'package:filerenamer/state/rename_session.dart';
import 'package:filerenamer/ui/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('jumping through a huge list stays fast', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final session = RenameSession()
      ..addPaths([for (var i = 0; i < 12000; i++) 'E:\\many\\$i.txt']);
    await tester.pumpWidget(
      ChangeNotifierProvider<RenameSession>.value(
        value: session,
        child: const MaterialApp(home: HomePage()),
      ),
    );

    final lists = find.byType(ListView);
    expect(lists, findsNWidgets(2));
    final watch = Stopwatch()..start();
    for (var i = 0; i < 2; i++) {
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: lists.at(i),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      position.jumpTo(0);
      await tester.pump();
    }
    // This took minutes when every skipped row had to be laid out.
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });
}
