import 'package:material_ui/material_ui.dart';

import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_editor_parts.dart';
import 'book_finder.dart';
import 'widgets.dart';

/// Что можно подставить из найденного.
enum FoundField {
  cover('Обложка'),
  title('Название'),
  author('Автор'),
  year('Год'),
  pages('Страниц'),
  description('Описание');

  const FoundField(this.label);

  final String label;

  /// Найденное значение текстом; пусто — не нашлось. Для обложки — что она есть.
  String of(FoundBook found) => switch (this) {
    cover => found.cover == null ? '' : 'есть',
    title => found.title,
    author => found.author,
    year => '${found.year ?? ''}',
    pages => '${found.pages ?? ''}',
    description => found.description,
  };
}

/// Нашлась книга: показать и спросить, что подставить. [current] — что в книге сейчас.
/// Пустые поля отмечены сразу, заполненные — нет: своё не затирается без спроса.
Future<Set<FoundField>?> showFoundBook(
  BuildContext context,
  FoundBook found,
  Map<FoundField, String> current,
) => showGlassDialog<Set<FoundField>>(
  context,
  maxWidth: 480,
  maxHeight: 760,
  builder: (_) => _FoundSheet(found: found, current: current),
);

class _FoundSheet extends StatefulWidget {
  const _FoundSheet({required this.found, required this.current});

  final FoundBook found;
  final Map<FoundField, String> current;

  @override
  State<_FoundSheet> createState() => _FoundSheetState();
}

class _FoundSheetState extends State<_FoundSheet> {
  late final _fields = [
    for (final f in FoundField.values)
      if (f.of(widget.found).isNotEmpty) f,
  ];
  late final _picked = {
    for (final f in _fields)
      if (_now(f).isEmpty) f,
  };

  String _now(FoundField f) => widget.current[f] ?? '';

  bool _same(FoundField f) => f != FoundField.cover && _now(f) == f.of(widget.found);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        SheetTitle(
          'Нашлась книга',
          note: 'Отметьте, что подставить. Источник: ${widget.found.sources.join(', ')}',
        ),
        Flexible(child: ListView(shrinkWrap: true, children: [for (final f in _fields) _row(f)])),
        AccentButton(
          label: _picked.isEmpty ? 'Ничего не менять' : 'Подставить',
          onPressed: () => Navigator.of(context).pop(_picked),
        ),
      ],
    ),
  );

  Widget _row(FoundField f) {
    final on = _picked.contains(f);
    final same = _same(f);
    final now = _now(f);
    final cover = widget.found.cover;
    final value = f.of(widget.found);
    return Semantics(
      button: !same,
      checked: same ? null : on,
      label: '${f.label}: $value',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: same ? null : () => setState(() => on ? _picked.remove(f) : _picked.add(f)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(f.label, style: TextStyle(fontSize: 12, color: Graphite.textMuted)),
                    if (f == FoundField.cover && cover != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(
                          cover,
                          height: 132,
                          errorBuilder: (_, _, _) => const Text('Картинка не открылась'),
                        ),
                      )
                    else
                      Text(
                        value,
                        maxLines: f == FoundField.description ? 5 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: f == FoundField.description ? 14 : 16,
                          height: 1.35,
                        ),
                      ),
                    if (same || now.isNotEmpty)
                      Text(
                        same
                            ? 'уже так'
                            : f == FoundField.cover || f == FoundField.description
                            ? 'заменит то, что есть сейчас'
                            : 'сейчас: $now',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Graphite.textFaint),
                      ),
                  ],
                ),
              ),
              if (!same)
                Container(
                  width: 26,
                  height: 26,
                  margin: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? Graphite.accent : null,
                    border: Border.all(color: on ? Graphite.accent : Graphite.textFaint),
                  ),
                  child: on
                      ? Center(child: LineIcon(Icons24.check, size: 14, color: Graphite.onAccent))
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

const barcodeIcon = 'M3 8V5h3M18 5h3v3M21 16v3h-3M6 19H3v-3M7 9v6M10 9v6M14 9v6M17 9v6';

/// Поле ISBN: номер, сканер штрихкода (если есть камера) и «Найти по номеру».
class IsbnField extends StatelessWidget {
  const IsbnField({
    super.key,
    required this.controller,
    required this.busy,
    required this.onFind,
    this.onScan,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onFind;

  /// `null` — на этом устройстве сканера нет.
  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      EditField(
        label: 'ISBN',
        controller: controller,
        hint: '978-5-…',
        onSubmitted: busy ? null : (_) => onFind(),
        trailing: onScan == null
            ? null
            : Tooltip(
                message: 'Сканировать штрихкод',
                child: Semantics(
                  button: true,
                  label: 'Сканировать штрихкод',
                  child: InkWell(
                    onTap: busy ? null : onScan,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(child: LineIcon(barcodeIcon, size: 22)),
                    ),
                  ),
                ),
              ),
      ),
      const SizedBox(height: 10),
      ValueListenableBuilder(
        valueListenable: controller,
        builder: (_, value, _) => QuietButton(
          label: busy ? 'Ищу книгу…' : 'Заполнить по номеру',
          onPressed: busy || value.text.trim().isEmpty ? null : onFind,
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Text(
          'Номер напечатан у штрихкода или на обороте титула. По нему Lumen найдёт обложку, '
          'автора, год, страницы и описание.',
          style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textFaint),
        ),
      ),
    ],
  );
}
