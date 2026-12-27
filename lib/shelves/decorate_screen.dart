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
import 'hang_sheet.dart';
import 'shelf_art.dart';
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

  /// Сколько рядов книг на полке сейчас (на какую доску можно повесить украшение).
  var _rows = 1;
  Future<ReadingDays>? _days;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _days ??= LibraryScope.of(context).store.readingDays();
  }

  Future<void> _save(Shelf shelf) => LibraryScope.of(context).store.saveShelf(shelf);

  void _addDecor(Shelf shelf, Decor decor, [int? at]) {
    HapticFeedback.selectionClick();
    final items = [...shelf.items];
    items.insert((at ?? items.length).clamp(0, items.length), ShelfItem.decor(decor));
    _save(shelf.copyWith(items: items));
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
    setState(() => _hang = id);
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final saved = data.shelf;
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
              padding: EdgeInsets.fromLTRB(20, top + 64, 20, _hang != null ? 410 : 340),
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
                        const SizedBox(height: 18),
                        ShelfArt(
                          scale: ShelfArt.sizeFor(context),
                          shelf: shelf,
                          things: things,
                          finished: data.finished,
                          editing: true,
                          onRemove: (i) => _save(shelf.without(i)),
                          onTurn: (i) => _save(shelf.turned(i)),
                          onMove: (from, to) => _save(shelf.moved(from, to)),
                          onDropDecor: (d, at) => _addDecor(shelf, d, at),
                          onFigure: (i) => _editFigure(shelf, i),
                          showCrown: true,
                          onHang: _openHang,
                          selectedHang: _hang,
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
                onDecor: (d) => _addDecor(shelf, d),
                onFigure: () => _addFigure(shelf),
                onShelf: _save,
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
/// (гирлянды, сосульки, горшки — висят на доске) и «Полка» (вид). Нажали на украшение
/// на краю — вместо вкладок его настройка.
class _DecorSheet extends StatelessWidget {
  const _DecorSheet({
    required this.tab,
    required this.onTab,
    required this.shelf,
    required this.days,
    required this.onDecor,
    required this.onFigure,
    required this.onShelf,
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
