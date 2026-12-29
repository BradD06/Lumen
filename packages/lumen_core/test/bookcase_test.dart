import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  ShelfItem b(String id, [int? cell, String? group]) =>
      ShelfItem.book(id, cell: cell, group: group);
  Shelf shelf(List<ShelfItem> items, [BookcasePlan? plan]) =>
      Shelf(id: Shelf.commonId, name: 'Библиотека', items: items, plan: plan);

  // Два ряда по три ячейки: 0 1 2 / 3 4 5.
  final plan = BookcasePlan.even(columns: 3, rows: 2);

  test('ровный стеллаж: стенки через равные доли, номера подряд', () {
    expect(plan.cells, [0, 1, 2, 3, 4, 5]);
    expect(plan.rows.last.walls.map((w) => w.x), [closeTo(1 / 3, .001), closeTo(2 / 3, .001)]);
    expect(plan.nextId, 6);
    expect(BookcasePlan.fromJson(plan.withHeight(3, 1.3).toJson()), plan.withHeight(3, 1.3));
    for (final bad in [
      null,
      const {'rows': <Object>[]},
      const {
        'rows': [
          {
            'id': 0,
            'walls': [
              [0, .5],
            ],
          },
        ],
      },
    ]) {
      expect(BookcasePlan.fromJson(bad), isNull);
    }
  });

  test('вещь без ячейки или не на своём месте стоит там же, где вещь перед ней', () {
    expect(shelf([b('a', 1), b('b'), b('c', 4), b('d')]).cellsIn(plan), [1, 1, 4, 4]);
    // «b» перенесли в начало на телефоне: порядок главнее, остальные на местах.
    expect(shelf([b('a', 1), b('b', 5), b('c', 1), b('d', 4)]).cellsIn(plan), [1, 1, 1, 4]);
    expect(shelf([b('x', 9), b('a', 2)]).cellsIn(plan), [2, 2]);
    expect(shelf([b('a'), b('b')]).cellsIn(plan), [0, 0]);
    // Цикл живёт там, где его первая книга.
    expect(shelf([b('a', 1, 'g'), b('b', 4, 'g'), b('c', 4, 'g'), b('d', 2)]).cellsIn(plan), [
      1,
      1,
      1,
      2,
    ]);
  });

  test('стенку убрали — книги слева; поставили — книги правее в новой ячейке', () {
    final s = shelf([b('a', 0), b('b', 1), b('c', 1), b('d', 2)], plan);
    final less = s.withoutWall(1);
    expect(less.plan!.cells, [0, 2, 3, 4, 5]);
    expect(less.items.map((i) => i.cell), [0, 0, 0, 2]);
    final more = less.withWall(6, row: 0, x: .5, from: 2);
    expect(more.plan!.cells, [0, 6, 2, 3, 4, 5]);
    expect(more.items.map((i) => i.cell), [0, 0, 6, 2]);
    final even = more.evenCase(2);
    expect(even.plan!.rows.map((r) => r.cells.length), everyElement(2));
    expect(even.plan!.cells.length, 4);
    expect(even.items.map((i) => i.cell), [0, 0, 1, 2]);
  });
}
