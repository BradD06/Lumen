part of 'shelf_art.dart';

/// Что можно сделать со стеллажом кнопками в «Украсить». Ничего не сохраняет: возвращает полку,
/// какой она станет.
final class CaseTools {
  const CaseTools({required this.addWall, required this.addRow, required this.even});

  /// Поделить самую широкую ячейку; `null` — все уже узкие.
  final Shelf? Function() addWall;
  final Shelf Function() addRow;

  /// Ровные клетки.
  final Shelf Function() even;
}

/// Толщина стенок и досок.
const _side = 14.0;

/// Отступ вещей от стенок ячейки.
const _padLeft = 16.0;
const _padRight = 10.0;

/// Ближе друг к другу стенки не поставить.
const _leastCell = 84.0;

/// Книги стоят не на самом ребре доски, а чуть глубже.
const _caseStand = 5.0;

/// Ячейка: где она и что в ней видно (своё и то, что не поместилось раньше).
final class _Cell {
  _Cell(this.id, this.row, this.rect);

  final int id;
  final int row;
  final Rect rect;
  final things = <ShelfThing>[];

  double get inner => rect.width - _padLeft - _padRight;
}

/// Раскладка стеллажа.
final class _Case {
  const _Case({
    required this.shelf,
    required this.width,
    required this.columns,
    required this.standard,
    required this.cells,
    required this.height,
  });

  /// Полка, как она видна: план есть всегда, у каждой вещи — её ячейка.
  final Shelf shelf;
  final double width;

  /// Сколько квадратных клеток в ряду этого окна и какой они высоты.
  final int columns;
  final double standard;
  final List<_Cell> cells;
  final double height;

  BookcasePlan get plan => shelf.plan!;

  Iterable<_Cell> inRow(int row) => cells.where((c) => c.row == row);
}

/// Стеллаж с ячейками на широком экране (Брэд, 29.12.2026): вместо одной длинной полки —
/// квадратные клетки во всю ширину окна. Стенки и доски двигаются в «Украсить».
extension _CaseArt on ShelfArt {
  /// Ниже ряд не сделать: над книгами остаётся место для гирлянд.
  double get _leastRow => _row + 34;

  _Case _caseOf(Shelf shelf, double width, BookLooks? looks) {
    final columns = math.max(2, (width / 300).round());
    final standard = (width / columns - _side).clamp(262.0, 330.0);
    var plan = shelf.plan ?? BookcasePlan.even(columns: columns, rows: onPlace == null ? 1 : 2);
    final own = shelf.plan == null
        ? List.filled(shelf.items.length, plan.cells.first)
        : shelf.cellsIn(plan);
    // Самая узкая клетка ровного ряда — крайняя: в неё помещается любая вещь.
    final clear = width / columns - 1.5 * _side - _padLeft - _padRight;
    final byCell = <int, List<ShelfThing>>{};
    for (final t in things) {
      (byCell[own[t.index]] ??= []).add(_fit(t, clear));
    }
    final cells = <_Cell>[];
    var carry = <ShelfThing>[];
    var y = _side;
    // Что не поместилось, идёт в следующую ячейку, но своё место помнит; не хватило
    // ячеек — внизу появляется ещё один ряд.
    for (var r = 0; r < plan.rows.length || carry.isNotEmpty; r++) {
      if (r == plan.rows.length) plan = plan.withEvenRow(columns);
      final row = plan.rows[r];
      final height = (standard * row.height).clamp(_leastRow, 520.0);
      var left = _side;
      for (final (i, id) in row.cells.indexed) {
        final right = i < row.walls.length ? row.walls[i].x * width - _side / 2 : width - _side;
        final cell = _Cell(id, r, Rect.fromLTRB(left, y, math.max(left, right), y + height));
        carry = _fill(cell, [...carry, ...?byCell[id]], clear, looks);
        cells.add(cell);
        left = right + _side;
      }
      y += height + _side;
    }
    var settled = own;
    if (shelf.plan == null) {
      final shown = {
        for (final c in cells)
          for (final t in c.things) t.index: c.id,
      };
      var now = plan.cells.first;
      settled = [for (var i = 0; i < own.length; i++) now = shown[i] ?? now];
    }
    return _Case(
      shelf: shelf.inCase(plan, settled),
      width: width,
      columns: columns,
      standard: standard,
      cells: cells,
      height: y,
    );
  }

