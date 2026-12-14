import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_look_art.dart' show lookColors;
import '../library/widgets.dart';
import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'decor_art.dart';
import 'plaque_art.dart';
import 'shelf_art.dart';
import 'shelf_sheets.dart';

/// Ответ окна таблички «Распустить группу».
const ungroupPlaque = 'ungroup';

/// Табличка группы: название, вид, цвет, где висит, размер. Вернёт [ShelfGroup],
/// [ungroupPlaque] или `null` (отмена).
Future<Object?> showPlaque(
  BuildContext context,
  ShelfGroup group, {
  required ShelfWood wood,
  bool isNew = false,
}) => showGlassDialog<Object>(
  context,
  maxWidth: 520,
  maxHeight: 760,
  builder: (_) => _PlaqueSheet(group: group, wood: wood, isNew: isNew),
);

class _PlaqueSheet extends StatefulWidget {
  const _PlaqueSheet({required this.group, required this.wood, required this.isNew});

  final ShelfGroup group;
  final ShelfWood wood;
  final bool isNew;

  @override
  State<_PlaqueSheet> createState() => _PlaqueSheetState();
}

class _PlaqueSheetState extends State<_PlaqueSheet> {
  late var _group = widget.group;
  late final _name = TextEditingController(text: widget.group.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  ShelfGroup get _named {
    final name = _name.text.trim();
    return _group.copyWith(name: name.isEmpty ? 'Группа' : name);
  }

  void _done() => Navigator.of(context).pop(_named);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Text(
          widget.isNew ? 'Новая группа' : 'Табличка',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        // Предпросмотр: табличка на кусочке полки.
        SizedBox(
          height: 70,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 40,
                right: 40,
                top: 28,
                child: Container(height: 12, decoration: plankOf(widget.wood)),
              ),
              if (_group.place != PlaquePlace.none)
                Positioned(
                  top: 32,
                  child: ListenableBuilder(
                    listenable: _name,
                    builder: (_, _) => Plaque(group: _named),
                  ),
                ),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              NameField(controller: _name, hint: 'Например, «Фэнтези»', onDone: _done),
              _label('Вид'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in PlaqueStyle.values)
                    _StyleTile(
                      style: s,
                      on: s == _group.style,
                      onTap: () => setState(() => _group = _group.copyWith(style: s)),
                    ),
                ],
              ),
              _label('Цвет'),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _dot(
                    plaqueBase(_group.style),
                    _group.color == null,
                    () => setState(() => _group = _group.copyWith(clearColor: true)),
                  ),
                  for (final c in lookColors)
                    _dot(
                      Color(c),
                      _group.color == c,
                      () => setState(() => _group = _group.copyWith(color: c)),
                    ),
                ],
              ),
              _label('Где'),
              Segments<PlaquePlace>(
                values: [for (final p in PlaquePlace.values) (p, p.title)],
                value: _group.place,
                onChanged: (p) => setState(() => _group = _group.copyWith(place: p)),
              ),
              _label('Размер'),
              ThickSlider(
                value: _group.size,
                label: 'Размер таблички',
                onChanged: (v) => setState(() => _group = _group.copyWith(size: v)),
              ),
              if (!widget.isNew) ...[
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(ungroupPlaque),
                  style: TextButton.styleFrom(foregroundColor: Graphite.textMuted),
                  child: const Text('Распустить группу'),
                ),
              ],
            ],
          ),
        ),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: OutlineButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop()),
            ),
            Expanded(
              child: AccentButton(label: widget.isNew ? 'Сделать' : 'Готово', onPressed: _done),
            ),
          ],
        ),
      ],
    ),
  );

  static Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(text, style: const TextStyle(fontSize: 13, color: Graphite.textMuted)),
  );

  static Widget _dot(Color color, bool on, VoidCallback onTap) => Semantics(
    button: true,
    selected: on,
    label: 'Цвет таблички',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: on ? Graphite.accent : Graphite.glassBorder,
            width: on ? 2.5 : 1,
          ),
        ),
      ),
    ),
  );
}

/// Плитка вида таблички: маленькая табличка с названием вида.
class _StyleTile extends StatelessWidget {
  const _StyleTile({required this.style, required this.on, required this.onTap});

  final PlaqueStyle style;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    label: style.title,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 86,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Graphite.glassFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? Graphite.accent : Graphite.glassBorder, width: on ? 2 : 1),
        ),
        child: Plaque(
          group: ShelfGroup(id: '', name: style.title, style: style, size: .2),
          scale: .9,
        ),
      ),
    ),
  );
}

/// Вкладка «Группы» в шторке «Украсить»: отметить книги → «Сделать группу»;
/// ниже — группы полки (нажать — табличка).
class GroupsPane extends StatelessWidget {
  const GroupsPane({
    super.key,
    required this.shelf,
    required this.things,
    required this.picked,
    required this.onPick,
    required this.onMake,
    required this.onGroup,
  });

  final Shelf shelf;
  final List<ShelfThing> things;
  final Set<int> picked;
  final ValueChanged<int> onPick;
  final VoidCallback onMake;
  final ValueChanged<ShelfGroup> onGroup;

  @override
  Widget build(BuildContext context) {
    final bookThings = [
      for (final t in things)
        if (t.book != null) t,
    ];
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        if (bookThings.isEmpty)
          const Text(
            'Поставьте на полку книги, потом их можно собрать в группу.',
            style: TextStyle(color: Graphite.textMuted),
          )
        else ...[
          const Text(
            'Отметьте книги — они встанут рядом, под ними повиснет табличка.',
            style: TextStyle(fontSize: 12, color: Graphite.textMuted),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 84,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final t in bookThings)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _PickCover(
                      thing: t,
                      on: picked.contains(t.index),
                      group: t.item.group == null ? null : shelf.groupById(t.item.group!),
                      onTap: () => onPick(t.index),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          AccentButton(
            label: picked.isEmpty
                ? 'Сделать группу'
                : 'Сделать группу: ${picked.length} ${books(picked.length)}',
            onPressed: picked.isEmpty ? null : onMake,
          ),
        ],
        if (shelf.groups.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Группы', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
          for (final g in shelf.groups)
            CheckRow(
              label: g.name,
              note: () {
                final n = shelf.items.where((i) => i.group == g.id).length;
                return '$n ${books(n)}';
              }(),
              leading: const LineIcon('M4 7h16v10H4zM8 12h8', size: 20),
              onTap: () => onGroup(g),
            ),
        ],
      ],
    );
  }
}

class _PickCover extends StatelessWidget {
  const _PickCover({
    required this.thing,
    required this.on,
    required this.group,
    required this.onTap,
  });

  final ShelfThing thing;
  final bool on;
  final ShelfGroup? group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    checked: on,
    label: '${thing.book!.title}${group == null ? '' : ', в группе «${group!.name}»'}',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 56,
        child: Stack(
          children: [
            AnimatedOpacity(
              opacity: on ? 1 : .55,
              duration: const Duration(milliseconds: 120),
              child: BookCover(book: thing.book!, radius: 6, titleSize: 6),
            ),
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? Graphite.accent : const Color(0x66000000),
                  border: Border.all(color: Graphite.accent, width: 1.5),
                ),
                child: on
                    ? const Center(
                        child: LineIcon('M5 12l5 5 9-10', size: 12, color: Graphite.onAccent),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
