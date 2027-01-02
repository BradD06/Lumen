import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../shell/profile_button.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'decor_art.dart';
import 'decor_editor.dart';
import 'figure.dart';
import 'gap_art.dart';
import 'hang_sheet.dart';
import 'shelf_art.dart';
import 'shelf_move.dart';
import 'shelf_sheets.dart';
import 'shelves_data.dart';
import 'toy_art.dart';

/// «Украсить полку»: рамки у вещей, перетаскивание, шторка с предметами и видом полки.
class DecorateScreen extends StatefulWidget {
  const DecorateScreen({super.key});

  @override
  State<DecorateScreen> createState() => _DecorateScreenState();
}

class _DecorateScreenState extends State<DecorateScreen> {
  var _tab = 0;

  /// Украшение на краю доски, которое сейчас настраивают.
  String? _hang;

  /// Украшение, которое сейчас тащат пальцем (сохраняется, когда отпустили).
  ShelfHang? _moving;

  /// Своё украшение поверх полки, которое сейчас настраивают, и оно же под пальцем.
  String? _toy;
  ShelfToy? _toyMoving;
  ToyRoom? _room;
  final _art = GlobalKey();

  /// Полка, как она сейчас нарисована.
  Shelf? _shelf;

  /// Пустое место, которое сейчас настраивают (номер вещи), и его ширина, пока её тянут.
  int? _gap;
  double? _gapWidth;
  final _scroll = ScrollController();

  /// На сколько досок под книгами сейчас можно повесить украшение.
  var _boards = 0;
  Future<ReadingDays>? _days;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _days ??= LibraryScope.of(context).store.readingDays();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save(Shelf shelf) =>
      LibraryScope.of(context).store.saveShelf(shelf.withoutGroups());