  /// Поставить [queue] в ячейку; возвращает то, что не поместилось. Цикл едет целиком, если
  /// помещается в обычную клетку.
  List<ShelfThing> _fill(_Cell cell, List<ShelfThing> queue, double clear, BookLooks? looks) {
    final rest = <ShelfThing>[];
    var used = 0.0;
    for (final (group, units) in _runs(queue, looks)) {
      final whole = group != null && _unitsWidth(units, looks) <= clear;
      for (final part
          in whole
              ? [units]
              : [
                  for (final u in units) [u],
                ]) {
        final width = _unitsWidth(part, looks);
        final fits =
            used + width <= cell.inner || (cell.things.isEmpty && cell.inner >= clear - .5);
        (rest.isEmpty && fits ? cell.things : rest).addAll(part.expand((u) => u));
        used += width + _gap;
      }
    }
    return rest;
  }

  /// Стенку [id] тянут: она стала на [x] (в точках), палец на высоте [y]. Второе — где
  /// показать линейку: стенка встала вровень с соседними рядами или с ровной клеткой.
  (Shelf, double?) _wallTo(_Case c, int id, double x, double y, BookLooks? looks) {
    final plan = c.plan;
    final from = plan.rowOf(id);
    final at = c.cells.lastWhere((s) => s.rect.top - _side / 2 <= y, orElse: () => c.cells.first);
    final to = plan.rows[at.row];
    final marks = [
      for (final r in plan.rows)
        if (r.id != to.id)
          for (final w in r.walls)
            if (w.id != id) w.x * c.width,
      for (var i = 1; i < c.columns; i++) i * c.width / c.columns,
    ];
    double? snap;
    for (final m in marks) {
      if ((m - x).abs() < 9 && (snap == null || (m - x).abs() < (snap - x).abs())) snap = m;
    }
    final others = [
      for (final w in to.walls)
        if (w.id != id) w.x * c.width,
    ];
    final edges = [_side / 2, ...others, c.width - _side / 2];
    double? best;
    final want = snap ?? x;
    for (var i = 1; i < edges.length; i++) {
      final (lo, hi) = (edges[i - 1] + _leastCell, edges[i] - _leastCell);
      if (lo > hi) continue;
      final v = want.clamp(lo, hi);
      if (best == null || (v - want).abs() < (best - want).abs()) best = v;
    }
    if (best == null) return (c.shelf, null);
    final guide = best == snap ? best / c.width : null;
    int before(CaseRow r, double x) => r.walls.where((w) => w.id != id && w.x * c.width < x).length;
    final now = from.walls.firstWhere((w) => w.id == id).x * c.width;
    if (to.id == from.id && before(to, best) == before(from, now)) {
      return (c.shelf.copyWith(plan: plan.withWallAt(id, best / c.width)), guide);
    }
    return (_split(c.shelf.withoutWall(id), id, to.id, best, c.width, looks), guide);
  }

  /// Поставить стенку [id] в ряд [row] на [x]: вещи правее неё — в новой ячейке. Цикл стенка
  /// не режет.
  Shelf _split(Shelf shelf, int id, int row, double x, double width, BookLooks? looks) {
    final c = _caseOf(shelf, width, looks);
    final index = c.plan.rows.indexWhere((r) => r.id == row);
    final cell = c.inRow(index).lastWhere((s) => s.rect.left <= x);
    var from = cell.things.isEmpty ? 0 : cell.things.last.index + 1;
    var at = cell.rect.left + _padLeft;
    search:
    for (final (group, units) in _runs(cell.things, looks)) {
      for (final unit in units) {
        at += _unitWidth(unit, looks);
        if (at > x - _side / 2 - _padRight) {
          from = (group == null ? unit : units.first).first.index;
          break search;
        }
        at += _gap;
      }
    }
    return shelf.withWall(id, row: row, x: x / width, from: from);
  }

