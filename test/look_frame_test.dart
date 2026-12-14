import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumen/library/book_look_sheet.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:material_ui/material_ui.dart';

/// Окно рамки на картинке 1000×800: возвращает вид после «Готово».
Future<BookLook?> _frame(
  WidgetTester tester, {
  required bool cover,
  required Future<void> Function() edit,
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final dir = Directory.systemTemp.createTempSync('lumen_frame');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/p.png')
    ..writeAsBytesSync(img.encodePng(img.Image(width: 1000, height: 800)));
  final book = parsePlainText('Глава 1\n\nТекст.', title: 'Книга').toBook('b1');
  BookLook? result;
  var done = false;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<BookLook>(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    body: SpineCropEditor(
                      book: book,
                      look: const BookLook(cover: CoverSource.picture, coverPicture: 'p.png'),
                      path: file.path,
                      pick: () async => null,
                      cover: cover,
                    ),
                  ),
                ),
              );
              done = true;
            },
            child: const Text('открыть'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('открыть'));
  await tester.pumpAndSettle();
  // Картинка читается с диска.
  for (var i = 0; i < 20 && find.byType(TextField).evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
  await edit();
  await tester.tap(find.text('Готово'));
  await tester.pumpAndSettle();
  expect(done, isTrue);
  return result;
}

void main() {
  testWidgets('обложка: ширина рамки числом, высота следом в 2:3', (tester) async {
    final look = await _frame(
      tester,
      cover: true,
      edit: () async {
        // Сначала самая большая рамка 2:3 во всю высоту: 533 × 800.
        expect(find.text('533'), findsOneWidget);
        expect(find.text('800'), findsOneWidget);
        await tester.enterText(find.text('533'), '400');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text('600'), findsOneWidget);
      },
    );
    final c = look!.coverCrop!;
    expect((c[2] - c[0]) * 1000, closeTo(400, 1));
    expect((c[3] - c[1]) * 800, closeTo(600, 1));
    expect(look.spineCrop, isNull);
  });

  testWidgets('корешок: ширина и высота рамки задаются отдельно', (tester) async {
    final look = await _frame(
      tester,
      cover: false,
      edit: () async {
        final fields = find.byType(TextField);
        await tester.enterText(fields.first, '90');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        await tester.enterText(fields.last, '500');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      },
    );
    final c = look!.spineCrop!;
    expect((c[2] - c[0]) * 1000, closeTo(90, 1));
    expect((c[3] - c[1]) * 800, closeTo(500, 1));
    expect(look.spineAspect, closeTo(90 / 500, .01));
  });
}
