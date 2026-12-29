import 'dart:io';
import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/tab_page.dart';
import '../shelves/shelf_sheets.dart' show CheckRow;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_editor_parts.dart';
import 'widgets.dart';

// «Один мир» и персонажи для «Изменить книгу» (Брэд, 16.12.2026).

/// Окно «Один мир»: название и циклы/книги по порядку. Книга [bookId] с циклом [series] — та,
/// из которой его открыли; из библиотеки — `null`. Сохраняет мир само и вернёт `(id,)`;
/// `(null,)` — мир убрали, `null` — закрыли без изменений.
Future<(String?,)?> showWorldSheet(
  BuildContext context, {
  required BookStore store,
  String? bookId,
  String series = '',
  required BookWorld? world,
  required Map<String, String> titles,
  required Map<String, BookInfo> infos,
}) => showGlassDialog<(String?,)>(
  context,
  maxWidth: 520,
  maxHeight: 780,
  builder: (_) => _WorldSheet(
    store: store,
    bookId: bookId,
    series: series,
    world: world,
    titles: titles,
    infos: infos,
  ),
);

/// Спросить и удалить мир: книги, циклы и их места на полке остаются. `true` — удалили.
Future<bool> removeWorld(
  BuildContext context,
  BookStore store, {
  required String id,
  required String title,
}) async {
  final ok = await confirm(
    context,
    title: 'Удалить мир «$title»?',
    text: 'Книги и циклы останутся в библиотеке, но больше не будут связаны.',
    action: 'Удалить',
  );
  if (ok) await store.deleteWorld(id);
  return ok;
}

class _WorldSheet extends StatefulWidget {
  const _WorldSheet({
    required this.store,
    required this.bookId,
    required this.series,
    required this.world,
    required this.titles,
    required this.infos,
  });

  final BookStore store;
  final String? bookId;
  final String series;
  final BookWorld? world;
  final Map<String, String> titles;
  final Map<String, BookInfo> infos;

  @override
  State<_WorldSheet> createState() => _WorldSheetState();
}

class _WorldSheetState extends State<_WorldSheet> {
  late final _name = TextEditingController(text: widget.world?.title ?? '');
  late final _parts = [
    ...?widget.world?.parts,
    if (widget.world == null)
      if (widget.series.trim().isNotEmpty)
        WorldPart.series(widget.series.trim())
      else if (widget.bookId case final id?)
        WorldPart.book(id),
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Книги цикла [series] в библиотеке (с этой книгой — с её новым циклом из окна).
  int _count(String series) {
    var n = 0;
    for (final id in widget.titles.keys) {
      final s = id == widget.bookId ? widget.series : (widget.infos[id]?.series ?? '');
      if (labelKey(s) == labelKey(series)) n++;
    }
    return n;
  }

  bool _isHere(WorldPart p) =>
      (p.bookId != null && p.bookId == widget.bookId) ||
      (p.series != null &&
          widget.series.trim().isNotEmpty &&
          labelKey(p.series!) == labelKey(widget.series));

  (String, String) _describe(WorldPart p) {
    final here = _isHere(p) ? ' · эта книга здесь' : '';
    if (p.series case final s?) {
      final n = _count(s);
      return (s, 'цикл · $n ${_books(n)}$here');
    }
    return (widget.titles[p.bookId] ?? 'Книги нет в библиотеке', 'книга без цикла$here');
  }

  static String _books(int n) {
    final m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return 'книга';
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return 'книги';
    return 'книг';
  }

  Future<void> _add() async {
    final seriesNames = <String, String>{};
    for (final (id, info) in widget.infos.entries.map((e) => (e.key, e.value))) {
      final s = id == widget.bookId ? widget.series : info.series;
      if (s.trim().isNotEmpty) seriesNames.putIfAbsent(labelKey(s), () => s.trim());
    }
    if (widget.series.trim().isNotEmpty) {
      seriesNames.putIfAbsent(labelKey(widget.series), () => widget.series.trim());
    }
    final usedSeries = {for (final p in _parts) ?(p.series == null ? null : labelKey(p.series!))};
    final usedBooks = {for (final p in _parts) ?p.bookId};
    final books = [
      for (final MapEntry(key: id, value: title) in widget.titles.entries)
        if (!usedBooks.contains(id))
          if ((id == widget.bookId ? widget.series : widget.infos[id]?.series ?? '').trim().isEmpty)
            (id, title),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final picked = await showGlassDialog<WorldPart>(
      context,
      maxWidth: 440,
      maxHeight: 640,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        children: [
          const SheetTitle('Добавить', note: 'Цикл — все его книги по номерам'),
          const SizedBox(height: 8),
          for (final MapEntry(key: k, value: s) in seriesNames.entries)
            if (!usedSeries.contains(k))
              CheckRow(
                label: s,
                note: 'цикл',
                onTap: () => Navigator.of(context).pop(WorldPart.series(s)),
              ),
          for (final (id, title) in books)
            CheckRow(
              label: title,
              note: 'книга',
              onTap: () => Navigator.of(context).pop(WorldPart.book(id)),
            ),
          if (seriesNames.keys.every(usedSeries.contains) && books.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Больше нечего добавить. Цикл книги пишут в поле «Цикл».',
                style: TextStyle(color: Graphite.textMuted),
              ),
            ),
        ],
      ),
    );
    if (picked != null) setState(() => _parts.add(picked));
  }