  CaseTools _toolsOf(_Case c, BookLooks? looks) => CaseTools(
    addWall: () {
      final wide = c.cells.reduce((a, b) => b.rect.width > a.rect.width + .5 ? b : a);
      if (wide.rect.width < 2 * _leastCell) return null;
      final row = c.plan.rows[wide.row].id;
      return _split(c.shelf, c.plan.nextId, row, wide.rect.center.dx, c.width, looks);
    },
    addRow: () => c.shelf.copyWith(plan: c.plan.withEvenRow(c.columns)),
    even: () => c.shelf.evenCase(c.columns),
  );

  Widget _caseArt(BuildContext context, double width) {
    final looks = BookLooksScope.maybeOf(context);
    final c = _caseOf(shelf, width, looks);
    final rows = c.plan.rows.length;
    if (onBoards != null || onTools != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onBoards?.call(rows - 1);
        onTools?.call(_toolsOf(c, looks));
      });
    }
    // Украшения висят с потолка ряда: −1 — с верхней доски стеллажа.
    final planks = {for (var r = 0; r < rows; r++) r - 1: c.inRow(r).first.rect.top};
    final inner = width - 2 * _side;
    final placed = [
      for (final hang in shelf.hangs)
        if (planks[hang.row] case final top?)
          (hang, hangRect(hang, inner, scale).shift(Offset(_side, top))),
    ];
    List<Widget> hangs() => [
      for (final (hang, rect) in placed)
        _hang(
          hang,
          rect,
          inner,
          (m) => _moved(hang, rect, m, planks, inner),
          openings: [for (final s in c.inRow(hang.row + 1)) (s.rect.left, s.rect.right)],
        ),
    ];
    // Свет гирлянд не выходит за стеллаж.
    Widget hung() => Positioned.fill(
      child: ClipRect(child: Stack(children: hangs())),
    );
    double books(_Cell s) => s.rect.bottom - _caseStand - _row;
    final layouts = [
      for (final s in c.cells)
        _layoutOf(s.things, looks, s.rect.width, full: false, from: _padLeft),
    ];
    final art = SizedBox(
      height: c.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: CasePainter(
                  cells: [for (final s in c.cells) s.rect],
                  wood: shelf.wood,
                  light: Graphite.isLight,
                  lit: shelf.lit,
                ),
              ),
            ),
          ),
          if (!editing) hung(),
          for (final s in c.cells)
            if (s.things.isNotEmpty)
              Positioned(
                key: ValueKey('cell-${s.id}'),
                left: s.rect.left + _padLeft,
                top: books(s),
                height: _row,
                width: s.inner,
                child: OverflowBox(
                  alignment: Alignment.bottomLeft,
                  maxWidth: double.infinity,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: _gap,
                    children: [
                      for (final unit in _units(s.things, looks))
                        // Одна очень широкая вещь (фигурка) уменьшается под клетку.
                        if (_unitWidth(unit, looks) > s.inner)
                          SizedBox(
                            width: s.inner,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.bottomLeft,
                              child: _unit(context, unit, looks),
                            ),
                          )
                        else
                          _unit(context, unit, looks),
                    ],
                  ),
                ),
              ),
          if (editing) hung(),
          for (final (hang, rect) in placed)
            if (hang.id == selectedHang && _canDrag) ..._handles(hang, rect, inner),
          for (final (i, s) in c.cells.indexed)
            ..._plaquesOf(
              layouts[i],
              s.rect.width,
              s.rect.bottom - 4 - _row - _plaqueDrop - layouts[i].top,
              looks,
              dx: s.rect.left,
            ),
          if (editing && onPlan != null) ..._wallsOf(c, looks),
          for (final s in c.cells)
            ?_gapHandle(
              s.things,
              s.rect.left + _padLeft,
              s.rect.right - _padRight,
              books(s),
              looks,
            ),
          if (guide case final x?)
            Positioned(
              left: x * width - 1,
              width: 2,
              top: -8,
              bottom: -8,
              child: IgnorePointer(child: ColoredBox(color: Graphite.accent)),
            ),
        ],
      ),
    );
    if (onPlace == null) return art;
    final slots = _caseSlots(c, books, looks);
    return ShelfDragLayer(
      find: (p, drag) {
        // Доски и стенки — тоже чьи-то: ближайшая ячейка.
        double off(Rect r) =>
            math.max(0.0, math.max(r.left - p.dx, p.dx - r.right)) +
            math.max(0.0, math.max(r.top - p.dy, p.dy - r.bottom));
        final cell = c.cells.indexed.reduce((a, b) => off(b.$2.rect) < off(a.$2.rect) ? b : a);
        return ShelfSlot.nearest([slots[cell.$1]], p, drag);
      },
      onDrop: (drag, slot) => drag.item != null
          ? onDropItem?.call(c.shelf, drag.item!.inCell(slot.cell), slot.at)
          : onPlace!(c.shelf, drag.what, slot.at, slot.cell!),
      child: art,
    );
  }

  /// Места в каждой ячейке. Вещь, которая пришла сюда из-за тесноты, остаётся за своей
  /// ячейкой, и то, что поставили перед ней, — тоже.
  List<List<ShelfSlot>> _caseSlots(_Case c, double Function(_Cell) books, BookLooks? looks) {
    final items = c.shelf.items;
    final rank = {for (final (i, id) in c.plan.cells.indexed) id: i};
    ShelfThing? before;
    return [
      for (final (i, s) in c.cells.indexed)
        () {
          final next = c.cells.skip(i + 1).expand((s) => s.things).firstOrNull;
          var end = s.things.lastOrNull?.index;
          end = end == null ? items.indexWhere((t) => rank[t.cell]! > rank[s.id]!) : end + 1;
          final slots = _slotsIn(
            s.things,
            left: s.rect.left + _padLeft,
            top: books(s),
            before: before,
            next: next,
            end: end < 0 ? items.length : end,
            looks: looks,
            cellAt: (index) => index == null ? s.id : items[index].cell,
            area: s.rect,
          );
          before = s.things.lastOrNull ?? before;
          return slots;
        }(),
    ];
  }

  /// Стенки и доски, которые тянут пальцем или мышью.
  List<Widget> _wallsOf(_Case c, BookLooks? looks) {
    void drop((Shelf, double?) next) => onPlanDrop!(next.$1);
    void move((Shelf, double?) next) => onPlan!(next.$1, next.$2);
    (Shelf, double?) board(int row, double height) {
      var h = height.clamp(_leastRow, 520.0);
      if ((h - c.standard).abs() < 9) h = c.standard;
      return (c.shelf.copyWith(plan: c.plan.withHeight(row, h / c.standard)), null);
    }

    return [
      for (final (r, row) in c.plan.rows.indexed) ...[
        if (c.inRow(r).first.rect case final box) ...[
          if (box.bottom - box.top case final height)
            Positioned(
              key: ValueKey('board-${row.id}'),
              left: 0,
              right: 0,
              top: box.bottom - 5,
              height: _side + 10,
              child: _CaseGrip(
                label: 'Доска ${r + 1}: высота ряда',
                axis: Axis.vertical,
                begin: (_) =>
                    (m) => board(row.id, height + m.dy),
                step: (by) => board(row.id, height + by),
                onMove: move,
                onDrop: drop,
              ),
            ),
          for (final w in row.walls)
            if (w.x * c.width case final x) ...[
              Positioned(
                key: ValueKey('wall-${w.id}'),
                left: x - _side / 2 - 7,
                width: _side + 14,
                top: box.top,
                height: box.height,
                child: _CaseGrip(
                  label: 'Стенка: двигать',
                  axis: Axis.horizontal,
                  begin: (at) =>
                      (m) => _wallTo(c, w.id, x + m.dx, box.top + at.dy + m.dy, looks),
                  step: (by) => _wallTo(c, w.id, x + by, box.center.dy, looks),
                  onMove: move,
                  onDrop: drop,
                  onRemove: () => onPlanDrop!(c.shelf.withoutWall(w.id)),
                ),
              ),
              _cross(
                Offset(x, box.top + 26),
                'Убрать стенку',
                () => onPlanDrop!(c.shelf.withoutWall(w.id)),
              ),
            ],
          // Пустой ряд можно убрать, пока их больше двух.
          if (c.plan.rows.length > 2 &&
              c.inRow(r).every((s) => s.things.isEmpty) &&
              !c.shelf.items.any((i) => row.cells.contains(i.cell)))
            _cross(
              Offset(c.width - 34, box.bottom + _side / 2),
              'Убрать пустой ряд',
              () => onPlanDrop!(c.shelf.copyWith(plan: c.plan.withoutRow(row.id))),
            ),
        ],
      ],
    ];
  }

  Widget _cross(Offset at, String label, VoidCallback onTap) => Positioned(
    left: at.dx - 16,
    top: at.dy - 16,
    width: 32,
    height: 32,
    child: Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: Graphite.accent, shape: BoxShape.circle),
            child: Center(child: LineIcon(Icons24.close, size: 12, color: Graphite.onAccent)),
          ),
        ),
      ),
    ),
  );
}

