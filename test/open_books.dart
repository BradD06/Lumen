import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/shell/tabs.dart';

/// Вкладка «Библиотека»: полки.
Future<void> openLibrary(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsLabel(AppTab.library.label).last);
  await tester.pumpAndSettle();
}

/// «Библиотека» → «Карточки»: обложки всех книг.
Future<void> openBooks(WidgetTester tester) async {
  await openLibrary(tester);
  await tester.tap(find.text('Карточки'));
  await tester.pumpAndSettle();
}
