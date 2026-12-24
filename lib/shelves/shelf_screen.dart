import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_actions.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../shell/profile_button.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_stage.dart';
import 'decor_art.dart';
import 'figure.dart';
import 'group_sheets.dart';
import 'hang_sheet.dart';
import 'shelf_art.dart';
import 'shelf_sheets.dart';
import 'shelves_data.dart';

/// Одна полка: стена своего цвета, полка с книгами и предметами.
/// «Украсить» — рамки у вещей, перетаскивание, шторка с предметами и видом полки.
class ShelfScreen extends StatefulWidget {
  const ShelfScreen({super.key, required this.shelfId, this.decorate = false});

  final String shelfId;

  /// Открыть сразу с панелью украшений.
  final bool decorate;

  @override
  State<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends State<ShelfScreen> {
  late var _decorating = widget.decorate;
  var _tab = 0;
  final _picked = <int>{};

  /// Украшение на краю доски, которое сейчас настраивают.
  String? _hang;

  /// Украшение, которое сейчас тащат пальцем (сохраняется, когда отпустили).
  ShelfHang? _moving;

  /// Сколько рядов книг на полке сейчас (на какую доску можно повесить украшение).
  var _rows = 1;
  String? _lifted;
  Future<ReadingDays>? _days;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _days ??= LibraryScope.of(context).store.readingDays();
  }

  Future<void> _save(Shelf shelf) => LibraryScope.of(context).store.saveShelf(shelf);

  Future<void> _bookMenu(ShelvesData data, Shelf shelf, ShelfThing thing, Rect rect) async {
    final book = thing.book!;
    setState(() => _lifted = book.id);
    final choice = await showBookStage(
      context,
      book: book,
      from: rect,
      fromSpine: !thing.item.front,
      actions: [
        bookActionRead,
        bookActionListen,
        bookActionEdit,
        (
          'turn',
          thing.item.front ? 'Поставить корешком' : 'Повернуть обложкой',
          'M4 12a8 8 0 0 1 14-5.3M20 4v5h-5M20 12a8 8 0 0 1-14 5.3M4 20v-5h5',
        ),
        ('shelf', 'На другую полку…', Icons24.books),
        if (thing.item.group != null) ('ungroup', 'Убрать из группы', 'M7 7l10 10M17 7L7 17'),
        if (shelf.rule == null) ('remove', 'Убрать с полки', 'M5 12h14'),
        bookActionStats,
      ],
      bottom: bookBottomActions,
    );
    if (!mounted) return;
    setState(() => _lifted = null);
    switch (choice) {
      case 'turn':
        _turn(data, shelf, thing.index);
      case 'ungroup':
        await _save(data.settled(shelf).outOfGroup(book.id));
      case 'remove':
        await _save(shelf.withoutBook(book.id));
      default:
        await runBookAction(
          context,
          book,
          choice,
          open: (mode) => openBookFrom(context, book, mode),
        );
    }
  }

