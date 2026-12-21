import 'package:flutter_test/flutter_test.dart';

/// С главной — в раздел «Книги» (сетка обложек всех книг).
Future<void> openBooks(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final row = find.text('Книги');
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}