  Future<void> _save() async {
    if (_parts.isEmpty) {
      await _delete();
      return;
    }
    // Без названия мир зовётся по первому циклу или книге: «Готово» всегда сохраняет.
    final typed = _name.text.trim();
    final first = _parts.first;
    final title = typed.isNotEmpty
        ? typed
        : first.series ?? widget.titles[first.bookId]?.trim() ?? 'Мир';
    final id = widget.world?.id ?? 'w${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    await widget.store.saveWorld(BookWorld(id: id, title: title, parts: _parts));
    if (mounted) Navigator.of(context).pop((id,));
  }

  Future<void> _delete() async {
    if (widget.world case final world?) {
      if (!await removeWorld(context, widget.store, id: world.id, title: world.title)) return;
    }
    if (mounted) Navigator.of(context).pop((null,));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const SheetTitle(
          'Один мир',
          note: 'Так они стоят на полке. Переставите там, поменяется и список',
        ),
        EditField(label: 'Название', controller: _name, hint: 'например, Мир Северных морей'),
        const FieldLabel('По порядку'),
        Flexible(
          child: Glass(
            radius: 16,
            shadow: false,
            child: Material(
              type: MaterialType.transparency,
              child: ReorderableListView(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) => setState(() {
                  _parts.insert(to, _parts.removeAt(from));
                }),
                footer: ListTile(
                  key: const ValueKey('add'),
                  onTap: _add,
                  leading: const LineIcon(plusIcon, size: 18),
                  title: const Text('Добавить цикл или книгу', style: TextStyle(fontSize: 15)),
                ),
                children: [
                  for (final (i, p) in _parts.indexed)
                    ListTile(
                      key: ValueKey(p),
                      leading: CircleAvatar(
                        radius: 13,
                        backgroundColor: _isHere(p) ? Graphite.accent : Graphite.glassFillStrong,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _isHere(p) ? Graphite.onAccent : Graphite.text,
                          ),
                        ),
                      ),
                      title: Text(
                        _describe(p).$1,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        _describe(p).$2,
                        style: TextStyle(fontSize: 12, color: Graphite.textFaint),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Убрать из мира',
                            onPressed: () => setState(() => _parts.removeAt(i)),
                            icon: LineIcon(Icons24.close, size: 16, color: Graphite.textFaint),
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: LineIcon(
                                'M9 6h.01M15 6h.01M9 12h.01M15 12h.01M9 18h.01M15 18h.01',
                                size: 18,
                                color: Graphite.textFaint,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Row(
          spacing: 10,
          children: [
            if (widget.world != null)
              Expanded(
                child: QuietButton(label: 'Удалить', onPressed: _delete),
              ),
            Expanded(
              child: AccentButton(label: 'Готово', onPressed: _save),
            ),
          ],
        ),
      ],
    ),
  );
}

// --- Персонажи -------------------------------------------------------------------

/// Персонажи книги: имя, кто это, картинка. Вернёт новый список или `null` (отмена).
Future<List<BookCharacter>?> showCharacters(
  BuildContext context, {
  required List<BookCharacter> characters,
  required BookStore store,
  required Future<String?> Function() pickPicture,
  required List<BookArt> arts,
}) => showGlassDialog<List<BookCharacter>>(
  context,
  maxWidth: 520,
  maxHeight: 780,
  builder: (_) =>
      _CharactersSheet(start: characters, store: store, pickPicture: pickPicture, arts: arts),
);

class _CharactersSheet extends StatefulWidget {
  const _CharactersSheet({
    required this.start,
    required this.store,
    required this.pickPicture,
    required this.arts,
  });

  final List<BookCharacter> start;
  final BookStore store;
  final Future<String?> Function() pickPicture;
  final List<BookArt> arts;

  @override
  State<_CharactersSheet> createState() => _CharactersSheetState();
}

class _CharactersSheetState extends State<_CharactersSheet> {
  late final _list = [...widget.start];

  Future<void> _edit([int? index]) async {
    final old = index == null ? null : _list[index];
    final result = await showGlassDialog<(BookCharacter?,)>(
      context,
      maxWidth: 460,
      maxHeight: 680,
      builder: (_) => _CharacterEditor(
        character:
            old ??
            BookCharacter(
              id: 'c${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
              name: '',
            ),
        isNew: old == null,
        store: widget.store,
        pickPicture: widget.pickPicture,
        arts: widget.arts,
      ),
    );
    if (result == null) return;
    setState(() {
      final c = result.$1;
      if (index == null) {
        if (c != null) _list.add(c);
      } else if (c == null) {
        _list.removeAt(index);
      } else {
        _list[index] = c;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const SheetTitle(
          'Персонажи',
          note: 'Кто есть кто в книге. Картинку можно взять из «Артов»',
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, c) in _list.indexed)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  onTap: () => _edit(i),
                  leading: CharacterAvatar(character: c, store: widget.store),
                  title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: c.about.isEmpty
                      ? null
                      : Text(
                          c.about,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: Graphite.textFaint),
                        ),
                  trailing: LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
                ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                onTap: _edit,
                leading: const SizedBox(width: 40, child: Center(child: LineIcon(plusIcon))),
                title: const Text('Добавить персонажа'),
              ),
            ],
          ),
        ),
        AccentButton(label: 'Готово', onPressed: () => Navigator.of(context).pop(_list)),
      ],
    ),
  );
}

