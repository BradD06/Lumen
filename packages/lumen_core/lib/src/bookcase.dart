/// Стеллаж с ячейками на широком экране (Брэд, 29.12.2026): ряды, стенки между ячейками и
/// какая вещь в какой ячейке. Размеры — доли, чтобы стеллаж тянулся вместе с окном.
library;

import 'dart:math' as math;

import 'shelf.dart';

/// Стенка ряда: [x] — где стоит её середина, доля ширины стеллажа. [id] — ещё и id ячейки
/// справа от неё.
final class CaseWall {
  const CaseWall(this.id, this.x);

  final int id;
  final double x;

  @override
  bool operator ==(Object other) => other is CaseWall && other.id == id && other.x == x;

  @override
  int get hashCode => Object.hash(id, x);
}

/// Ряд стеллажа. [id] — ещё и id его первой ячейки.
final class CaseRow {
  const CaseRow(this.id, this.walls, {this.height = 1});

  /// Ровный ряд: [columns] одинаковых ячеек, id — подряд с [id].
  CaseRow.even(this.id, int columns)
    : height = 1,
      walls = [for (var i = 1; i < columns; i++) CaseWall(id + i, i / columns)];

  final int id;

  /// Стенки слева направо.
  final List<CaseWall> walls;

  /// Во сколько раз ряд выше обычного (при обычной высоте ячейки квадратные).
  final double height;

  /// Ячейки слева направо.
  List<int> get cells => [id, for (final w in walls) w.id];

  CaseRow withWalls(Iterable<CaseWall> walls) =>
      CaseRow(id, [...walls]..sort((a, b) => a.x.compareTo(b.x)), height: height);

  @override
  bool operator ==(Object other) =>
      other is CaseRow &&
      other.id == id &&
      other.height == height &&
      other.walls.length == walls.length &&
      Iterable<int>.generate(walls.length).every((i) => other.walls[i] == walls[i]);

  @override
  int get hashCode => Object.hash(id, height, Object.hashAll(walls));
}

/// Устройство стеллажа. Номера рядов и стенок не повторяются.
final class BookcasePlan {
  const BookcasePlan(this.rows);

  factory BookcasePlan.even({required int columns, required int rows}) =>
      BookcasePlan([for (var i = 0; i < rows; i++) CaseRow.even(i * columns, columns)]);

  final List<CaseRow> rows;

  /// Ячейки по порядку: по рядам сверху вниз, в ряду слева направо.
  List<int> get cells => [for (final r in rows) ...r.cells];

  /// Ещё не занятый номер.
  int get nextId => cells.fold(-1, math.max) + 1;

  CaseRow rowOf(int cell) => rows.firstWhere((r) => r.cells.contains(cell));

  BookcasePlan withEvenRow(int columns) => BookcasePlan([...rows, CaseRow.even(nextId, columns)]);

  BookcasePlan withoutRow(int id) => BookcasePlan([
    for (final r in rows)
      if (r.id != id) r,
  ]);

  BookcasePlan withRow(CaseRow row) =>
      BookcasePlan([for (final r in rows) r.id == row.id ? row : r]);

  BookcasePlan withHeight(int row, double height) =>
      withRow(CaseRow(row, rowOf(row).walls, height: height));

  /// Сдвинуть стенку внутри своего ряда.
  BookcasePlan withWallAt(int id, double x) {
    final row = rowOf(id);
    return withRow(row.withWalls([for (final w in row.walls) w.id == id ? CaseWall(id, x) : w]));
  }

  Map<String, Object?> toJson() => {
    'rows': [
      for (final r in rows)
        {
          'id': r.id,
          if (r.height != 1) 'h': r.height,
          'walls': [
            for (final w in r.walls) [w.id, w.x],
          ],
        },
    ],
  };

  /// `null` — плана нет или он испорчен: стеллаж тогда ровный.
  static BookcasePlan? fromJson(Object? json) {
    if (json is! Map || json['rows'] is! List) return null;
    final rows = <CaseRow>[];
    final ids = <int>{};
    for (final r in json['rows'] as List) {
      if (r is! Map || r['id'] is! num || !ids.add((r['id'] as num).toInt())) return null;
      final walls = <CaseWall>[];
      for (final w in r['walls'] as List? ?? const []) {
        if (w is! List || w.length != 2 || w[0] is! num || w[1] is! num) return null;
        final (id, x) = ((w[0] as num).toInt(), (w[1] as num).toDouble());
        if (!ids.add(id) || !(x > 0 && x < 1)) return null;
        walls.add(CaseWall(id, x));
      }
      final height = (r['h'] as num?)?.toDouble() ?? 1;
      rows.add(CaseRow((r['id'] as num).toInt(), const [], height: height).withWalls(walls));
    }
    return rows.isEmpty ? null : BookcasePlan(rows);
  }

