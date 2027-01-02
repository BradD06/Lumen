import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/bookmark.dart';
import '../library/book_look_art.dart';
import '../library/widgets.dart';
import '../screens/tab_page.dart' show pageSide;
import '../theme/graphite.dart';
import 'decor_art.dart';
import 'figure.dart';
import 'gap_art.dart';
import 'hang_art.dart';
import 'plank_art.dart';
import 'plaque_art.dart';
import 'shelf_move.dart';
import 'toy_art.dart';

/// Вещь на полке, как её рисовать: книга (если она есть в библиотеке) или предмет.
final class ShelfThing {
  const ShelfThing({required this.index, required this.item, this.book});

  /// Номер в `Shelf.items` (для перестановки и удаления).
  final int index;
  final ShelfItem item;
  final Book? book;
}

/// Полка как настоящая: корешки (название снизу вверх), книги обложкой, предметы,
/// под каждым рядом — плашка дерева; длинная полка переносится на следующий ряд.
///
/// [scale] 1 — ряд высотой 150 pt (экран полки), меньше — список полок и главная.
/// С [onMove] вещи можно переставлять: зажать книгу, предмет или табличку цикла. В [editing]
/// у вещей рамки, крестик убирает, нажатие на книгу ставит её по-другому.
class ShelfArt extends StatelessWidget {
  const ShelfArt({
    super.key,
    required this.shelf,
    required this.things,
    this.finished = const {},
    this.scale = 1,
    this.maxRows,
    this.editing = false,
    this.onBook,
    this.onRemove,
    this.onTurn,
    this.onMove,
    this.onDropItem,
    this.onGroup,
    this.onFigure,
    this.onGap,
    this.selectedGap,
    this.onGapMove,
    this.onGapDrop,
    this.lifted,
    this.onHang,
    this.selectedHang,
    this.onHangMove,
    this.onHangDrop,
    this.showCrown = false,
    this.onBoards,
    this.onToy,
    this.selectedToy,
    this.onToyMove,
    this.onToyDrop,
    this.onRoom,
  });

  final Shelf shelf;
  final List<ShelfThing> things;

  /// Дочитанные книги: корешок чуть потёртый.
  final Set<String> finished;
  final double scale;

  /// Не больше стольких рядов (превью); `null` — все.
  final int? maxRows;
  final bool editing;
  final void Function(Book book, Rect rect)? onBook;
  final ValueChanged<int>? onRemove;
  final ValueChanged<int>? onTurn;

  /// Переставить вещи `what` (одну или весь цикл) перед вещью `to` (`to` = длина — в конец).
  final void Function(Set<int> what, int to)? onMove;

  /// Новую вещь из шторки бросили перед вещью `at`.
  final void Function(ShelfItem item, int at)? onDropItem;

  /// Нажали на табличку группы.
  final ValueChanged<ShelfGroup>? onGroup;

  /// Нажали на свою фигурку (в [editing]): размер, другая картинка.
  final ValueChanged<int>? onFigure;

  /// Нажали на пустое место (в [editing]). У выбранного, [selectedGap], ручка на правом
  /// краю: [onGapMove] — ширина, пока палец едет, [onGapDrop] — отпустили.
  final ValueChanged<int>? onGap;
  final int? selectedGap;
  final ValueChanged<double>? onGapMove;
  final ValueChanged<double>? onGapDrop;

  /// Книга, которая сейчас снята с полки (открыта её сцена).
  final String? lifted;

  /// Нажали на украшение на краю доски.
  final ValueChanged<String>? onHang;

  /// Украшение, которое сейчас настраивают (обведено).
  final String? selectedHang;

  /// Украшение тащат пальцем (Брэд, 17.12.2026: двигать пальцем, а не ползунком):
  /// [onHangMove] — пока палец едет (ещё не сохранять), [onHangDrop] — отпустили.
  final ValueChanged<ShelfHang>? onHangMove;
  final ValueChanged<ShelfHang>? onHangDrop;

  /// Верхнюю доску без книг показывать, даже когда на ней ничего не висит (экран полки);
  /// в шкафу и на главной она видна, только если на ней что-то есть.
  final bool showCrown;

  /// На сколько досок под книгами можно повесить украшение (окно украшения).
  final ValueChanged<int>? onBoards;

  /// Своё украшение поверх полки (в [editing]): нажали, тащат ([onToyMove] — ещё не
  /// сохранять), отпустили. У выбранного, [selectedToy], рамка и кружок размера.
  final ValueChanged<String>? onToy;
  final String? selectedToy;
  final ValueChanged<ShelfToy>? onToyMove;
  final ValueChanged<ShelfToy>? onToyDrop;

  /// Где сейчас доски, книги и украшения: чтобы поставить новое и прокрутить к выбранному.
  final ValueChanged<ToyRoom>? onRoom;

  /// Во сколько раз ряд выше обычных 150 pt. Брэд, 27.12.2026: книги на общей полке были
  /// мелкие (1 и 0,88), теперь окно от 700 pt — 1,4, телефон — 1,15.
  static double sizeFor(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= 700 ? 1.4 : 1.15;
  }

  /// Отступ полки от краёв окна (Брэд, 27.12.2026): телефон — 20, как у остального,
  /// широкое окно — 4 % ширины.
  static double marginFor(BuildContext context) => pageSide(MediaQuery.sizeOf(context).width);

  /// Самое широкое пустое место в этом окне: во всю доску (в высотах ряда).
  static double gapLimit(BuildContext context) {
    final scale = sizeFor(context);
    return (MediaQuery.sizeOf(context).width - 2 * marginFor(context) - 28 * scale - _frameWidth) /
        (150 * scale);
  }

  /// Рамка «Украсить» по бокам вещи.
  static const _frameWidth = 9.0;

  double get _row => 150 * scale;
  double get _plank => 12 * scale;

  /// Насколько книги отступают от заднего края доски.
  double get _stand => 5 * scale;

  /// Табличка висит на торце доски, чуть ниже книг.
  double get _plaqueDrop => 2 * scale;

  /// Книги стоят вплотную (Брэд, 28.12.2026).
  double get _gap => .7 * scale;

  /// Воздух между доской и рядом под ней: в нём висят украшения.
  double get _spacing => 40 * scale;

  /// Место по бокам предмета и книги обложкой: книги вплотную, а они чуть отдельно.
  double get _decorAir => 6 * scale;
  double get _frontAir => 4 * scale;

  /// Ширина корешка и его высота (доля ряда) — от id книги, одни и те же между запусками;
  /// свой вид книги может их поменять.
  static (double, double) spineOf(String id, [BookLook look = BookLook.none]) =>
      spineSize(id, look);