/// Ручка стенки или доски: тянется пальцем и мышью, с клавиатуры — стрелками, Delete убирает.
class _CaseGrip extends StatefulWidget {
  const _CaseGrip({
    required this.label,
    required this.axis,
    required this.begin,
    required this.step,
    required this.onMove,
    required this.onDrop,
    this.onRemove,
  });

  final String label;

  /// Куда двигается: стенка — горизонтально, доска — вертикально.
  final Axis axis;
  final (Shelf, double?) Function(Offset moved) Function(Offset at) begin;
  final (Shelf, double?) Function(double by) step;
  final ValueChanged<(Shelf, double?)> onMove;
  final ValueChanged<(Shelf, double?)> onDrop;
  final VoidCallback? onRemove;

  @override
  State<_CaseGrip> createState() => _CaseGripState();
}

class _CaseGripState extends State<_CaseGrip> {
  var _bright = false;

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final wall = widget.axis == Axis.horizontal;
    final by = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft when wall => -20.0,
      LogicalKeyboardKey.arrowRight when wall => 20.0,
      LogicalKeyboardKey.arrowUp when !wall => -20.0,
      LogicalKeyboardKey.arrowDown when !wall => 20.0,
      _ => 0.0,
    };
    if (by != 0) {
      widget.onDrop(widget.step(by));
    } else if (widget.onRemove != null &&
        (e.logicalKey == LogicalKeyboardKey.delete ||
            e.logicalKey == LogicalKeyboardKey.backspace)) {
      widget.onRemove!();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final wall = widget.axis == Axis.horizontal;
    return Focus(
      onKeyEvent: _key,
      onFocusChange: (on) => setState(() => _bright = on),
      child: MouseRegion(
        cursor: wall ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow,
        onEnter: (_) => setState(() => _bright = true),
        onExit: (_) => setState(() => _bright = false),
        child: Semantics(
          container: true,
          label: widget.label,
          onIncrease: () => widget.onDrop(widget.step(20)),
          onDecrease: () => widget.onDrop(widget.step(-20)),
          child: HangGrip<(Shelf, double?)>(
            free: true,
            begin: widget.begin,
            onMove: widget.onMove,
            onDrop: widget.onDrop,
            child: ColoredBox(
              color: Colors.transparent,
              child: Center(
                child: AnimatedOpacity(
                  opacity: _bright ? 1 : .55,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    width: wall ? 6 : 52,
                    height: wall ? 52 : 6,
                    decoration: BoxDecoration(
                      color: Graphite.accent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0x99FFFFFF), width: .8),
                      boxShadow: [BoxShadow(color: Graphite.glassShadow, blurRadius: 6)],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