  @override
  bool operator ==(Object other) =>
      other is BookcasePlan &&
      other.rows.length == rows.length &&
      Iterable<int>.generate(rows.length).every((i) => other.rows[i] == rows[i]);

  @override
  int get hashCode => Object.hashAll(rows);
}

extension BookcaseOnShelf on Shelf {
  /// Ячейка каждой вещи в стеллаже [plan]. Порядок вещей на полке главнее: он один для всех
  /// устройств, и на телефоне его меняют, не видя ячеек. Поэтому вещь, чья ячейка спорит
  /// с порядком (или ещё не выбрана), стоит там же, где вещь перед ней.
  List<int> cellsIn(BookcasePlan plan) {
    final cells = plan.cells;
    final rank = {for (final (i, c) in cells.indexed) c: i};
    final wanted = [for (final i in items) rank[i.cell]];
    // Цикл живёт в одной ячейке — той, где его первая книга.
    for (var i = 0; i < items.length;) {
      var end = i + 1;
      final group = items[i].group;
      while (group != null && end < items.length && items[end].group == group) {
        end++;
      }
      if (end > i + 1) {
        final first = wanted.sublist(i, end).nonNulls.firstOrNull;
        wanted.fillRange(i, end, first);
      }
      i = end;
    }
    // Самая длинная неубывающая цепочка ячеек остаётся на местах.
    final tails = <int>[];
    final before = List<int?>.filled(items.length, null);
    for (final (i, r) in wanted.indexed) {
      if (r == null) continue;
      var (lo, hi) = (0, tails.length);
      while (lo < hi) {
        final mid = (lo + hi) ~/ 2;
        if (wanted[tails[mid]]! <= r) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      if (lo > 0) before[i] = tails[lo - 1];
      lo == tails.length ? tails.add(i) : tails[lo] = i;
    }
    final kept = <int>{};
    for (int? i = tails.lastOrNull; i != null; i = before[i]) {
      kept.add(i);
    }
    var now = kept.isEmpty ? 0 : wanted[kept.reduce(math.min)]!;
    return [
      for (var i = 0; i < items.length; i++) cells[kept.contains(i) ? now = wanted[i]! : now],
    ];
  }

  /// Вещи с мест [what] — в ячейке [cell].
  Shelf inCell(Set<int> what, int? cell) => copyWith(
    items: [for (final (i, item) in items.indexed) what.contains(i) ? item.inCell(cell) : item],
  );

  /// Стеллаж [plan], вещи — в ячейках [cells].
  Shelf inCase(BookcasePlan plan, List<int> cells) =>
      copyWith(plan: plan, items: [for (final (i, item) in items.indexed) item.inCell(cells[i])]);

  /// Убрать стенку: её вещи переходят в ячейку слева.
  Shelf withoutWall(int id) {
    final plan = this.plan!;
    final row = plan.rowOf(id);
    final left = row.cells[row.cells.indexOf(id) - 1];
    return copyWith(
      plan: plan.withRow(row.withWalls(row.walls.where((w) => w.id != id))),
      items: [for (final i in items) i.cell == id ? i.inCell(left) : i],
    );
  }

  /// Поставить стенку [id] в ряд [row] на место [x]. Вещи разделённой ячейки, начиная
  /// с номера [from], переходят в новую.
  Shelf withWall(int id, {required int row, required double x, required int from}) {
    final plan = this.plan!;
    final old = plan.rowOf(row);
    final next = old.withWalls([...old.walls, CaseWall(id, x)]);
    final left = next.cells[next.cells.indexOf(id) - 1];
    return copyWith(
      plan: plan.withRow(next),
      items: [
        for (final (i, item) in items.indexed)
          i >= from && item.cell == left ? item.inCell(id) : item,
      ],
    );
  }

  /// Ровные клетки, по [columns] в ряду: что стояло вместе, вместе и остаётся.
  Shelf evenCase(int columns) {
    final old = plan!;
    final from = old.cells;
    final places = [for (final c in cellsIn(old)) from.indexOf(c)];
    final need = places.fold(0, math.max) ~/ columns + 1;
    final next = BookcasePlan.even(columns: columns, rows: math.max(old.rows.length, need));
    final cells = next.cells;
    return inCase(next, [for (final p in places) cells[p]]);
  }
}