  double _widthOf(ShelfThing t, BookLooks? looks) {
    final item = t.item;
    if (item.decor != null) {
      return decorArt(item.decor!).$1 * scale * _decorScale + 2 * _decorAir;
    }
    if (item.figure case final f?) return f.widthFor(_row * f.height);
    if (item.gap case final g?) return g * _row;
    final bookId = item.bookId!;
    if (item.front) {
      return _row * frontHeight(looks?.of(bookId) ?? BookLook.none) / 1.5 + 2 * _frontAir;
    }
    return spineOf(bookId, looks?.of(bookId) ?? BookLook.none).$1 * scale;
  }

  /// Ширина вещи в ряду, как её раскладывает [Row] (в украшении — с рамкой).
  double _slotOf(ShelfThing t, BookLooks? looks) =>
      _widthOf(t, looks) + (editing ? _frameWidth : 0);

  /// Таблички одной полки одинаковой высоты: общий размер — средний по группам.
  ShelfGroup _even(ShelfGroup g) => shelf.groups.isEmpty
      ? g
      : g.copyWith(size: shelf.groups.fold(0.0, (s, x) => s + x.size) / shelf.groups.length);

  /// Табличка группы шириной [width] в ряду шириной [rowWidth]: не шире книг группы
  /// (кроме одного длинного слова) и полки.
  Size _plaqueOf(ShelfGroup g, double width, double rowWidth) =>
      plaqueSize(_even(g), scale, fit: width, limit: rowWidth);

  /// Предметы чуть крупнее на большой полке.
  static const _decorScale = 1.05;

  /// Длина лежащей книги: чуть короче стоящих, у соседних разная — стопка живая.
  double _lengthOf(ShelfThing t, BookLooks? looks) {
    final id = t.item.bookId!;
    final (_, height) = spineOf(id, looks?.of(id) ?? BookLook.none);
    return _row * height * (.8 + idHash(id) % 4 * .02);
  }

  /// Толщина лежащей книги.
  double _thickOf(ShelfThing t, BookLooks? looks) =>
      spineOf(t.item.bookId!, looks?.of(t.item.bookId!) ?? BookLook.none).$1 * scale;

  /// Место справа от стопки: туда торчат закладки лежащих книг.
  double get _stackAir => 9 * scale;

  /// Вещи, которые занимают одно место в ряду: стоящая — одна, лежащие подряд книги — стопка,
  /// пока она не выше ряда. Первая книга сверху: порядок сверху вниз, как слева направо.
  /// Книги цикла и чужие в одну стопку не ложатся.
  List<List<ShelfThing>> _units(List<ShelfThing> things, BookLooks? looks) {
    final units = <List<ShelfThing>>[];
    var high = 0.0;
    for (final t in things) {
      if (!t.item.lying) {
        units.add([t]);
        continue;
      }
      final thick = _thickOf(t, looks);
      final top = units.lastOrNull?.last.item;
      if (top != null && top.lying && top.group == t.item.group && high + thick <= _row * .96) {
        units.last.add(t);
        high += thick;
      } else {
        units.add([t]);
        high = thick;
      }
    }
    return units;
  }

  double _unitWidth(List<ShelfThing> unit, BookLooks? looks) => unit.first.item.lying
      ? unit.map((t) => _lengthOf(t, looks)).reduce(math.max) + _frontAir + _stackAir
      : _slotOf(unit.first, looks);

  double _unitsWidth(List<List<ShelfThing>> units, BookLooks? looks) =>
      units.fold(0.0, (sum, u) => sum + _unitWidth(u, looks)) +
      _gap * math.max(0, units.length - 1);

  /// Пустое место с широкого экрана на узком — не шире доски.
  ShelfThing _fit(ShelfThing t, double inner) {
    final widest = (inner - (editing ? _frameWidth : 0)) / _row;
    return (t.item.gap ?? 0) > widest
        ? ShelfThing(
            index: t.index,
            item: ShelfItem.gap(widest, group: t.item.group),
          )
        : t;
  }

  List<List<ShelfThing>> _rows(double width, BookLooks? looks) {
    final inner = width - 28 * scale;
    final rows = <List<ShelfThing>>[];
    var row = <ShelfThing>[];
    var used = 0.0;
    for (final unit in _units([for (final t in things) _fit(t, inner)], looks)) {
      final w = _unitWidth(unit, looks) + _gap;
      if (row.isNotEmpty && used + w > inner) {
        rows.add(row);
        row = [];
        used = 0;
      }
      row.addAll(unit);
      used += w;
    }
    rows.add(row);
    return rows;
  }

  /// Места, куда можно поставить вещь, по рядам: [tops] — верх книг каждого ряда. Внутрь
  /// цикла встают только предметы и пустые места, не чужие книги.
  List<List<ShelfSlot>> _slotsOf(
    List<List<ShelfThing>> rows,
    List<_RowLayout> layouts,
    List<double> tops,
    BookLooks? looks,
  ) {
    bool split(ShelfThing? a, ShelfThing? b) =>
        a?.item.group == null || a?.item.group != b?.item.group;
    final thick = 4 * scale;
    ShelfThing? before;
    final out = <List<ShelfSlot>>[];
    for (final (i, row) in rows.indexed) {
      final top = tops[i];
      final slots = <ShelfSlot>[];
      void standing(int at, double x, {required bool inside}) => slots.add(
        ShelfSlot(
          at: at,
          inside: inside,
          mark: Rect.fromLTWH(x - thick / 2, top + _row * .06, thick, _row * .92),
        ),
      );
      var x = layouts[i].left;
      for (final unit in _units(row, looks)) {
        final width = _unitWidth(unit, looks);
        standing(unit.first.index, x - _gap / 2, inside: !split(before, unit.first));
        if (unit.first.item.lying && unit.first.item.group == null) {
          final high = unit.fold(0.0, (sum, t) => sum + _thickOf(t, looks));
          final length = width - _frontAir - _stackAir;
          var y = top + _row - high;
          final box = Rect.fromLTWH(x, y - 24 * scale, width, high + 24 * scale);
          for (var k = 0; k <= unit.length; k++) {
            slots.add(
              ShelfSlot(
                at: k < unit.length ? unit[k].index : unit.last.index + 1,
                mark: Rect.fromLTWH(x + _frontAir, y - thick / 2, length, thick),
                stack: box,
              ),
            );
            if (k < unit.length) y += _thickOf(unit[k], looks);
          }
        }
        before = unit.last;
        x += width + _gap;
      }
      final next = i + 1 < rows.length ? rows[i + 1].firstOrNull : null;
      standing(
        row.isEmpty ? shelf.items.length : row.last.index + 1,
        x - _gap / 2,
        inside: !split(before, next),
      );
      out.add(slots);
    }
    return out;
  }

