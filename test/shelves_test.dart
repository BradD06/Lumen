import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/reader/full_player.dart';
import 'package:lumen/reading/reader_controls.dart';
import 'package:lumen/library/book_look_art.dart' show BookSpine;
import 'package:image/image.dart' as img;
import 'package:lumen/library/book_cover.dart';
import 'package:lumen/shelves/figure.dart';
import 'package:lumen/shelves/hang_art.dart';
import 'package:lumen/shelves/group_sheets.dart';
import 'package:lumen/shelves/plaque_art.dart';
import 'package:lumen/shelves/shelf_art.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'open_books.dart';

void main() {
  Future<MemoryBookStore> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = MemoryBookStore();
    await store.save(
      parsePlainText(
        'Глава 1\n\nНочь была тиха.\n\nГлава 2\n\nНаступило утро.',
        title: 'Тихая ночь',
      ).toBook('b1', addedAt: DateTime(2026, 12, 1)),
    );
    return store;
  }

  testWidgets('полка видна на главной, открывается и украшается предметом', (tester) async {
    final store = await phone(tester);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'На лето',
        wood: ShelfWood.oak,
        wall: ShelfWall.warm,
        items: [ShelfItem.book('b1')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('На лето'), findsOneWidget);

    await tester.tap(find.text('На лето'));
    await tester.pumpAndSettle();
    expect(find.text('1 книга · Дуб'), findsOneWidget);

    await tester.tap(find.text('Украсить'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Растение'));
    await tester.pumpAndSettle();
    final shelf = (await store.watchShelves().first).single;
    expect(shelf.items, [const ShelfItem.book('b1'), const ShelfItem.decor(Decor.plant)]);

    // Вид полки: дерево; стену больше не выбирают.
    await tester.tap(find.text('Полка'));
    await tester.pumpAndSettle();
    expect(find.text('Стена'), findsNothing);
    await tester.tap(find.text('Графит'));
    await tester.pumpAndSettle();
    expect((await store.watchShelves().first).single.wood, ShelfWood.graphite);
  });

  testWidgets('главная: книги без полки стоят внизу; раздел «Книги» переключается на список', (
    tester,
  ) async {
    final store = await phone(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Без полки'), findsOneWidget);
    expect(find.text('Недавно добавлены'), findsNothing);

    await openBooks(tester);
    expect(find.text('Без полки'), findsNothing);
    await tester.tap(find.byTooltip('Вид книг: Обложки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Список'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Вид книг: Список'), findsOneWidget);
    expect(find.bySemanticsLabel('Тихая ночь'), findsOneWidget);

    await tester.tap(find.text('‹ Главная'));
    await tester.pumpAndSettle();
    expect(find.text('Без полки'), findsOneWidget);
  });

  testWidgets('из раздела главная возвращается на то же место прокрутки', (tester) async {
    final store = await phone(tester);
    for (var i = 0; i < 4; i++) {
      await store.saveShelf(
        Shelf(id: 's$i', name: 'Полка $i', position: i, items: const [ShelfItem.book('b1')]),
      );
    }
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Авторы'));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('Авторы')).dy;
    await tester.tap(find.text('Авторы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('‹ Главная'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Авторы')).dy, before);
  });

  testWidgets('главная: на ней все полки, первой — выбранная', (tester) async {
    final store = await phone(tester);
    await store.saveShelf(const Shelf(id: 's1', name: 'На лето', items: [ShelfItem.book('b1')]));
    await store.saveShelf(
      const Shelf(
        id: 's2',
        name: 'Любимое',
        position: 1,
        onHome: true,
        items: [ShelfItem.book('b1')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Любимое')).dy,
      lessThan(tester.getTopLeft(find.text('На лето')).dy),
    );
  });

  testWidgets('названия полок скрываются в настройках, полку открывает долгое нажатие', (
    tester,
  ) async {
    final store = await phone(tester);
    await store.saveShelf(const Shelf(id: 's1', name: 'На лето', items: [ShelfItem.book('b1')]));
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('На лето'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(AppTab.profile.label));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Названия полок на главной'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Названия полок на главной'));
    await tester.tap(find.bySemanticsLabel(AppTab.home.label));
    await tester.pumpAndSettle();
    expect(find.text('На лето'), findsNothing);

    // Пустое место на полке справа от книг.
    await tester.longPressAt(
      tester.getTopRight(find.byType(ShelfArt).first) + const Offset(-20, 20),
    );
    await tester.pumpAndSettle();
    expect(find.text('На лето'), findsOneWidget);
    expect(find.text('Украсить'), findsOneWidget);
  });

  testWidgets('таблички групп одной высоты, украшения — за книгами', (tester) async {
    const shelf = Shelf(
      id: 's1',
      name: 'Полка',
      items: [
        ShelfItem.book('b1', group: 'a'),
        ShelfItem.book('b2', group: 'b'),
      ],
      groups: [
        ShelfGroup(id: 'a', name: 'Раз', size: .2),
        ShelfGroup(id: 'b', name: 'Два', size: .9),
      ],
      hangs: [ShelfHang(id: 'h', kind: HangKind.ivy, row: -1, x: 0, length: 1, sag: 1)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShelfArt(
            shelf: shelf,
            things: [for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item)],
          ),
        ),
      ),
    );
    final sizes = [for (final e in find.byType(Plaque).evaluate()) e.size!.height];
    expect(sizes.first, sizes.last);
    // Что в дереве раньше, то нарисовано ниже.
    final order = [
      for (final w in tester.allWidgets)
        if (w is HangArt || w is BookSpine) w.runtimeType,
    ];
    expect(order.first, HangArt);
  });

  testWidgets('«Читать» открывает книгу страницами; касание посередине — панель как под голосом', (
    tester,
  ) async {
    final store = await phone(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);

    await tester.longPress(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Читать'));
    await tester.pumpAndSettle();
    // Ничего лишнего: внизу только глава и номер страницы.
    expect(find.text('1 из 1'), findsOneWidget);
    expect(find.byTooltip('Главы').hitTestable(), findsNothing);

    // Касание посередине — шапка как под голосом, а внизу вместо плеера настройки читалки.
    await tester.tapAt(tester.view.physicalSize.center(Offset.zero) / 3);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Главы').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Слушать отсюда').hitTestable(), findsOneWidget);
    expect(find.byType(ReaderSettingsPanel), findsOneWidget);
    expect(find.byType(TextPlayerPanel), findsNothing);
    expect(find.text('Стр. 1 из 1'), findsOneWidget);
    // Переключатель режима стоит там же, где «Читать страницами» под голосом: слева от «⋯».
    final more = tester.getRect(find.byTooltip('Главы'));
    final listen = tester.getRect(find.byTooltip('Слушать отсюда'));
    expect(listen.right, lessThan(more.left));
    expect(more.left - listen.right, lessThan(12));

    // «Шрифт» в панели — карточка над ней, повторное нажатие закрывает.
    await tester.tap(find.bySemanticsLabel('Шрифт'));
    await tester.pumpAndSettle();
    expect(find.byType(TypeCard), findsOneWidget);
    expect(find.text('Сбросить'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Шрифт'));
    await tester.pumpAndSettle();
    expect(find.byType(TypeCard), findsNothing);

    // «Поля» — ширина и поля сверху-снизу; «⋯» — список глав.
    await tester.tap(find.bySemanticsLabel('Поля'));
    await tester.pumpAndSettle();
    expect(find.byType(WidthCard), findsOneWidget);
    await tester.tap(find.byTooltip('Главы'));
    await tester.pumpAndSettle();
    expect(find.byType(WidthCard), findsNothing);

    // Касание посередине закрывает карточку, ещё одно — прячет всё, остаётся только текст.
    await tester.tapAt(tester.view.physicalSize.center(Offset.zero) / 3);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.view.physicalSize.center(Offset.zero) / 3);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Главы').hitTestable(), findsNothing);
  });

  test('«Слушаю» и «Читаю» считают минуты в один день', () async {
    final store = MemoryBookStore();
    final day = DateTime(2026, 12, 14);
    await store.addReadingTime(day, 90);
    await store.addReadingTime(day, 60);
    expect((await store.readingDays()).minutesOn(day), 2);
  });

  testWidgets('«Изменить книгу» → вид: нарисованная обложка своего цвета и корешок из кожи', (
    tester,
  ) async {
    final store = await phone(tester);
    await tester.pumpWidget(LumenApp(store: store));
    await openBooks(tester);

    await tester.longPress(find.bySemanticsLabel('Тихая ночь'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить книгу'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Вид обложки'));
    await tester.pumpAndSettle();
    expect(find.text('Вид книги'), findsOneWidget);

    await tester.tap(find.text('Нарисовать'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Цвет 1'));
    await tester.tap(find.text('Рамка'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Корешок'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Кожа'));
    await tester.tap(find.text('Золото'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Сохранить'));
    await tester.pumpAndSettle();

    final look = (await store.watchLooks().first)['b1']!;
    expect(look.cover, CoverSource.drawn);
    expect(look.coverColor, 0xFF1C1C1F);
    expect(look.pattern, CoverPattern.frame);
    expect(look.binding, SpineBinding.leather);
    expect(look.emboss, Emboss.gold);
  });

  testWidgets('своя фигурка стоит на полке; в «Украсить» нажатие — окно размера', (tester) async {
    final store = await phone(tester);
    const figure = Figure(picture: '0123456789abcdef.png', aspect: .5, size: .4);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'На лето',
        items: [ShelfItem.book('b1'), ShelfItem.figure(figure)],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Полка На лето')).first);
    await tester.pumpAndSettle();
    expect(find.byType(FigureArt), findsOneWidget);

    await tester.tap(find.text('Украсить'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Своя фигурка'), findsOneWidget);
    await tester.tap(find.byType(FigureArt).first);
    await tester.pumpAndSettle();
    expect(find.text('Фигурка'), findsNWidgets(2));
    // Рамка «Золото» и толщина: фигурка шире на рамку.
    await tester.ensureVisible(find.text('Золото'));
    await tester.tap(find.text('Золото'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Готово').last);
    await tester.tap(find.text('Готово').last);
    await tester.pumpAndSettle();
    final saved = (await store.watchShelves().first).single.items.last.figure!;
    expect(saved.frame?.style, FrameStyle.gold);
    expect(saved.widthFor(100), greaterThan(figure.widthFor(100)));
  });

  testWidgets('гирлянда висит на краю полки: нажатие — длина, провисание, цвет', (tester) async {
    final store = await phone(tester);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'Зима',
        // Старая гирлянда между книгами переезжает на край верхней полки.
        items: [ShelfItem.book('b1'), ShelfItem.decor(Decor.garland)],
      ),
    );
    final old = (await store.watchShelves().first).single;
    expect(old.items, const [ShelfItem.book('b1')]);
    expect(old.hangs.single.kind, HangKind.lights);

    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Полка Зима')).first);
    await tester.pumpAndSettle();
    expect(find.byType(HangArt), findsOneWidget);

    // Нажатие на гирлянду открывает её настройку.
    await tester.tap(find.bySemanticsLabel('Гирлянда: настроить'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Двигайте пальцем'), findsOneWidget);
    await tester.ensureVisible(find.bySemanticsLabel('Цвет 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Цвет 3'));
    await tester.pumpAndSettle();
    expect((await store.watchShelves().first).single.hangs.single.color, hangColors[2]);
    await tester.tap(find.text('Готово').last);
    await tester.pumpAndSettle();

    // «На край» → разноцветная гирлянда: висит поверх первой.
    await tester.tap(find.text('На край'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Разноцветная'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Двигайте пальцем'), findsOneWidget);
    var shelf = (await store.watchShelves().first).single;
    expect([for (final h in shelf.hangs) h.kind], [HangKind.lights, HangKind.rainbow]);
    expect(shelf.hangs.last.row, -1);
    await tester.ensureVisible(find.text('Снять'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Снять'));
    await tester.pumpAndSettle();
    shelf = (await store.watchShelves().first).single;
    expect(shelf.hangs.single.kind, HangKind.lights);

    // Пальцем, без ползунков: выбранная гирлянда едет по полке…
    await tester.tap(find.bySemanticsLabel(RegExp('^Гирлянда: настроить')));
    await tester.pumpAndSettle();
    final before = shelf.hangs.single;
    await tester.drag(find.bySemanticsLabel(RegExp('^Гирлянда: настроить')), const Offset(-30, 0));
    await tester.pumpAndSettle();
    var moved = (await store.watchShelves().first).single.hangs.single;
    expect(moved.x, lessThan(before.x));
    expect(moved.length, before.length);
    // …кружок на правом конце её укорачивает…
    await tester.drag(find.bySemanticsLabel('Правый край'), const Offset(-80, 0));
    await tester.pumpAndSettle();
    final shorter = (await store.watchShelves().first).single.hangs.single;
    expect(shorter.length, lessThan(moved.length));
    expect(shorter.x, closeTo(moved.x, .001));
    // …а вниз — на доску под книгами.
    expect(shorter.row, -1);
    await tester.drag(find.bySemanticsLabel(RegExp('^Гирлянда: настроить')), const Offset(0, 160));
    await tester.pumpAndSettle();
    moved = (await store.watchShelves().first).single.hangs.single;
    expect(moved.row, 0);
  });

  testWidgets('невыбранное украшение тащится вдоль полки и становится выбранным', (tester) async {
    String? selected;
    ShelfHang? dropped;
    const shelf = Shelf(
      id: 's1',
      name: 'Сад',
      items: [ShelfItem.book('b1')],
      hangs: [ShelfHang(id: 'p', kind: HangKind.pot, row: 0, x: .3, length: .4)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(40),
            child: ShelfArt(
              shelf: shelf,
              things: [
                for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item),
              ],
              editing: true,
              onHang: (id) => selected = id,
              onHangMove: (_) {},
              onHangDrop: (h) => dropped = h,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(HangArt), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(dropped!.x, greaterThan(.3));
    expect(dropped!.row, 0);
    expect(selected, 'p');
  });

  test('картинка фигурки с прозрачным фоном: PNG без пустых краёв', () async {
    final picture = img.Image(width: 100, height: 80, numChannels: 4);
    img.fillRect(picture, x1: 30, y1: 10, x2: 49, y2: 79, color: img.ColorRgba8(200, 50, 50, 255));
    final (bytes, ext, aspect) = (await shrinkFigure(img.encodePng(picture)))!;
    expect(ext, 'png');
    expect(aspect, closeTo(20 / 70, .01));
    expect(img.decodePng(bytes)!.width, 20);
  });

  testWidgets('группа книг на полке с табличкой', (tester) async {
    final store = await phone(tester);
    await store.save(
      parsePlainText('Глава 1\n\nТекст.', title: 'Вторая').toBook('b2', addedAt: DateTime(2026)),
    );
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'Любимое',
        wood: ShelfWood.walnut,
        wall: ShelfWall.graphite,
        items: [ShelfItem.book('b1'), ShelfItem.decor(Decor.plant), ShelfItem.book('b2')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Любимое'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Украсить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Группы'));
    await tester.pumpAndSettle();

    final covers = find.descendant(of: find.byType(GroupsPane), matching: find.byType(BookCover));
    await tester.tap(covers.at(0));
    await tester.tap(covers.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сделать группу: 2 книги'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Фэнтези');
    await tester.tap(find.text('Мел'));
    await tester.tap(find.text('Сделать'));
    await tester.pumpAndSettle();

    final shelf = (await store.watchShelves().first).single;
    final group = shelf.groups.single;
    expect(group.name, 'Фэнтези');
    expect(group.style, PlaqueStyle.chalk);
    // Книги группы встали рядом, предмет — после них.
    expect([for (final i in shelf.items) i.bookId ?? i.decor!.name], ['b1', 'b2', 'plant']);
    expect([for (final i in shelf.items) i.group], [group.id, group.id, null]);
    expect(find.widgetWithText(Plaque, 'Фэнтези'), findsOneWidget);
  });

  testWidgets('готовая группа: добавить книгу и убрать одну', (tester) async {
    final store = await phone(tester);
    for (final (id, title) in [('b2', 'Вторая'), ('b3', 'Третья')]) {
      await store.save(
        parsePlainText('Глава 1\n\nТекст.', title: title).toBook(id, addedAt: DateTime(2026)),
      );
    }
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'Любимое',
        items: [
          ShelfItem.book('b1', group: 'g'),
          ShelfItem.book('b2', group: 'g'),
          ShelfItem.book('b3'),
        ],
        groups: [ShelfGroup(id: 'g', name: 'Фэнтези')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Любимое'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Украсить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Группы'));
    await tester.pumpAndSettle();

    // Отметить третью книгу и добавить её в готовую группу.
    final covers = find.descendant(of: find.byType(GroupsPane), matching: find.byType(BookCover));
    await tester.tap(covers.at(2));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Добавить в «Фэнтези»'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить в «Фэнтези»'));
    await tester.pumpAndSettle();
    var shelf = (await store.watchShelves().first).single;
    expect(shelf.groupBookIds('g'), ['b1', 'b2', 'b3']);

    // В окне таблички крестик убирает одну книгу из группы, на полке она остаётся.
    final row = find.descendant(of: find.byType(GroupsPane), matching: find.text('Фэнтези'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Книги группы'), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Убрать из группы: Вторая',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово').last);
    await tester.pumpAndSettle();
    shelf = (await store.watchShelves().first).single;
    expect(shelf.groupBookIds('g'), ['b1', 'b3']);
    expect(shelf.bookIds, ['b1', 'b3', 'b2']);
  });

  test('табличка не шире книг группы, кроме одного длинного слова', () {
    const g = ShelfGroup(id: 'g', name: 'Очень длинное название группы');
    final one = plaqueSize(g, 1);
    final fit = plaqueSize(g, 1, fit: 130);
    expect(fit.width, 130);
    expect(fit.height, greaterThan(one.height));
    const word = ShelfGroup(id: 'w', name: 'Достоевщина');
    final wide = plaqueSize(word, 1, fit: 30);
    expect(wide.width, greaterThan(30));
    expect(wide.height, plaqueSize(word, 1).height);
    // Короткая надпись не растягивается на всю группу.
    expect(plaqueSize(const ShelfGroup(id: 's', name: 'Я'), 1, fit: 300).width, lessThan(300));
  });

  testWidgets('нажатие на книгу на полке: она подлетает, под ней кнопки', (tester) async {
    final store = await phone(tester);
    await store.saveShelf(
      const Shelf(
        id: 's1',
        name: 'На лето',
        wood: ShelfWood.oak,
        wall: ShelfWall.graphite,
        items: [ShelfItem.book('b1')],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('На лето'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Тихая ночь'));
    await tester.pumpAndSettle();
    for (final label in ['Читать', 'Слушать', 'Изменить книгу', 'Повернуть обложкой']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Повернуть обложкой'));
    await tester.pumpAndSettle();
    expect((await store.watchShelves().first).single.items.single.front, isTrue);
  });

  testWidgets('табличка под доской видна поверх сосулек и нажимается', (tester) async {
    ShelfGroup? tapped;
    String? hang;
    const shelf = Shelf(
      id: 's1',
      name: 'Зима',
      items: [
        ShelfItem.book('b1', group: 'g'),
        ShelfItem.book('b2', group: 'g'),
      ],
      groups: [ShelfGroup(id: 'g', name: 'Трилогия')],
      hangs: [ShelfHang(id: 'h', kind: HangKind.icicles, row: 0, x: 0, length: 1, sag: .45)],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(40),
            child: ShelfArt(
              shelf: shelf,
              things: [
                for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item),
              ],
              editing: true,
              onGroup: (g) => tapped = g,
              onHang: (id) => hang = id,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final plaque = find.byType(Plaque);
    final icicles = find.byType(HangArt);
    expect(plaque, findsOneWidget);
    // Табличка и сосульки на одном месте под доской, табличка — сверху.
    expect(tester.getRect(icicles).overlaps(tester.getRect(plaque)), isTrue);
    await tester.tap(plaque);
    expect(tapped?.id, 'g');
    expect(hang, isNull);
  });

  testWidgets('на главной полка видна всеми рядами, украшения — каждое на своей доске', (
    tester,
  ) async {
    final store = await phone(tester);
    // Предметы шире экрана: полка в несколько рядов.
    await store.saveShelf(
      Shelf(
        id: 's1',
        name: 'Длинная',
        onHome: true,
        items: [
          const ShelfItem.book('b1'),
          for (var i = 0; i < 9; i++) const ShelfItem.decor(Decor.plant),
        ],
        hangs: const [
          ShelfHang(id: 'top', kind: HangKind.lights, row: 0, x: 0, length: 1),
          ShelfHang(id: 'low', kind: HangKind.lights, row: 1, x: 0, length: 1),
        ],
      ),
    );
    await tester.pumpWidget(LumenApp(store: store));
    // Огоньки мерцают без конца: pumpAndSettle не дождётся.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final shelf = find.byWidgetPredicate((w) => w is ShelfArt && w.shelf.id == 's1');
    final hangs = find.descendant(of: shelf, matching: find.byType(HangArt));
    expect(hangs, findsNWidgets(2));
    final tops = [for (final e in hangs.evaluate()) tester.getTopLeft(find.byWidget(e.widget)).dy];
    // Между досками — целый ряд полки.
    expect(tops[1] - tops[0], greaterThan(150 * .88));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('в превью украшения скрытых рядов не вешаются на последний видимый', (tester) async {
    final shelf = Shelf(
      id: 's1',
      name: 'Длинная',
      items: [for (var i = 0; i < 60; i++) const ShelfItem.decor(Decor.plant)],
      hangs: const [
        ShelfHang(id: 'top', kind: HangKind.pot, row: 0, x: .3, length: .4),
        ShelfHang(id: 'low', kind: HangKind.pot, row: 1, x: .3, length: .4),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShelfArt(
            shelf: shelf,
            things: [for (final (i, item) in shelf.items.indexed) ShelfThing(index: i, item: item)],
            maxRows: 1,
          ),
        ),
      ),
    );
    expect([for (final h in tester.widgetList<HangArt>(find.byType(HangArt))) h.hang.id], ['top']);
  });
}