  static PopupMenuItem<String> _item(String value, String label, String icon) => PopupMenuItem(
    value: value,
    child: Row(
      spacing: 24,
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
        LineIcon(icon, size: 18),
      ],
    ),
  );

  void _turn(ShelvesData data, Shelf shelf, int index) {
    final items = [...data.settled(shelf).items];
    items[index] = items[index].turned();
    _save(shelf.copyWith(items: items));
  }

  void _remove(ShelvesData data, Shelf shelf, int index) =>
      _save(data.settled(shelf).without(index));

  void _addDecor(ShelvesData data, Shelf shelf, Decor decor, [int? at]) {
    HapticFeedback.selectionClick();
    final items = [...data.settled(shelf).items];
    items.insert((at ?? items.length).clamp(0, items.length), ShelfItem.decor(decor));
    _save(shelf.copyWith(items: items));
  }

  /// «Своя фигурка»: картинка встаёт в конец полки, потом окно размера.
  Future<void> _addFigure(ShelvesData data, Shelf shelf) async {
    final store = LibraryScope.of(context).store;
    final figure = await pickFigure(context, store);
    if (figure == null || !mounted) return;
    final items = [...data.settled(shelf).items, ShelfItem.figure(figure)];
    await _save(shelf.copyWith(items: items));
    if (mounted) await _editFigure(data, shelf.copyWith(items: items), items.length - 1);
  }

  Future<void> _editFigure(ShelvesData data, Shelf shelf, int index) async {
    final items = [...data.settled(shelf).items];
    final figure = items[index].figure;
    if (figure == null) return;
    final next = await showFigureSheet(context, figure, LibraryScope.of(context).store);
    if (next == null || next == figure || !mounted) return;
    items[index] = ShelfItem.figure(next, group: items[index].group);
    await _save(shelf.copyWith(items: items));
  }

  /// Новое украшение на край: на верхнюю доску (или на первую, если верхней нет),
  /// сразу открывается его настройка.
  void _addHang(Shelf shelf, HangKind kind) {
    HapticFeedback.selectionClick();
    final hang = ShelfHang.create(newBookId(), kind, row: shelf.crown ? -1 : 0);
    setState(() => _hang = hang.id);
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
      _decorating = true;
      _hang = id;
    });
  }

  Future<void> _addBooks(ShelvesData data, Shelf shelf) async {
    final all = data.books.values.toList();
    final picked = await pickBooks(context, all, shelf.bookIds.toSet());
    if (picked == null) return;
    var next = shelf;
    for (final id in shelf.bookIds) {
      if (!picked.contains(id)) next = next.withoutBook(id);
    }
    for (final b in all) {
      if (picked.contains(b.id)) next = next.withBook(b.id);
    }
    await _save(next);
  }

  Future<void> _more(Shelf shelf, Offset at) async {
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      color: Graphite.sheetFill,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      position: RelativeRect.fromRect(at & const Size(1, 1), Offset.zero & overlay.size),
      items: [
        _item('rename', 'Переименовать', 'M4 20h4L19 9l-4-4L4 16zM13.5 6.5l4 4'),
        _item('delete', 'Удалить полку', Icons24.trash),
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'rename':
        final name = await askShelfName(context, shelf.name);
        if (name != null) await _save(shelf.copyWith(name: name));
      case 'delete':
        final ok = await confirm(
          context,
          title: 'Удалить полку?',
          text: 'Полка «${shelf.name}» пропадёт, а книги останутся в библиотеке.',
          action: 'Удалить',
        );
        if (!ok || !mounted) return;
        final store = LibraryScope.of(context).store;
        Navigator.of(context).pop();
        await store.deleteShelf(shelf.id);
    }
  }

  /// Размер табличек на полке общий: все одной высоты (Брэд, 21.12.2026).
  static Shelf _samePlaques(Shelf shelf, double size) =>
      shelf.copyWith(groups: [for (final g in shelf.groups) g.copyWith(size: size)]);

  Future<void> _makeGroup(ShelvesData data, Shelf shelf) async {
    final result = await showPlaque(
      context,
      ShelfGroup(id: newBookId(), name: '', size: shelf.groups.firstOrNull?.size ?? .5),
      wood: shelf.wood,
      isNew: true,
    );
    if (result is! ShelfGroup || !mounted) return;
    final picked = {..._picked};
    setState(_picked.clear);
    await _save(_samePlaques(data.settled(shelf).grouped(picked, result), result.size));
  }

  Future<void> _editGroup(ShelvesData data, Shelf shelf, ShelfGroup group) async {
    final settled = data.settled(shelf);
    final members = settled.groupBookIds(group.id).toSet();
    // В группу можно взять книгу с этой полки или (у обычной полки) из библиотеки.
    final onShelf = settled.bookIds.toSet();
    final result = await showPlaque(
      context,
      group,
      wood: shelf.wood,
      members: [for (final id in settled.groupBookIds(group.id)) ?data.books[id]],
      candidates: [
        for (final b in data.books.values)
          if (!members.contains(b.id) && (shelf.rule == null || onShelf.contains(b.id))) b,
      ],
    );
    if (!mounted) return;
    if (result == ungroupPlaque) {
      await _save(settled.ungrouped(group.id));
    } else if (result is GroupEdit) {
      final edited = settled.withGroup(result.group).withGroupBooks(group.id, result.books.toSet());
      await _save(_samePlaques(edited, result.group.size));
    }
  }

  /// Отмеченные на вкладке «Группы» книги — в готовую группу.
  Future<void> _addToGroup(ShelvesData data, Shelf shelf, ShelfGroup group) async {
    final settled = data.settled(shelf);
    final picked = {
      for (final i in _picked)
        if (i < settled.items.length) ?settled.items[i].bookId,
    };
    setState(_picked.clear);
    await _save(settled.withGroupBooks(group.id, {...settled.groupBookIds(group.id), ...picked}));
    if (mounted) showNotice(context, 'Добавлено в «${group.name}»');
  }

  Future<void> _setOnHome(ShelvesData data, Shelf shelf, bool on) async {
    // Первой бывает одна полка.
    for (final s in data.shelves) {
      if (s.id != shelf.id && s.onHome && on) await _save(s.copyWith(onHome: false));
    }
    await _save(shelf.copyWith(onHome: on));
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final saved = data.byId(widget.shelfId);
      if (saved == null) return ColoredBox(color: Graphite.background);
      final shelf = _moving == null ? saved : saved.withHang(_moving!);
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
              padding: EdgeInsets.fromLTRB(
                20,
                top + 64,
                20,
                _decorating ? (_hang != null ? 410 : 340) : 0,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 18,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              shelf.name,
                              style: const TextStyle(
                                fontSize: 32,
                                height: 1.15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.4,
                              ),
                            ),
                            Text(
                              [
                                '$count ${books(count)}',
                                shelf.wood.title,
                                if (shelf.rule != null) 'собирается сама',
                              ].join(' · '),
                              style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                            ),
                          ],
                        ),
                        if (!_decorating)
                          Row(
                            spacing: 10,
                            children: [
                              if (shelf.rule == null)
                                Expanded(
                                  child: AccentButton(
                                    label: 'Добавить',
                                    onPressed: () => _addBooks(data, shelf),
                                  ),
                                ),
                              Expanded(
                                child: QuietButton(
                                  label: 'Украсить',
                                  onPressed: () => setState(() => _decorating = true),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 18),
                        if (things.isEmpty && !_decorating)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              shelf.rule == null
                                  ? 'Полка пустая. Добавьте книги или поставьте предметы.'
                                  : 'Здесь появятся книги, которые вы дочитаете или дослушаете.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Graphite.textMuted),
                            ),
                          ),
                        ShelfArt(
                          scale: ShelfArt.sizeFor(context),
                          shelf: shelf,
                          things: things,
                          finished: data.finished,
                          editing: _decorating,
                          lifted: _lifted,
                          onBook: (book, rect) => _bookMenu(
                            data,
                            shelf,
                            things.firstWhere((t) => t.book?.id == book.id),
                            rect,
                          ),
                          onRemove: (i) => _remove(data, shelf, i),
                          onTurn: (i) => _turn(data, shelf, i),
                          onMove: (from, to) => _save(data.settled(shelf).moved(from, to)),
                          onDropDecor: (d, at) => _addDecor(data, shelf, d, at),
                          onGroup: (g) => _editGroup(data, shelf, g),
                          onFigure: (i) => _editFigure(data, shelf, i),
                          onMoveGroup: (id, to) => _save(data.settled(shelf).movedGroup(id, to)),
                          showCrown: true,
                          onHang: _openHang,
                          selectedHang: _decorating ? _hang : null,
                          onHangMove: (h) => setState(() => _moving = h),
                          onHangDrop: (h) => _dropHang(saved, h),
                          onRows: (n) {
                            if (n != _rows && mounted) setState(() => _rows = n);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_decorating) const BottomRoom(),
              ],
            ),
            Positioned(
              top: top,
              left: 16,
              child: GlassIconButton(
                icon: Icons24.back,
                label: 'Назад',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            Positioned(
              top: top,
              right: 16,
              child: _decorating
                  ? SizedBox(
                      height: 44,
                      child: AccentButton(
                        label: 'Готово',
                        onPressed: () => setState(() {
                          _decorating = false;
                          _hang = null;
                          _picked.clear();
                        }),
                      ),
                    )
                  : Builder(
                      builder: (context) => GlassIconButton(
                        icon: Icons24.more,
                        label: 'Ещё',
                        onPressed: () {
                          final box = context.findRenderObject()! as RenderBox;
                          _more(shelf, box.localToGlobal(box.size.bottomLeft(Offset.zero)));
                        },
                      ),
                    ),
            ),
            if (_decorating)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _DecorSheet(
                  tab: _tab,
                  onTab: (t) => setState(() => _tab = t),
                  shelf: shelf,
                  days: _days,
                  onDecor: (d) => _addDecor(data, shelf, d),
                  onFigure: () => _addFigure(data, shelf),
                  groups: GroupsPane(
                    shelf: shelf,
                    things: things,
                    picked: _picked,
                    onPick: (i) =>
                        setState(() => _picked.contains(i) ? _picked.remove(i) : _picked.add(i)),
                    onMake: () => _makeGroup(data, shelf),
                    onGroup: (g) => _editGroup(data, shelf, g),
                    onAddTo: (g) => _addToGroup(data, shelf, g),
                  ),
                  onShelf: _save,
                  onHome: (on) => _setOnHome(data, shelf, on),
                  onHang: (k) => _addHang(shelf, k),
                  hang: shelf.hangs.where((h) => h.id == _hang).firstOrNull,
                  rows: _rows,
                  onHangDone: () => setState(() => _hang = null),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Шторка «Украсить»: «Предметы» (новые открываются за дни чтения), «На край»
/// (гирлянды, сосульки, горшки — висят на доске), «Группы» (книги с табличкой) и «Полка»
/// (вид). Нажали на украшение на краю — вместо вкладок его настройка.
class _DecorSheet extends StatelessWidget {
  const _DecorSheet({
    required this.tab,
    required this.onTab,
    required this.shelf,
    required this.days,
    required this.onDecor,
    required this.onFigure,
    required this.groups,
    required this.onShelf,
    required this.onHome,
    required this.onHang,
    required this.hang,
    required this.rows,
    required this.onHangDone,
  });

  final ValueChanged<HangKind> onHang;
  final ShelfHang? hang;
  final int rows;
  final VoidCallback onHangDone;

  final int tab;
  final ValueChanged<int> onTab;
  final Shelf shelf;
  final Future<ReadingDays>? days;
  final ValueChanged<Decor> onDecor;
  final VoidCallback onFigure;
  final Widget groups;
  final ValueChanged<Shelf> onShelf;
  final ValueChanged<bool> onHome;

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
            height: hang != null ? 360 : 290,
            child: hang != null
                ? HangPanel(
                    hang: hang!,
                    shelf: shelf,
                    rows: rows,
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
                        values: const [
                          (0, 'Предметы'),
                          (3, 'На край'),
                          (1, 'Группы'),
                          (2, 'Полка'),
                        ],
                        value: tab,
                        onChanged: onTab,
                      ),
                      Expanded(
                        child: switch (tab) {
                          0 => _items(),
                          3 => _hangs(),
                          1 => groups,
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
              for (final d in Decor.values)
                // Гирлянда теперь висит на краю полки («На край»), а не стоит между книгами.
                if (d != Decor.garland)
                  _DecorTile(
                    decor: d,
                    open: d.available(readingDays: total, today: today),
                    left: d.unlockDays - total,
                    onTap: () => onDecor(d),
                  ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Нажмите на предмет — он встанет в конец полки, или перетащите его на нужное место. '
            'Новые предметы открываются за дни, когда вы читали или слушали. '
            '«Своя фигурка» — любая ваша картинка; нажмите на неё на полке, чтобы поменять размер.',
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
      SwitchRow(label: 'Первой в библиотеке', value: shelf.onHome, onChanged: onHome),
      SwitchRow(
        label: 'Собирать сама: дочитанные',
        value: shelf.rule == ShelfRule.finished,
        onChanged: (v) =>
            onShelf(v ? shelf.copyWith(rule: ShelfRule.finished) : shelf.copyWith(clearRule: true)),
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
          ? DecorDraggable(
              decor: decor,
              child: GestureDetector(onTap: onTap, child: tile),
            )
          : tile,
    );
  }
}

/// Плитка «Своя фигурка»: выбрать картинку.
class _FigureTile extends StatelessWidget {
  const _FigureTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Своя фигурка',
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
              'Фигурка',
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