  /// Есть ли верхняя доска без книг.
  bool get _crown => shelf.crown && (showCrown || shelf.hangs.any((h) => h.row < 0));

  /// Высота верхней доски с воздухом над ней.
  double get _crownHeight => 10 * scale + _plank;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final looks = BookLooksScope.maybeOf(context);
      final width = constraints.maxWidth;
      var rows = _rows(width, looks);
      final hidden = maxRows != null && rows.length > maxRows!;
      if (hidden) rows = rows.take(maxRows!).toList();
      // Украшения висят только над книгами: под нижней доской книг нет, и там они сливались
      // в кашу над «Авторами» (Брэд, 27.12.2026). Нижняя годится, только если она одна.
      final boards = hidden ? rows.length : math.max(rows.length - 1, shelf.crown ? 0 : 1);
      if (onBoards != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => onBoards!(boards));
      }
      final layouts = [
        for (final (i, row) in rows.indexed)
          _layoutOf(row, looks, width, full: hidden || i < rows.length - 1),
      ];
      // Низ каждой доски: на нём висят украшения (−1 — верхняя доска).
      final spacing = _spacing;
      final planks = <int, double>{};
      var y = 0.0;
      if (_crown) {
        planks[-1] = _crownHeight;
        y = _crownHeight + spacing;
      }
      final rowTops = <double>[];
      for (final (i, l) in layouts.indexed) {
        rowTops.add(y);
        if (i < boards) planks[i] = y + l.top + _row + _plank;
        y += l.top + _row + _plank + l.bottom + spacing;
      }
      final inner = width - 28 * scale;
      final placed = [
        for (final hang in shelf.hangs)
          // Украшение доски, которой сейчас нет, не видно: иначе все повиснут на последней
          // друг на друге (Брэд, 21.12.2026). Появится ряд — появится и оно.
          if (_plankFor(hang, planks) case final bottom?)
            (hang, hangRect(hang, inner, scale).shift(Offset(14 * scale, bottom))),
      ];
      // Что свисает с нижней доски, не должно залезать на то, что ниже полки.
      final height = y - spacing;
      final below = placed.fold(0.0, (m, p) => math.max(m, p.$2.bottom - height));
      final art = Stack(
        clipBehavior: Clip.none,
        children: [
          // На показе украшения висят за книгами и тусклее: обложки и названия всегда
          // видны целиком. В «Украсить» — поверх, чтобы их можно было взять пальцем.
          if (!editing)
            for (final (hang, rect) in placed)
              _hang(hang, rect, inner, (m) => _moved(hang, rect, m, planks, inner)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: spacing,
            children: [
              if (_crown)
                Padding(
                  padding: EdgeInsets.only(top: 10 * scale),
                  child: ShelfPlank(wood: shelf.wood, height: _plank, scale: scale),
                ),
              for (final (i, row) in rows.indexed)
                _rowOf(
                  context,
                  row,
                  layouts[i],
                  width,
                  // Свет от доски над рядом, а не от верха ряда (Брэд, 17.12.2026: был виден
                  // отступ): у первого ряда без верхней доски — от самого верха полки.
                  lightAbove: i > 0
                      ? math.max(0.0, layouts[i - 1].bottom) + spacing
                      : (_crown ? spacing : 0),
                ),
              if (below > 0) SizedBox(height: math.max(0.0, below - spacing)),
            ],
          ),
          if (editing)
            for (final (hang, rect) in placed)
              _hang(hang, rect, inner, (m) => _moved(hang, rect, m, planks, inner)),
          for (final (hang, rect) in placed)
            if (hang.id == selectedHang && _canDrag) ..._handles(hang, rect, inner),
          for (final (i, l) in layouts.indexed)
            ?_gapHandle(rows[i], l, rowTops[i] + l.top, width, looks),
          // Таблички поверх сосулек, гирлянд и снега: их всегда должно быть видно
          // (Брэд, 16.12.2026).
          for (final (i, l) in layouts.indexed) ..._plaquesOf(l, width, rowTops[i], looks),
        ],
      );
      final Widget shelfArt = onMove == null
          ? art
          : ShelfDragLayer(
              rows: _slotsOf(rows, layouts, [
                for (final (i, l) in layouts.indexed) rowTops[i] + l.top,
              ], looks),
              onDrop: (drag, at) =>
                  drag.item != null ? onDropItem?.call(drag.item!, at) : onMove!(drag.what, at),
              child: art,
            );
      final room = ToyRoom(
        scale: scale,
        width: width,
        height: height,
        planks: [for (final (i, l) in layouts.indexed) rowTops[i] + l.top + _row],
        crown: _crown ? _crownHeight - _plank : null,
        books: _bookSpots(rows, layouts, rowTops, looks),
      );
      final known = {
        for (final t in things)
          if (t.item.isBook) t.item.bookId,
      };
      final toys = [
        for (final toy in shelf.toys)
          // Книга в ряду, которого в превью не видно, — и украшения не видно.
          if (!hidden || room.books.containsKey(toy.book) || !known.contains(toy.book))
            (toy, room.rectOf(toy)),
      ];
      // Сидящее на верхней доске или свисающее с нижней занимает место над и под полкой.
      // В «Украсить» оно постоянное, чтобы полка не прыгала под пальцем.
      final bounds = [for (final (toy, rect) in toys) tiltedBounds(rect, toy.tilt)];
      final above = toys.isEmpty
          ? 0.0
          : editing
          ? room.air
          : bounds.fold(0.0, (m, r) => math.max(m, -r.top));
      final under = toys.isEmpty
          ? 0.0
          : editing
          ? room.air
          : bounds.fold(0.0, (m, r) => math.max(m, r.bottom - height));
      if (onRoom != null) {
        room.above = above;
        WidgetsBinding.instance.addPostFrameCallback((_) => onRoom!(room));
      }
      if (toys.isEmpty) return shelfArt;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.only(top: above, bottom: under),
            child: shelfArt,
          ),
          for (final (toy, rect) in toys) _toy(toy, rect.translate(0, above), rect, room),
          for (final (toy, rect) in toys)
            if (toy.id == selectedToy && _canPlace)
              _toyHandle(toy, rect.translate(0, above), rect, room),
        ],
      );
    },
  );

  bool get _canPlace => editing && onToyMove != null && onToyDrop != null;

  /// Украшение: [shown] — где нарисовано, [rect] — то же место на самой полке.
  Widget _toy(ShelfToy toy, Rect shown, Rect rect, ToyRoom room) {
    final art = ToyArt(toy: toy, height: rect.height);
    // В библиотеке оно не мешает нажимать книги под ним.
    if (!_canPlace) {
      return Positioned.fromRect(
        rect: shown,
        child: IgnorePointer(child: art),
      );
    }
    final selected = toy.id == selectedToy;
    ShelfToy moved(Offset m) => room.at(toy, rect.center + m);
    return Positioned.fromRect(
      rect: shown,
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        label: 'Своё украшение: настроить, двигать пальцем',
        excludeSemantics: true,
        onIncrease: () => onToyDrop!(moved(Offset(room.width * .05, 0))),
        onDecrease: () => onToyDrop!(moved(Offset(-room.width * .05, 0))),
        child: HangGrip<ShelfToy>(
          key: ValueKey('toy-${toy.id}'),
          free: true,
          begin: () => moved,
          onTap: () => onToy?.call(toy.id),
          onMove: onToyMove!,
          onDrop: (t) {
            onToyDrop!(t);
            if (!selected) onToy?.call(toy.id);
          },
          child: Container(
            // Тащится за всю рамку, а не только за непрозрачное.
            color: const Color(0x00000000),
            foregroundDecoration: selected
                ? BoxDecoration(
                    border: Border.all(color: Graphite.accent, width: 1.5),
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            child: art,
          ),
        ),
      ),
    );
  }

  /// Кружок в правом нижнем углу выбранного украшения: размер, середина на месте.
  Widget _toyHandle(ShelfToy toy, Rect shown, Rect rect, ToyRoom room) => Positioned(
    key: const ValueKey('toy-handle'),
    left: shown.right - 18,
    top: shown.bottom - 18,
    width: 36,
    height: 36,
    child: Semantics(
      container: true,
      label: 'Размер украшения',
      child: HangGrip<ShelfToy>(
        free: true,
        begin: () {
          final corner = rect.bottomRight - rect.center;
          return (m) => room.at(
            toy.copyWith(size: toy.size * math.max(.01, 1 + _along(m, corner))),
            rect.center,
          );
        },
        onMove: onToyMove!,
        onDrop: onToyDrop!,
        child: const Center(child: _HandleDot()),
      ),
    ),
  );

  /// Насколько сдвиг [m] удлиняет отрезок от середины до угла [corner], долей.
  static double _along(Offset m, Offset corner) =>
      (m.dx * corner.dx + m.dy * corner.dy) / corner.distanceSquared;

  /// Где стоит каждая книга: от них считают место украшений.
  Map<String, Rect> _bookSpots(
    List<List<ShelfThing>> rows,
    List<_RowLayout> layouts,
    List<double> rowTops,
    BookLooks? looks,
  ) {
    final out = <String, Rect>{};
    for (final (i, row) in rows.indexed) {
      final floor = rowTops[i] + layouts[i].top + _row;
      var x = layouts[i].left;
      for (final unit in _units(row, looks)) {
        final width = _unitWidth(unit, looks);
        if (unit.first.item.lying) {
          var bottom = floor;
          for (final t in unit.reversed) {
            final thick = _thickOf(t, looks);
            out[t.item.bookId!] = Rect.fromLTWH(
              x + _stackShift(unit, t, looks),
              bottom - thick,
              _lengthOf(t, looks),
              thick,
            );
            bottom -= thick;
          }
        } else if (unit.first.item.bookId case final id?) {
          final high = _heightOf(unit.first, looks);
          out[id] = Rect.fromLTWH(x, floor - high, width, high);
        }
        x += width + _gap;
      }
    }
    return out;
  }

  /// Низ доски, на которой висит [hang]; `null` — такой доски нет.
  double? _plankFor(ShelfHang hang, Map<int, double> planks) =>
      planks[hang.row < 0 ? (planks.containsKey(-1) ? -1 : 0) : hang.row];

  bool get _canDrag => editing && onHangMove != null && onHangDrop != null;

  Widget _hang(ShelfHang hang, Rect rect, double inner, ShelfHang Function(Offset) moved) {
    final selected = hang.id == selectedHang;
    final art = editing
        ? HangArt(hang: hang, scale: scale, selected: selected)
        : HangArt(hang: hang, scale: scale, glow: .55);
    if (onHang == null) {
      return Positioned.fromRect(
        rect: rect,
        child: IgnorePointer(child: art),
      );
    }
    // Кнопками доступности — сдвиг на 5 % ширины полки.
    ShelfHang step(double by) => moved(Offset(by * inner, 0));
    return Positioned.fromRect(
      rect: rect,
      child: Semantics(
        container: true,
        button: true,
        label: _canDrag
            ? '${hang.kind.title}: настроить, двигать пальцем'
            : '${hang.kind.title}: настроить',
        excludeSemantics: true,
        onIncrease: _canDrag ? () => onHangDrop!(step(.05)) : null,
        onDecrease: _canDrag ? () => onHangDrop!(step(-.05)) : null,
        child: _canDrag
            ? HangGrip<ShelfHang>(
                key: ValueKey('hang-${hang.id}'),
                free: selected,
                begin: () => moved,
                onTap: () => onHang!(hang.id),
                onMove: onHangMove!,
                onDrop: (h) {
                  onHangDrop!(h);
                  if (!selected) onHang!(hang.id);
                },
                child: art,
              )
            : GestureDetector(onTap: () => onHang!(hang.id), child: art),
      ),
    );
  }

  /// Каким станет [hang] (стоял в [rect]), если его сдвинуть на [m]: по полке — место,
  /// вверх-вниз — ближайшая доска.
  ShelfHang _moved(ShelfHang hang, Rect rect, Offset m, Map<int, double> planks, double inner) {
    final double x = hang.kind.span
        ? ((rect.left - 14 * scale + m.dx) / inner).clamp(
            0.0,
            math.max(0.0, 1 - rect.width / inner),
          )
        : ((hang.x.clamp(0.0, 1.0) * inner + m.dx) / inner).clamp(0.0, 1.0);
    if (m.dy == 0 || planks.isEmpty) return hang.copyWith(x: x);
    final last = planks.keys.fold(0, (a, b) => math.max(a, b));
    final row = hang.row < 0 ? (planks.containsKey(-1) ? -1 : 0) : hang.row.clamp(0, last);
    final from = MapEntry(row, planks[row] ?? planks.values.first);
    final target = from.value + m.dy;
    final nearest = planks.entries.reduce(
      (a, b) => (a.value - target).abs() <= (b.value - target).abs() ? a : b,
    );
    return hang.copyWith(x: x, row: nearest.key == from.key ? hang.row : nearest.key);
  }

  /// Кружки, за которые растягивают выбранное украшение: у длинного — концы,
  /// у горшка и звезды — низ (длина нитки).
  List<Widget> _handles(ShelfHang hang, Rect rect, double inner) {
    final left = rect.left - 14 * scale;
    final right = left + rect.width;
    final min = 24 * scale;
    final thread = 150 * scale * .9;
    Widget handle(Offset at, String label, ShelfHang Function(Offset) moved) => Positioned(
      left: at.dx - 18,
      top: at.dy - 18,
      width: 36,
      height: 36,
      child: Semantics(
        container: true,
        label: label,
        child: HangGrip<ShelfHang>(
          key: ValueKey('handle-${hang.id}-$label'),
          free: true,
          begin: () => moved,
          onMove: onHangMove!,
          onDrop: onHangDrop!,
          child: const Center(child: _HandleDot()),
        ),
      ),
    );
    if (hang.kind.span) {
      final y = rect.top + 6 * scale + 4;
      return [
        handle(Offset(rect.left, y), 'Левый край', (m) {
          final l = (left + m.dx).clamp(0.0, right - min);
          return hang.copyWith(x: l / inner, length: (right - l) / inner);
        }),
        handle(Offset(rect.right, y), 'Правый край', (m) {
          final r = (right + m.dx).clamp(left + min, inner);
          return hang.copyWith(x: left / inner, length: (r - left) / inner);
        }),
      ];
    }
    final length = hang.length.clamp(.05, 1.0);
    return [
      handle(Offset(rect.center.dx, rect.bottom + 6), 'Длина нитки', (m) {
        return hang.copyWith(length: ((length * thread + m.dy) / thread).clamp(.05, 1.0));
      }),
    ];
  }

  /// Ручка на правом краю выбранного пустого места, если оно в ряду [row]. Растянуть можно до
  /// края доски, чтобы место не уехало из-под пальца на следующую.
  Widget? _gapHandle(
    List<ShelfThing> row,
    _RowLayout layout,
    double top,
    double rowWidth,
    BookLooks? looks,
  ) {
    if (!editing || selectedGap == null || onGapMove == null || onGapDrop == null) return null;
    var x = layout.left;
    for (final unit in _units(row, looks)) {
      final width = _unitWidth(unit, looks);
      final t = unit.first;
      if (t.index != selectedGap || t.item.gap == null) {
        x += width + _gap;
        continue;
      }
      final start = _widthOf(t, looks);
      final least = ShelfItem.gapMin * _row;
      final most = math.max(start, rowWidth - 14 * scale - x - _frameWidth);
      return Positioned(
        // Ручка та же, даже если место переехало на другую доску: палец её не теряет.
        key: const ValueKey('gap-handle'),
        left: x + width - 18,
        top: top + _row * .5 - 18,
        width: 36,
        height: 36,
        child: Semantics(
          container: true,
          label: 'Ширина пустого места',
          child: HangGrip<double>(
            free: true,
            begin: () =>
                (m) => (start + m.dx).clamp(least, math.max(least, most)) / _row,
            onMove: onGapMove!,
            onDrop: onGapDrop!,
            child: const Center(child: _HandleDot()),
          ),
        ),
      );
    }
    return null;
  }

  /// Куски ряда: подряд стоящие вещи одной группы (или без группы).
  List<(ShelfGroup?, List<List<ShelfThing>>)> _runs(List<ShelfThing> row, BookLooks? looks) {
    final runs = <(ShelfGroup?, List<List<ShelfThing>>)>[];
    for (final unit in _units(row, looks)) {
      final id = unit.first.item.group;
      final group = id == null ? null : shelf.groupById(id);
      if (runs.isNotEmpty && runs.last.$1?.id == group?.id) {
        runs.last.$2.add(unit);
      } else {
        runs.add((group, [unit]));
      }
    }
    return runs;
  }

  /// Табличка — под серединой своей группы. Цикл не поместился на доску — под каждой его
  /// частью своя (Брэд, 28.12.2026: табличка всегда по середине). На одной доске она одна,
  /// даже если группу разорвал предмет.
  ///
  /// [full] — ряд заполнен, книги переходят на следующую доску: он стоит посередине, чтобы
  /// остаток места делился поровну по краям. Последний ряд начинается слева.
  _RowLayout _layoutOf(
    List<ShelfThing> row,
    BookLooks? looks,
    double rowWidth, {
    required bool full,
  }) {
    final runs = _runs(row, looks);
    final plaqued = <String>{};
    final plaques = <(double, double, ShelfGroup, int)>[]; // x, ширина, группа, первая вещь
    final edge = 14 * scale;
    final used = _unitsWidth(_units(row, looks), looks);
    final left = full ? math.max(edge, (rowWidth - used) / 2) : edge;
    var x = left;
    for (final (group, units) in runs) {
      // Табличка — под книгами: предмет или пустое место с края доски её не сдвигает.
      final from = units.indexWhere((u) => u.first.item.isBook);
      if (from >= 0 && group != null && group.place != PlaquePlace.none && plaqued.add(group.id)) {
        final to = units.lastIndexWhere((u) => u.first.item.isBook) + 1;
        final before = from == 0 ? 0.0 : _unitsWidth(units.sublist(0, from), looks) + _gap;
        final books = units.sublist(from, to);
        plaques.add((x + before, _unitsWidth(books, looks), group, books.first.first.index));
      }
      x += _unitsWidth(units, looks) + _gap;
    }
    double room(PlaquePlace place) => plaques
        .where((p) => p.$3.place == place)
        .map((p) => _plaqueOf(p.$3, p.$2, rowWidth).height)
        .fold(0.0, (h, x) => h > x ? h : x);
    final over = room(PlaquePlace.over);
    final under = room(PlaquePlace.under);
    return (
      plaques: plaques,
      top: over == 0 ? 0.0 : over + 6 * scale,
      bottom: under == 0 ? 0.0 : math.max(0.0, under + _plaqueDrop - _plank),
      left: left,
    );
  }

  Widget _rowOf(
    BuildContext context,
    List<ShelfThing> row,
    _RowLayout layout,
    double rowWidth, {
    double lightAbove = 0,
  }) {
    final looks = BookLooksScope.maybeOf(context);
    final (:top, :bottom, :left, plaques: _) = layout;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (shelf.lit)
          Positioned(
            top: -lightAbove,
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topCenter,
                    radius: 1.1,
                    colors: [
                      const Color(0xFFFFF0D7).withValues(alpha: .09),
                      const Color(0x00FFF0D7),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // Верх доски заходит за низ книг: они стоят на ней, а не на её ребре.
        Positioned(
          left: 0,
          right: 0,
          top: top + _row - _stand,
          child: ShelfPlank(wood: shelf.wood, height: _plank + _stand, scale: scale),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: top),
            SizedBox(
              height: _row,
              child: Padding(
                padding: EdgeInsets.only(left: left, right: math.min(left, 14 * scale)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: _gap,
                  children: [for (final unit in _units(row, looks)) _unit(context, unit, looks)],
                ),
              ),
            ),
            SizedBox(height: _plank),
            SizedBox(height: bottom),
          ],
        ),
      ],
    );
  }

  /// Таблички ряда, который начинается на высоте [dy].
  List<Widget> _plaquesOf(_RowLayout layout, double rowWidth, double dy, BookLooks? looks) => [
    for (final (left, (_, width, group, _), size) in _placed(layout.plaques, rowWidth))
      Positioned(
        left: left,
        width: size.width,
        top:
            dy +
            (group.place == PlaquePlace.over
                ? layout.top - size.height - 4 * scale
                : layout.top + _row + _plaqueDrop),
        height: size.height,
        child: Center(child: _plaque(group, width, rowWidth, size.height, looks)),
      ),
  ];

  /// Где встают таблички ряда: по центру своей группы, не за краями полки. Табличка
  /// шире группы (одно длинное слово, Брэд, 15.12.2026) раздвигает соседние с той же
  /// стороны полки, чтобы они не наезжали друг на друга.
  List<(double, (double, double, ShelfGroup, int), Size)> _placed(
    List<(double, double, ShelfGroup, int)> plaques,
    double rowWidth,
  ) {
    final gap = 4 * scale;
    final out = <(double, (double, double, ShelfGroup, int), Size)>[];
    for (final place in [PlaquePlace.over, PlaquePlace.under]) {
      final side = [
        for (final p in plaques)
          if (p.$3.place == place) (p, _plaqueOf(p.$3, p.$2, rowWidth)),
      ];
      // Таблички ряда одной высоты, даже если у одной надпись в две строки.
      final height = side.fold(0.0, (h, p) => math.max(h, p.$2.height));
      final lefts = [
        for (final (p, size) in side)
          (p.$1 + p.$2 / 2 - size.width / 2).clamp(0.0, rowWidth - size.width),
      ];
      for (var i = 1; i < side.length; i++) {
        final min = lefts[i - 1] + side[i - 1].$2.width + gap;
        if (lefts[i] < min) lefts[i] = min;
      }
      for (var i = side.length - 1; i >= 0; i--) {
        final max = i == side.length - 1 ? rowWidth : lefts[i + 1] - gap;
        if (lefts[i] + side[i].$2.width > max) lefts[i] = max - side[i].$2.width;
        if (lefts[i] < 0) lefts[i] = 0;
      }
      for (final (i, (p, size)) in side.indexed) {
        out.add((lefts[i], p, Size(size.width, height)));
      }
    }
    return out;
  }

  Widget _plaque(ShelfGroup group, double fit, double limit, double height, BookLooks? looks) {
    final art = Plaque(group: _even(group), scale: scale, fit: fit, limit: limit, height: height);
    final tap = GestureDetector(onTap: onGroup == null ? null : () => onGroup!(group), child: art);
    if (!editing && onMove == null) {
      if (onGroup == null) return art;
      return Semantics(
        button: true,
        label: 'Табличка «${group.name}»: изменить',
        excludeSemantics: true,
        child: tap,
      );
    }
    return ShelfGrab(
      what: _together(group.id),
      size: _groupSize(group.id, looks),
      picture: (context) => _groupPicture(context, group.id, looks),
      fade: false,
      delay: _hold,
      child: Semantics(
        button: onGroup != null,
        label: 'Табличка «${group.name}»: ${onGroup == null ? 'двигать весь цикл' : 'изменить'}',
        excludeSemantics: true,
        child: tap,
      ),
    );
  }

  /// Сколько держать, чтобы взять вещь: в «Украсить» меньше, а на показе — чтобы не схватить
  /// книгу, прокручивая библиотеку.
  Duration get _hold => Duration(milliseconds: editing ? 180 : 300);

  /// Все вещи группы: цикл переезжает целиком.
  Set<int> _together(String group) => {
    for (final (i, item) in shelf.items.indexed)
      if (item.group == group) i,
  };

  List<List<ShelfThing>> _groupUnits(String group, BookLooks? looks) => _units([
    for (final t in things)
      if (t.item.group == group) t,
  ], looks).take(6).toList();

  Size _groupSize(String group, BookLooks? looks) => Size(
    _groupUnits(group, looks).fold(0.0, (sum, u) => sum + _plainWidth(u, looks) + _gap),
    _row,
  );

  /// Ширина места без рамки «Украсить».
  double _plainWidth(List<ShelfThing> unit, BookLooks? looks) =>
      unit.first.item.lying ? _unitWidth(unit, looks) : _widthOf(unit.first, looks);

  Widget _groupPicture(BuildContext context, String group, BookLooks? looks) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: _gap,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final unit in _groupUnits(group, looks))
        if (unit.first.item.lying)
          _stack(unit, looks, (t) => _art(context, t))
        else
          _art(context, unit.first),
    ],
  );

  Widget _unit(BuildContext context, List<ShelfThing> unit, BookLooks? looks) =>
      unit.first.item.lying
      ? _stack(unit, looks, (t) => _thing(context, t))
      : _thing(context, unit.first);

  /// Лежащие книги друг на друге, чуть вразнобой.
  Widget _stack(List<ShelfThing> unit, BookLooks? looks, Widget Function(ShelfThing) book) {
    return SizedBox(
      width: _unitWidth(unit, looks),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in unit)
            Padding(
              padding: EdgeInsets.only(left: _stackShift(unit, t, looks)),
              child: book(t),
            ),
        ],
      ),
    );
  }

  /// Отступ лежащей книги [t] от края её стопки.
  double _stackShift(List<ShelfThing> unit, ShelfThing t, BookLooks? looks) {
    final room = _unitWidth(unit, looks) - _frontAir - _stackAir;
    return _frontAir + (room - _lengthOf(t, looks)) * (idHash(t.item.bookId!) ~/ 7 % 3) / 2;
  }

  Widget _spine(BuildContext context, ShelfThing t) {
    final id = t.item.bookId!;
    final looks = BookLooksScope.maybeOf(context);
    final look = looks?.of(id) ?? BookLook.none;
    var (width, height) = spineOf(id, look);
    // Книги одного мира (Брэд, 16.12.2026) и одного цикла одного роста — как самая высокая.
    if (t.item.group case final g?) {
      for (final other in shelf.groupBookIds(g)) {
        height = math.max(height, spineOf(other, looks?.of(other) ?? BookLook.none).$2);
      }
    }
    final lying = t.item.lying;
    final spine = Bookmarked(
      done: CoverProgress.of(context, id),
      child: BookSpine(
        book: t.book,
        id: id,
        look: look,
        height: lying ? _lengthOf(t, looks) : _row * height,
        width: width * scale,
        scale: scale,
        worn: finished.contains(id),
        picturePath: look.spine == SpineBase.picture ? looks?.picture(look.spineSource) : null,
      ),
    );
    return lying ? RotatedBox(quarterTurns: 1, child: spine) : spine;
  }

  /// Сама вещь, без рамок и нажатий.
  Widget _art(BuildContext context, ShelfThing t) => switch (t.item) {
    ShelfItem(decor: final Decor decor) => Padding(
      padding: EdgeInsets.symmetric(horizontal: _decorAir),
      child: DecorPicture(decor: decor, scale: scale * _decorScale, standing: true),
    ),
    // Прозрачное, но его можно взять пальцем.
    ShelfItem(gap: final double g) => ColoredBox(
      color: const Color(0x00000000),
      child: SizedBox(width: g * _row, height: _row * gapHeight),
    ),
    ShelfItem(figure: final Figure f) => FigureArt(figure: f, height: _row * f.height),
    ShelfItem(front: true) when t.book != null => Padding(
      padding: EdgeInsets.symmetric(horizontal: _frontAir),
      child: SizedBox(
        width: _row * frontHeight(BookLooksScope.lookOf(context, t.book!.id)) / 1.5,
        child: StandingCover(
          scale: scale,
          child: BookCover(book: t.book!, radius: 3 * scale, titleSize: 11 * scale),
        ),
      ),
    ),
    _ => _spine(context, t),
  };

  /// Вещь можно взять долгим нажатием; книга цикла берёт с собой весь цикл, его книги всегда
  /// стоят рядом по номерам (Брэд, 28.12.2026). Предмет внутри цикла едет один.
  Widget _grab(BuildContext context, ShelfThing t, Widget child) {
    if (onMove == null) return child;
    final looks = BookLooksScope.maybeOf(context);
    final group = t.item.isBook ? t.item.group : null;
    return ShelfGrab(
      what: group == null ? {t.index} : _together(group),
      size: group != null
          ? _groupSize(group, looks)
          : t.item.lying
          ? Size(_lengthOf(t, looks), _thickOf(t, looks))
          : Size(_widthOf(t, looks), _heightOf(t, looks)),
      picture: (context) => t.item.gap != null
          ? GapFrame(width: _widthOf(t, looks), height: _heightOf(t, looks))
          : group == null
          ? _art(context, t)
          : _groupPicture(context, group, looks),
      lying: group == null && t.item.lying,
      loose: !t.item.isBook,
      delay: _hold,
      child: child,
    );
  }

  double _heightOf(ShelfThing t, BookLooks? looks) => switch (t.item) {
    ShelfItem(decor: final Decor d) => decorArt(d).$2 * scale * _decorScale,
    ShelfItem(figure: final Figure f) => _row * f.height,
    ShelfItem(gap: final double _) => _row * gapHeight,
    ShelfItem(front: true, bookId: final String id) =>
      _row * frontHeight(looks?.of(id) ?? BookLook.none),
    ShelfItem(bookId: final String id) => _row * spineOf(id, looks?.of(id) ?? BookLook.none).$2,
    _ => _row,
  };

  Widget _thing(BuildContext context, ShelfThing t) {
    final art = _art(context, t);
    final book = t.book;
    if (!editing) {
      if (book == null || onBook == null) return _grab(context, t, art);
      final up = lifted == book.id;
      return _grab(
        context,
        t,
        Semantics(
          button: true,
          label: '${book.title}${book.author == null ? '' : ', ${book.author}'}',
          excludeSemantics: true,
          child: Builder(
            builder: (context) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                final box = context.findRenderObject()! as RenderBox;
                onBook!(book, box.localToGlobal(Offset.zero) & box.size);
              },
              // Книга улетела к вам (сцена книги): на полке её место пустое.
              child: AnimatedOpacity(
                opacity: up ? 0 : 1,
                duration: const Duration(milliseconds: 120),
                child: art,
              ),
            ),
          ),
        ),
      );
    }
    if (t.item.gap != null) {
      // Без крестика: на узком месте он закрыл бы его целиком. Убирают в настройке.
      final looks = BookLooksScope.maybeOf(context);
      return _grab(
        context,
        t,
        Semantics(
          container: true,
          button: true,
          label: 'Пустое место: настроить',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onGap == null ? null : () => onGap!(t.index),
            child: GapFrame(
              width: _slotOf(t, looks),
              height: _heightOf(t, looks),
              selected: t.index == selectedGap,
            ),
          ),
        ),
      );
    }
    // Украшение: рамка, крестик, перетаскивание.
    final frame = BoxDecoration(
      border: Border.all(color: const Color(0x73FFFFFF), width: 1.5),
      borderRadius: BorderRadius.circular(t.item.lying ? 3 : 8),
    );
    // У лежащей книги рамка поверх: место в стопке остаётся тем же.
    final framed = t.item.lying
        ? Container(foregroundDecoration: frame, child: art)
        : Container(padding: const EdgeInsets.all(3), decoration: frame, child: art);
    final removable = Stack(
      clipBehavior: Clip.none,
      children: [
        if (book == null)
          framed
        else
          Semantics(
            container: true,
            button: true,
            label: '${book.title}: ${t.item.pose.next.action.toLowerCase()}',
            excludeSemantics: true,
            child: framed,
          ),
        // Книга стоит на полке, пока она в библиотеке: убрать можно только предмет.
        if (!t.item.isBook)
          Positioned(
            top: -9,
            right: -9,
            child: Semantics(
              button: true,
              label: 'Убрать ${t.item.decor?.title ?? 'фигурку'}',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => onRemove?.call(t.index),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(color: Graphite.accent, shape: BoxShape.circle),
                  child: Center(child: LineIcon(Icons24.close, size: 12, color: Graphite.onAccent)),
                ),
              ),
            ),
          ),
      ],
    );
    return _grab(
      context,
      t,
      GestureDetector(
        onTap: t.item.isBook && t.book != null
            ? () {
                HapticFeedback.selectionClick();
                onTurn?.call(t.index);
              }
            : t.item.figure != null && onFigure != null
            ? () => onFigure!(t.index)
            : null,
        child: removable,
      ),
    );
  }
}