/// Кружок персонажа: картинка или первая буква имени.
class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar({super.key, required this.character, required this.store, this.size = 40});

  final BookCharacter character;
  final BookStore store;
  final double size;

  @override
  Widget build(BuildContext context) {
    final path = character.picture == null ? null : store.picturePath(character.picture!);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: Graphite.glassFillStrong,
      backgroundImage: path == null ? null : FileImage(File(path)),
      child: path != null
          ? null
          : Text(
              character.name.isEmpty ? '?' : character.name.characters.first.toUpperCase(),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: math.max(12, size * .38)),
            ),
    );
  }
}

class _CharacterEditor extends StatefulWidget {
  const _CharacterEditor({
    required this.character,
    required this.isNew,
    required this.store,
    required this.pickPicture,
    required this.arts,
  });

  final BookCharacter character;
  final bool isNew;
  final BookStore store;
  final Future<String?> Function() pickPicture;
  final List<BookArt> arts;

  @override
  State<_CharacterEditor> createState() => _CharacterEditorState();
}

class _CharacterEditorState extends State<_CharacterEditor> {
  late final _name = TextEditingController(text: widget.character.name);
  late final _about = TextEditingController(text: widget.character.about);
  late String? _picture = widget.character.picture;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.character.copyWith(
      name: _name.text,
      picture: _picture,
      clearPicture: _picture == null,
    );
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      children: [
        SheetTitle(widget.isNew ? 'Новый персонаж' : 'Персонаж'),
        const SizedBox(height: 12),
        Center(
          child: CharacterAvatar(character: shown, store: widget.store, size: 84),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChipButton(
              label: 'Картинка',
              icon: cameraIcon,
              selected: false,
              onTap: () async {
                final name = await widget.pickPicture();
                if (name != null) setState(() => _picture = name);
              },
            ),
            for (final art in widget.arts.take(6))
              ChoiceChipButton(
                label: art.title.isEmpty ? 'Арт' : art.title,
                selected: _picture == art.picture,
                onTap: () => setState(() => _picture = art.picture),
              ),
            if (_picture != null)
              ChoiceChipButton(
                label: 'Без картинки',
                selected: false,
                onTap: () => setState(() => _picture = null),
              ),
          ],
        ),
        const SizedBox(height: 14),
        EditField(label: 'Имя', controller: _name, hint: 'Как зовут'),
        const SizedBox(height: 14),
        EditField(label: 'Кто это', controller: _about, hint: 'Пара слов о персонаже', lines: 3),
        const SizedBox(height: 18),
        Row(
          spacing: 10,
          children: [
            if (!widget.isNew)
              Expanded(
                child: QuietButton(
                  label: 'Удалить',
                  onPressed: () => Navigator.of(context).pop(const (null,)),
                ),
              ),
            Expanded(
              // Подсказка под окном не видна: без имени кнопка просто неактивна.
              child: ValueListenableBuilder(
                valueListenable: _name,
                builder: (context, value, _) => AccentButton(
                  label: 'Готово',
                  onPressed: value.text.trim().isEmpty
                      ? null
                      : () {
                          final name = _name.text.trim();
                          Navigator.of(context).pop((
                            widget.character.copyWith(
                              name: name,
                              about: _about.text.trim(),
                              picture: _picture,
                              clearPicture: _picture == null,
                            ),
                          ));
                        },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