  /// Поставить новую вещь; у пустого места сразу открывается его ширина.
  Future<void> _add(Shelf shelf, ShelfItem item, [int? at]) async {
    HapticFeedback.selectionClick();
    final index = (at ?? shelf.items.length).clamp(0, shelf.items.length);
    setState(() {
      _hang = null;
      _toy = null;
      _gap = item.gap == null ? null : index;
    });
    await _save(shelf.copyWith(items: [...shelf.items]..insert(index, item)));
    // Пустое место в конце длинной полки иначе не найти.
    if (item.gap == null || at != null) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _dropGap(Shelf shelf, double width) async {
    final index = _gap;
    if (index == null) return;
    setState(() => _gapWidth = width);
    await _save(shelf.withGap(index, width));
    if (mounted) setState(() => _gapWidth = null);
  }

  /// «Своё украшение»: картинка без фона встаёт на доску посередине экрана, дальше её тащат
  /// куда угодно.
  Future<void> _addToy(Shelf shelf) async {
    final figure = await pickFigure(context, LibraryScope.of(context).store);
    if (figure == null || !mounted) return;
    await _putToy(shelf, figure);
  }

  Future<void> _putToy(Shelf shelf, Figure figure, {ShelfToy? like}) async {
    final toy = ShelfToy(
      id: newBookId(),
      figure: figure,
      size: like?.size ?? .7,
      tilt: like?.tilt ?? 0,
      flip: like?.flip ?? false,
    );
    final box = _art.currentContext?.findRenderObject() as RenderBox?;
    // Середина полки, которую видно между заголовком и шторкой.
    final screen = MediaQuery.sizeOf(context);
    final at = box?.globalToLocal(Offset(screen.width / 2, (screen.height - 200) / 2));
    HapticFeedback.selectionClick();
    _openToy(toy.id);
    await _save(shelf.withToy(at == null ? toy : _room?.stand(toy, at) ?? toy));
    _reveal(toy.id);
  }

  /// Прокрутить, если украшение спряталось под шторкой или заголовком.
  Future<void> _reveal(String id) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _room == null || !_scroll.hasClients) return;
    final box = _art.currentContext?.findRenderObject() as RenderBox?;
    final toy = _shelf?.toys.where((t) => t.id == id).firstOrNull;
    if (box == null || toy == null) return;
    final rect = box.localToGlobal(_room!.shownAt(toy).topLeft) & _room!.shownAt(toy).size;
    final media = MediaQuery.of(context);
    final top = media.padding.top + 70;
    final bottom = media.size.height - media.padding.bottom - _DecorSheet.tall - 50;
    final double by = rect.top < top || rect.height > bottom - top
        ? rect.top - top
        : math.max(0, rect.bottom - bottom);
    if (by == 0) return;
    _scroll.animateTo(
      (_scroll.offset + by).clamp(0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _openToy(String id) {
    setState(() {
      _toy = id;
      _hang = null;
      _gap = null;
    });
    _reveal(id);
  }

  Future<void> _dropToy(Shelf shelf, ShelfToy toy) async {
    setState(() => _toyMoving = toy);
    await _save(shelf.withToy(toy));
    if (!mounted) return;
    setState(() => _toyMoving = null);
    _reveal(toy.id);
  }

  /// Редактор украшения: свет, цвет, размер, наклон, фон.
  Future<void> _editToy(Shelf shelf, ShelfToy toy) async {
    final store = LibraryScope.of(context).store;
    final next = await showDecorEditor(context, (toy: toy, free: true), store);
    if (next == null || next.toy == toy || !mounted) return;
    await _save(shelf.withToy(next.toy));
    _reveal(toy.id);
  }

  /// Такое же украшение чуть правее и ниже.
  Future<void> _copyToy(Shelf shelf, ShelfToy toy) async {
    final room = _room;
    if (room == null) return;
    final copy = ShelfToy(
      id: newBookId(),
      figure: toy.figure,
      size: toy.size,
      tilt: toy.tilt,
      flip: toy.flip,
    );
    final rect = room.rectOf(toy);
    // У правого края копия встаёт слева, чтобы не спрятаться за оригиналом.
    final side = rect.center.dx + 30 > room.width ? -30.0 : 30.0;
    HapticFeedback.selectionClick();
    _openToy(copy.id);
    await _save(shelf.withToy(room.at(copy, rect.center + Offset(side, 12))));
    _reveal(copy.id);
  }

  /// Поставить украшение на доску между книгами, рядом с той, у которой оно было.
  Future<void> _toyBetween(Shelf shelf, ShelfToy toy) async {
    setState(() => _toy = null);
    final at = shelf.items.indexWhere((i) => i.bookId != null && i.bookId == toy.book);
    final figure = toy.figure.copyWith(size: ((toy.size - .35) / .65).clamp(0.0, 1.0));
    await _save(
      shelf
          .withoutToy(toy.id)
          .copyWith(
            items: [...shelf.items]
              ..insert(at < 0 ? shelf.items.length : at + 1, ShelfItem.figure(figure)),
          ),
    );
  }

  Future<void> _editFigure(Shelf shelf, int index) async {
    final items = [...shelf.items];
    final figure = items[index].figure;
    if (figure == null) return;
    final next = await showDecorEditor(context, (
      toy: ShelfToy(id: 'figure', figure: figure, size: figure.height),
      free: false,
    ), LibraryScope.of(context).store);
    if (next == null || !mounted) return;
    final toy = next.toy;
    if (next.free) return _putToy(shelf.without(index), toy.figure, like: toy);
    final edited = toy.figure.copyWith(size: ((toy.size - .35) / .65).clamp(0.0, 1.0));
    if (edited == figure) return;
    items[index] = ShelfItem.figure(edited, group: items[index].group);
    await _save(shelf.copyWith(items: items));
  }

  /// Новое украшение на край: на верхнюю доску (или на первую, если верхней нет),
  /// сразу открывается его настройка.
  void _addHang(Shelf shelf, HangKind kind) {
    HapticFeedback.selectionClick();
    final hang = ShelfHang.create(newBookId(), kind, row: shelf.crown ? -1 : 0);
    setState(() {
      _hang = hang.id;
      _gap = null;
      _toy = null;
    });
    _save(shelf.withHang(hang));
  }

  Future<void> _dropHang(Shelf shelf, ShelfHang hang) async {
    setState(() => _moving = hang);
    await _save(shelf.withHang(hang));
    if (mounted) setState(() => _moving = null);
  }

  void _openHang(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      _hang = id;
      _gap = null;
      _toy = null;
    });
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final saved = data.shelf;
      var shelf = _moving == null ? saved : saved.withHang(_moving!);
      if (_toyMoving != null) shelf = shelf.withToy(_toyMoving!);
      final toy = shelf.toys.where((t) => t.id == _toy).firstOrNull;
      if (_gap != null && _gapWidth != null) shelf = shelf.withGap(_gap!, _gapWidth!);
      final gap = _gap != null && _gap! < shelf.items.length ? shelf.items[_gap!].gap : null;
      _shelf = shelf;
      final things = data.thingsOf(shelf);
      final media = MediaQuery.of(context);
      final top = media.padding.top + TabPage.windowBar + ProfileButton.top;
      final count = things.where((t) => t.item.isBook).length;
      return ColoredBox(
        // Стену больше не выбирают (Брэд, 14.12.2026): полка на фоне приложения.
        color: Graphite.background,
        child: Stack(
          children: [
            ListView(
              controller: _scroll,
              padding: EdgeInsets.only(
                top: top + 64,
                bottom: _hang != null
                    ? 410
                    : toy != null
                    ? _DecorSheet.tall + media.padding.bottom + 60
                    : 340,
              ),
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: ShelfArt.marginFor(context)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      const Text(
                        'Украсить полку',
                        style: TextStyle(
                          fontSize: 32,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.4,
                        ),
                      ),
                      Text(
                        '$count ${books(count)} · ${shelf.wood.title}',
                        style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                      ),
                    ],
                  ),
                ),
                // Со своими украшениями место над полкой держит она сама.
                SizedBox(height: shelf.toys.isEmpty ? 54 : 0),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: ShelfArt.marginFor(context)),
                  child: ShelfArt(
                    key: _art,
                    scale: ShelfArt.sizeFor(context),
                    shelf: shelf,
                    things: things,
                    finished: data.finished,
                    editing: true,
                    onRemove: (i) {
                      setState(() => _gap = null);
                      _save(shelf.without(i));
                    },
                    onTurn: (i) => _save(shelf.posed(i, shelf.items[i].pose.next)),
                    onMove: (what, to) {
                      setState(() => _gap = null);
                      data.move(LibraryScope.of(context).store, shelf, what, to);
                    },
                    onDropItem: (item, at) => _add(shelf, item, at),
                    onFigure: (i) => _editFigure(shelf, i),
                    onGap: (i) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _gap = i;
                        _hang = null;
                        _toy = null;
                      });
                    },
                    selectedGap: _gap,
                    onGapMove: (w) => setState(() => _gapWidth = w),
                    onGapDrop: (w) => _dropGap(saved, w),
                    showCrown: true,
                    onHang: _openHang,
                    selectedHang: _hang,
                    onHangMove: (h) => setState(() => _moving = h),
                    onHangDrop: (h) => _dropHang(saved, h),
                    onToy: (id) {
                      HapticFeedback.selectionClick();
                      _openToy(id);
                    },
                    selectedToy: _toy,
                    onToyMove: (t) => setState(() => _toyMoving = t),
                    onToyDrop: (t) => _dropToy(saved, t),
                    onRoom: (r) => _room = r,
                    onBoards: (n) {
                      if (n != _boards && mounted) setState(() => _boards = n);
                    },
                  ),
                ),
              ],
            ),
            Positioned(
              top: top,
              right: 16,
              child: SizedBox(
                height: 44,
                child: AccentButton(
                  label: 'Готово',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _DecorSheet(
                tab: _tab,
                onTab: (t) => setState(() => _tab = t),
                shelf: shelf,
                days: _days,
                onAdd: (item) => _add(shelf, item),
                onFigure: () => _addToy(shelf),
                toyPanel: toy == null
                    ? null
                    : ToyPanel(
                        toy: toy,
                        last: shelf.toys.last.id == toy.id,
                        onChanged: (t) => _save(saved.withToy(t)),
                        onEdit: () => _editToy(saved, toy),
                        onCopy: () => _copyToy(saved, toy),
                        onBetween: () => _toyBetween(saved, toy),
                        onTop: () => _save(saved.withoutToy(toy.id).withToy(toy)),
                        onRemove: () {
                          setState(() => _toy = null);
                          _save(saved.withoutToy(toy.id));
                        },
                        onDone: () => setState(() => _toy = null),
                      ),
                onShelf: _save,
                onHang: (k) => _addHang(shelf, k),
                hang: shelf.hangs.where((h) => h.id == _hang).firstOrNull,
                boards: _boards,
                onHangDone: () => setState(() => _hang = null),
                gap: gap,
                onGap: (w) => _save(shelf.withGap(_gap!, w)),
                onGapRemove: () {
                  final next = shelf.without(_gap!);
                  setState(() => _gap = null);
                  _save(next);
                },
                onGapDone: () => setState(() => _gap = null),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Шторка «Украсить»: «Предметы» (новые открываются за дни чтения), «На край»
/// (гирлянды, сосульки, горшки — висят на доске) и «Полка» (вид). Нажали на украшение
/// на краю, на своё или на пустое место — вместо вкладок его настройка.
class _DecorSheet extends StatelessWidget {
  const _DecorSheet({
    required this.tab,
    required this.onTab,
    required this.shelf,
    required this.days,
    required this.onAdd,
    required this.onFigure,
    required this.onShelf,
    required this.onHang,
    required this.hang,
    required this.boards,
    required this.onHangDone,
    required this.gap,
    required this.onGap,
    required this.onGapRemove,
    required this.onGapDone,
    this.toyPanel,
  });

  /// Высота шторки, когда в ней настройка украшения.
  static const tall = 360.0;

  /// Настройка своего украшения; `null` — его не настраивают.
  final Widget? toyPanel;

  /// Ширина пустого места, которое настраивают.
  final double? gap;
  final ValueChanged<double> onGap;
  final VoidCallback onGapRemove;
  final VoidCallback onGapDone;

  final ValueChanged<HangKind> onHang;
  final ShelfHang? hang;
  final int boards;
  final VoidCallback onHangDone;

  final int tab;
  final ValueChanged<int> onTab;
  final Shelf shelf;
  final Future<ReadingDays>? days;
  final ValueChanged<ShelfItem> onAdd;
  final VoidCallback onFigure;
  final ValueChanged<Shelf> onShelf;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: GlassPanel(
          radius: 26,
          padding: EdgeInsets.fromLTRB(18, 14, 18, bottom + 14),
          child: SizedBox(
            height: hang != null || toyPanel != null
                ? tall
                : gap != null
                ? 250
                : 290,
            child: toyPanel != null
                ? toyPanel!
                : gap != null
                ? GapPanel(
                    width: gap!,
                    widest: ShelfArt.gapLimit(context),
                    onChanged: onGap,
                    onRemove: onGapRemove,
                    onDone: onGapDone,
                  )
                : hang != null
                ? HangPanel(
                    hang: hang!,
                    shelf: shelf,
                    boards: boards,
                    onChanged: (h) => onShelf(shelf.withHang(h)),
                    onTop: () => onShelf(shelf.withoutHang(hang!.id).withHang(hang!)),
                    onRemove: () {
                      onHangDone();
                      onShelf(shelf.withoutHang(hang!.id));
                    },
                    onDone: onHangDone,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 14,
                    children: [
                      Segments<int>(
                        values: const [(0, 'Предметы'), (3, 'На край'), (2, 'Полка')],
                        value: tab,
                        onChanged: onTab,
                      ),
                      Expanded(
                        child: switch (tab) {
                          0 => _items(),
                          3 => _hangs(),
                          _ => _look(),
                        },
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _items() => FutureBuilder<ReadingDays>(
    future: days,
    builder: (context, snap) {
      final total = snap.data?.total ?? 0;
      final today = DateTime.now();
      return ListView(
        padding: EdgeInsets.zero,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _FigureTile(onTap: onFigure),
              GapTile(onTap: () => onAdd(const ShelfItem.gap(ShelfItem.gapNew))),
              for (final d in Decor.values)
                // Гирлянда теперь висит на краю полки («На край»), а не стоит между книгами.
                if (d != Decor.garland)
                  _DecorTile(
                    decor: d,
                    open: d.available(readingDays: total, today: today),
                    left: d.unlockDays - total,
                    onTap: () => onAdd(ShelfItem.decor(d)),
                  ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Нажмите на предмет — он встанет в конец полки, или перетащите его на нужное место. '
            'Новые предметы открываются за дни, когда вы читали или слушали. '
            '«Своё фото» — любая ваша картинка: фон уберётся сам, а поставить его можно где угодно, '
            'хоть посадить на край доски. '
            '«Пустое место» — просвет между книгами любой ширины.',
            style: TextStyle(fontSize: 12, color: Graphite.textMuted),
          ),
        ],
      );
    },
  );

  Widget _hangs() {
    final today = DateTime.now();
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final k in HangKind.values)
              if (k.available(today)) HangTile(kind: k, onTap: () => onHang(k)),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Эти украшения висят на краю доски, а не стоят между книгами. Следующее висит поверх '
          'предыдущего — например, горшок поверх гирлянды. Нажмите на украшение на полке, '
          'чтобы поменять длину, провисание, цвет и доску.',
          style: TextStyle(fontSize: 12, color: Graphite.textMuted),
        ),
      ],
    );
  }

  Widget _look() => ListView(
    padding: EdgeInsets.zero,
    children: [
      Text('Дерево', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
      const SizedBox(height: 8),
      Segments<ShelfWood>(
        values: [for (final w in ShelfWood.values) (w, w.title)],
        value: shelf.wood,
        onChanged: (w) => onShelf(shelf.copyWith(wood: w)),
      ),
      const SizedBox(height: 10),
      SwitchRow(
        label: 'Подсветка',
        value: shelf.lit,
        onChanged: (v) => onShelf(shelf.copyWith(lit: v)),
      ),
      SwitchRow(
        label: 'Верхняя полка для украшений',
        value: shelf.crown,
        onChanged: (v) => onShelf(shelf.copyWith(crown: v)),
      ),
    ],
  );
}

class _DecorTile extends StatelessWidget {
  const _DecorTile({
    required this.decor,
    required this.open,
    required this.left,
    required this.onTap,
  });

  final Decor decor;
  final bool open;
  final int left;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (w, h, _) = decorArt(decor);
    final tile = Container(
      width: 92,
      height: 112,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Graphite.glassFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Graphite.glassBorder),
      ),
      child: Column(
        spacing: 6,
        children: [
          Expanded(
            child: Opacity(
              opacity: open ? 1 : .3,
              child: FittedBox(child: DecorPicture(decor: decor, scale: .7)),
            ),
          ),
          Text(
            open ? decor.title : 'через $left дн.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: open ? Graphite.text : Graphite.textFaint),
          ),
        ],
      ),
    );
    return Semantics(
      button: open,
      label: open ? decor.title : '${decor.title}: откроется через $left дн. чтения',
      excludeSemantics: true,
      child: open
          ? ShelfItemDraggable(
              item: ShelfItem.decor(decor),
              size: Size(w, h),
              picture: DecorPicture(decor: decor),
              child: GestureDetector(onTap: onTap, child: tile),
            )
          : tile,
    );
  }
}

/// Плитка «Своё украшение»: выбрать картинку.
class _FigureTile extends StatelessWidget {
  const _FigureTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Своё украшение',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 92,
        height: 112,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Graphite.glassFill,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Graphite.glassBorder),
        ),
        child: Column(
          spacing: 6,
          children: [
            Expanded(child: Center(child: LineIcon(figureIcon, size: 34))),
            Text(
              'Своё фото',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: Graphite.text),
            ),
          ],
        ),
      ),
    ),
  );
}