/// Место для своих украшений: где доски и книги и как из них получается место украшения.
final class ToyRoom {
  ToyRoom({
    required this.scale,
    required this.width,
    required this.height,
    required this.planks,
    required this.crown,
    required this.books,
  });

  final double scale;
  final double width;
  final double height;

  /// Верх каждой доски с книгами и верхней доски без книг.
  final List<double> planks;
  final double? crown;
  final Map<String, Rect> books;

  /// Сколько места над полкой занято украшениями: на столько полка ниже верха [ShelfArt].
  double above = 0;

  /// Украшение в [ShelfArt], считая от его угла.
  Rect shownAt(ShelfToy toy) => tiltedBounds(rectOf(toy), toy.tilt).translate(0, above);

  double get _row => 150 * scale;

  /// Насколько украшение может выйти за верх и низ полки.
  double get air => _row * .6;

  Rect rectOf(ShelfToy toy) {
    final high = toy.size * _row;
    final size = Size(toy.figure.widthFor(high), high);
    final book = books[toy.book];
    final Offset centre;
    if (book != null) {
      centre = book.bottomCenter + Offset(toy.dx, toy.dy) * _row;
    } else {
      final plank = toy.row < 0
          ? crown ?? planks.first
          : planks[math.min(toy.row, planks.length - 1)];
      centre = Offset(toy.x * width, plank + toy.y * _row);
    }
    return Rect.fromCenter(
      center: _kept(centre, tiltedBounds(Offset.zero & size, toy.tilt).height),
      width: size.width,
      height: size.height,
    );
  }

