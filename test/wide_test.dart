import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/screens/tab_page.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Брэд, 29.12.2026: на широком экране всё во всю ширину с небольшими полями.
void main() {
  Future<void> size(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
  }

  test('поля: телефон 20, широкое окно 4 %', () {
    expect(pageSide(390), 20);
    expect(pageSide(1900), 76);
  });

  testWidgets('каждый раздел от поля до поля', (tester) async {
    await size(tester, 1900);
    await tester.pumpWidget(LumenApp(store: MemoryBookStore()));
    await tester.pumpAndSettle();
    for (final tab in [AppTab.library, AppTab.catalog, AppTab.home]) {
      await tester.tap(find.bySemanticsLabel(tab.label).last);
      await tester.pumpAndSettle();
      final card = tester.getRect(find.byType(EmptyCard).first);
      expect((card.left, card.right), (76, 1824), reason: tab.label);
    }
  });

  testWidgets('профиль: три, две, одна колонка; карточки при этом те же', (tester) async {
    await size(tester, 1900);
    await tester.pumpWidget(LumenApp(store: MemoryBookStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(AppTab.profile.label).last);
    await tester.pumpAndSettle();
    double left(String text) => tester.getTopLeft(find.text(text).first).dx;
    expect(left('Стиль приложения'), greaterThan(left('Календарь чтения')));
    expect(left('Скорость'), greaterThan(left('Стиль приложения') + 300));
    final group = tester.element(find.text('Скорость'));
    await size(tester, 1100);
    expect((left('Скорость') - left('Стиль приложения')).abs(), lessThan(30));
    await size(tester, 600);
    expect((left('Скорость') - left('Календарь чтения')).abs(), lessThan(30));
    expect(tester.element(find.text('Скорость', skipOffstage: false)), same(group));
    expect(tester.takeException(), isNull);
  });
}
