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
import 'figure.dart';
import 'gap_art.dart';
import 'hang_sheet.dart';
import 'shelf_art.dart';
import 'shelf_move.dart';
import 'shelf_sheets.dart';
import 'shelves_data.dart';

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

  /// Стеллаж, пока тянут стенку или доску, и где показать линейку.
  Shelf? _draft;
  double? _guide;
  CaseTools? _tools;

  /// Полка, как она сохранена, и что было до правок: для «Отменить».
  Shelf? _saved;
  final _undo = <(Shelf, BookWorld?)>[];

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

  /// Сохранить правку, которую можно отменить.
  Future<void> _change(Shelf shelf) {
    _remember();
    return _save(shelf);
  }

  void _remember() {
    if (_saved case final saved?) setState(() => _undo.add((saved, null)));
    if (_undo.length > 50) _undo.removeAt(0);
  }

  /// Вернуть вещи, стенки и доски, какими они были до последней правки.
  Future<void> _back(Shelf now) async {
    final (was, world) = _undo.removeLast();
    setState(() => _gap = null);
    final store = LibraryScope.of(context).store;
    if (world != null) await store.saveWorld(world);
    if (!mounted) return;
    await _save(now.copyWith(items: was.items, plan: was.plan, clearPlan: was.plan == null));
  }

  Future<void> _dropPlan(Shelf shelf) async {
    HapticFeedback.selectionClick();
    setState(() {
      _draft = shelf;
      _guide = null;
      _gap = null;
    });
    await _change(shelf);
    if (mounted) setState(() => _draft = null);
  }

  Future<void> _move(ShelvesData data, Shelf shelf, Set<int> what, int to, [int? cell]) async {
    setState(() => _gap = null);
    final before = _saved;
    final world = await data.move(LibraryScope.of(context).store, shelf, what, to, cell: cell);
    if (mounted && before != null) setState(() => _undo.add((before, world)));
  }

  /// Поставить новую вещь; у пустого места сразу открывается его ширина.
  Future<void> _add(Shelf shelf, ShelfItem item, [int? at]) async {
    HapticFeedback.selectionClick();
    final index = (at ?? shelf.items.length).clamp(0, shelf.items.length);
    setState(() {
      _hang = null;
      _gap = item.gap == null ? null : index;
    });
    await _change(shelf.copyWith(items: [...shelf.items]..insert(index, item)));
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

  /// «Своя фигурка»: картинка встаёт в конец полки, потом окно размера.
  Future<void> _addFigure(Shelf shelf) async {
    final store = LibraryScope.of(context).store;
    final figure = await pickFigure(context, store);
    if (figure == null || !mounted) return;
    final items = [...shelf.items, ShelfItem.figure(figure)];
    await _save(shelf.copyWith(items: items));
    if (mounted) await _editFigure(shelf.copyWith(items: items), items.length - 1);
  }

  Future<void> _editFigure(Shelf shelf, int index) async {
    final items = [...shelf.items];
    final figure = items[index].figure;
    if (figure == null) return;
    final next = await showFigureSheet(context, figure, LibraryScope.of(context).store);
    if (next == null || next == figure || !mounted) return;
    items[index] = ShelfItem.figure(next, group: items[index].group, cell: items[index].cell);
    await _save(shelf.copyWith(items: items));
  }

  /// Новое украшение на край: на верхнюю доску (или на первую, если верхней нет),
  /// сразу открывается его настройка.
  void _addHang(Shelf shelf, HangKind kind) {
    HapticFeedback.selectionClick();
    final top = shelf.crown || ShelfArt.caseFor(context);
    final hang = ShelfHang.create(newBookId(), kind, row: top ? -1 : 0);
    setState(() {
      _hang = hang.id;
      _gap = null;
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
    });
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final saved = data.shelf;
      _saved = saved;
      final bookcase = ShelfArt.caseFor(context);
      var shelf = _draft ?? saved;
      if (_moving != null) shelf = shelf.withHang(_moving!);
      if (_gap != null && _gapWidth != null) shelf = shelf.withGap(_gap!, _gapWidth!);
      final gap = _gap != null && _gap! < shelf.items.length ? shelf.items[_gap!].gap : null;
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
              padding: EdgeInsets.only(top: top + 64, bottom: _hang != null ? 410 : 340),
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
                        '$count ${books(count)} · ${shelf.wood.title}'
                        '${bookcase ? ' · тяните стенки и доски, крестик убирает стенку' : ''}',
                        style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 54),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: ShelfArt.marginFor(context)),
                  child: ShelfArt(
                    scale: ShelfArt.sizeFor(context),
                    bookcase: bookcase,
                    shelf: shelf,
                    things: things,
                    finished: data.finished,
                    editing: true,
                    onRemove: (i) {
                      setState(() => _gap = null);
                      _change(shelf.without(i));
                    },
                    onTurn: (i) => _change(shelf.posed(i, shelf.items[i].pose.next)),
                    onMove: (what, to) => _move(data, shelf, what, to),
                    onPlace: (s, what, to, cell) => _move(data, s, what, to, cell),
                    onDropItem: _add,
                    onPlan: (s, guide) => setState(() {
                      _draft = s;
                      _guide = guide;
                    }),
                    onPlanDrop: _dropPlan,
                    guide: _guide,
                    onTools: bookcase ? (t) => _tools = t : null,
                    onFigure: (i) => _editFigure(shelf, i),
                    onGap: (i) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _gap = i;
                        _hang = null;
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
                child: Row(
                  spacing: 10,
                  children: [
                    if (bookcase)
                      QuietButton(
                        label: 'Отменить',
                        onPressed: _undo.isEmpty ? null : () => _back(saved),
                      ),
                    AccentButton(
                      label: 'Готово',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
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
                onFigure: () => _addFigure(shelf),
                onShelf: _save,
                tools: bookcase ? () => _tools : null,
                onPlan: _dropPlan,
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
/// на краю или на пустое место — вместо вкладок его настройка.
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
    required this.tools,
    required this.onPlan,
  });

  /// Кнопки стеллажа; `null` — окно узкое, стеллажа нет.
  final CaseTools? Function()? tools;
  final ValueChanged<Shelf> onPlan;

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
            height: hang != null
                ? 360
                : gap != null
                ? 250
                : 290,
            child: gap != null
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
                    shelf: tools == null ? shelf : shelf.copyWith(crown: true),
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
                        values: [
                          (0, 'Предметы'),
                          (3, 'На край'),
                          (2, tools == null ? 'Полка' : 'Стеллаж'),
                        ],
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
            '«Своя фигурка» — любая ваша картинка; нажмите на неё на полке, чтобы поменять размер. '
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
      if (tools case final tools?) ...[
        Row(
          spacing: 10,
          children: [
            for (final (label, next) in [
              ('Добавить стенку', () => tools()?.addWall()),
              ('Добавить ряд', () => tools()?.addRow()),
              ('Ровные клетки', () => tools()?.even()),
            ])
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: QuietButton(
                    label: label,
                    onPressed: () {
                      if (next() case final shelf?) onPlan(shelf);
                    },
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
      ],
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
      // У стеллажа верхняя доска есть всегда.
      if (tools == null)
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