  /// Не дать украшению высотой [high] уйти с полки: дальше его было бы не взять.
  Offset _kept(Offset centre, double high) {
    final top = high / 2 - air, bottom = height + air - high / 2;
    return Offset(
      centre.dx.clamp(0.0, width),
      top > bottom ? height / 2 : centre.dy.clamp(top, bottom),
    );
  }

  /// Украшение с серединой в точке [to].
  ShelfToy at(ShelfToy toy, Offset to) {
    final high = toy.size * _row;
    final box = tiltedBounds(Offset.zero & Size(toy.figure.widthFor(high), high), toy.tilt);
    final centre = _kept(to, box.height);
    // Сидящее на доске держится книг на ней, а не тех, что под ногами.
    double far(Rect r) {
      final dx = math.max(0.0, math.max(r.left - centre.dx, centre.dx - r.right));
      final dy = math.max(0.0, math.max(r.top - centre.dy, centre.dy - r.bottom));
      return math.sqrt(dx * dx + dy * dy) * (r.top > centre.dy ? 1.5 : 1);
    }

    String? near;
    for (final MapEntry(:key, :value) in books.entries) {
      if (near == null || far(value) < far(books[near]!)) near = key;
    }
    final row = _nearest(centre.dy);
    final from = near == null ? Offset.zero : centre - books[near]!.bottomCenter;
    return toy.placed(
      book: near,
      dx: from.dx / _row,
      dy: from.dy / _row,
      row: row,
      x: centre.dx / width,
      y: (centre.dy - _plank(row)) / _row,
    );
  }

  double _plank(int row) => row < 0 ? crown! : planks[row];

  int _nearest(double y) {
    var best = crown == null ? 0 : -1;
    for (var i = 0; i < planks.length; i++) {
      if ((planks[i] - y).abs() < (_plank(best) - y).abs()) best = i;
    }
    return best;
  }

  /// Поставить на доску, ближайшую к точке [to] от угла [ShelfArt].
  ShelfToy stand(ShelfToy toy, Offset to) =>
      at(toy, Offset(to.dx, _plank(_nearest(to.dy - above)) - toy.size * _row / 2));
}

/// Ряд полки: таблички и место над и под ним для них.
typedef _RowLayout = ({
  List<(double, double, ShelfGroup, int)> plaques,
  double top,
  double bottom,
  // Где начинается первая вещь ряда.
  double left,
});

/// Кружок-ручка на концах выбранного украшения.
class _HandleDot extends StatelessWidget {
  const _HandleDot();

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 16,
    decoration: BoxDecoration(
      color: Graphite.text,
      shape: BoxShape.circle,
      border: Border.all(color: Graphite.background, width: 2),
      boxShadow: [BoxShadow(color: Graphite.glassShadow, blurRadius: 6, offset: Offset(0, 2))],
    ),
  );
}

/// Тащить пальцем украшение (или край пустого места): [T] — то, что меняют. [free] — едет сразу в любую сторону (страница
/// под ним не прокручивается, можно перетащить на другую доску); невыбранное едет
/// только вдоль полки, а вверх-вниз палец прокручивает страницу.
class HangGrip<T extends Object> extends StatefulWidget {
  const HangGrip({
    super.key,
    required this.free,
    required this.begin,
    required this.onMove,
    required this.onDrop,
    this.onTap,
    required this.child,
  });

  final bool free;

  /// В начале касания: как сдвиг пальца превращается в украшение.
  final T Function(Offset moved) Function() begin;
  final ValueChanged<T> onMove;
  final ValueChanged<T> onDrop;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<HangGrip<T>> createState() => _HangGripState<T>();
}

class _HangGripState<T extends Object> extends State<HangGrip<T>> {
  T Function(Offset)? _moved;
  var _offset = Offset.zero;
  T? _last;

  void _start() {
    _moved = widget.begin();
    _offset = Offset.zero;
    _last = null;
  }

  void _move(Offset delta) {
    final moved = _moved;
    if (moved == null) return;
    _offset += delta;
    _last = moved(_offset);
    widget.onMove(_last!);
  }

  void _end() {
    final last = _last;
    final tap = _moved != null && last == null;
    _moved = null;
    _last = null;
    if (last != null) {
      widget.onDrop(last);
    } else if (tap) {
      widget.onTap?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.free) {
      return GestureDetector(
        onTap: widget.onTap,
        onHorizontalDragStart: (_) => _start(),
        onHorizontalDragUpdate: (d) => _move(Offset(d.delta.dx, 0)),
        onHorizontalDragEnd: (_) => _end(),
        onHorizontalDragCancel: _end,
        child: widget.child,
      );
    }
    return RawGestureDetector(
      behavior: HitTestBehavior.deferToChild,
      gestures: {
        if (widget.onTap != null)
          TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
            TapGestureRecognizer.new,
            (r) => r.onTap = widget.onTap,
          ),
        ImmediateMultiDragGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<ImmediateMultiDragGestureRecognizer>(
              ImmediateMultiDragGestureRecognizer.new,
              (r) => r.onStart = (_) {
                if (_moved != null) return null;
                _start();
                return _GripDrag(this);
              },
            ),
      },
      child: widget.child,
    );
  }
}

final class _GripDrag implements Drag {
  _GripDrag(this._grip);

  final _HangGripState<Object> _grip;

  @override
  void update(DragUpdateDetails details) => _grip._move(details.delta);

  @override
  void end(DragEndDetails details) => _grip._end();

  @override
  void cancel() => _grip._end();
}
