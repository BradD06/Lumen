import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/tab_page.dart';
import '../shelves/shelf_sheets.dart' show CheckRow, SwitchRow;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'widgets.dart';

// Кусочки «Изменить книгу» (Брэд, 16.12.2026): поля, чипы и маленькие окна —
// статус, оценка, жанры и теги, дата, язык, персонажи.

/// Подпись над полем.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Graphite.textMuted),
    ),
  );
}

/// Поле ввода в стекле, с подписью сверху.
class EditField extends StatelessWidget {
  const EditField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.lines = 1,
    this.number = false,
    this.center = false,
    this.trailing,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final int lines;
  final bool number;
  final bool center;

  /// Кнопка внутри поля справа.
  final Widget? trailing;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(label),
      Glass(
        radius: 14,
        shadow: false,
        padding: trailing == null
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
            : const EdgeInsets.fromLTRB(16, 3, 4, 3),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                onSubmitted: onSubmitted,
                minLines: lines,
                maxLines: lines == 1 ? 1 : lines + 6,
                textAlign: center ? TextAlign.center : TextAlign.start,
                keyboardType: number
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : (lines > 1 ? TextInputType.multiline : TextInputType.text),
                textCapitalization: number ? TextCapitalization.none : TextCapitalization.sentences,
                style: TextStyle(fontSize: 16, color: Graphite.text, height: 1.35),
                cursorColor: Graphite.text,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: hint,
                  hintStyle: TextStyle(color: Graphite.textFaint),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    ],
  );
}

/// Строка-кнопка в стекле: значок, подпись, пояснение и «›».
class PickRow extends StatelessWidget {
  const PickRow({
    super.key,
    this.icon,
    required this.label,
    this.note,
    this.trailing,
    required this.onTap,
  });

  final String? icon;
  final String label;
  final String? note;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Glass(
      radius: 14,
      shadow: false,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                spacing: 12,
                children: [
                  if (icon != null) LineIcon(icon!, size: 20, color: Graphite.textMuted),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        if (note != null)
                          Text(
                            note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: Graphite.textFaint),
                          ),
                      ],
                    ),
                  ),
                  ?trailing,
                  LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Чип: выбранный — белый, остальные — стекло.
class ChoiceChipButton extends StatelessWidget {
  const ChoiceChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.dashed = false,
    this.icon,
    this.trailing,
  });

  final String label;
  final bool selected;
  final bool dashed;
  final String? icon;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? Graphite.accent : Graphite.hairlineFill,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? Graphite.accent : Graphite.hairlineBorder,
          style: dashed ? BorderStyle.none : BorderStyle.solid,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: dashed
              ? ShapeDecoration(
                  shape: StadiumBorder(
                    side: BorderSide(color: Graphite.textFaint.withValues(alpha: .6)),
                  ),
                )
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (icon != null)
                LineIcon(icon!, size: 14, color: selected ? Graphite.onAccent : Graphite.text),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: selected ? Graphite.onAccent : Graphite.text,
                  ),
                ),
              ),
              if (trailing != null)
                LineIcon(
                  trailing!,
                  size: 14,
                  color: selected ? Graphite.onAccent : Graphite.textMuted,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Заголовок окна с крестиком.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            if (note != null)
              Text(note!, style: TextStyle(fontSize: 14, height: 1.35, color: Graphite.textMuted)),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Закрыть',
        onPressed: () => Navigator.of(context).pop(),
        icon: const LineIcon(Icons24.close, size: 18),
      ),
    ],
  );
}

const plusIcon = 'M12 5v14M5 12h14';
const chevronDownIcon = 'M6 9l6 6 6-6';
const starIcon = 'M12 2.8l2.8 5.8 6.3.9-4.6 4.4 1.1 6.3L12 17.2l-5.6 3 1.1-6.3L2.9 9.5l6.3-.9z';
const peopleIcon =
    'M9 11.5a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM2.5 20c.8-3.6 3.4-5.5 6.5-5.5s5.7 1.9 6.5 5.5'
    'M16 4.8a3.3 3.3 0 0 1 0 6.4M18 14.8c1.8.7 3 2.4 3.5 5.2';
const linkIcon =
    'M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1';
const cameraIcon = 'M4 8h3l2-3h6l2 3h3v11H4zM12 16.5a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z';
const frameIcon = 'M6 2v16h16M2 6h16v16';

// --- Статус --------------------------------------------------------------------

/// Выбрать статус; вернёт `(статус,)` или `(null,)` — «ставить само»; `null` — отмена.
Future<(ReadStatus?,)?> pickStatus(
  BuildContext context, {
  required ReadStatus? current,
  required ReadStatus auto,
}) => showGlassDialog<(ReadStatus?,)>(
  context,
  maxWidth: 420,
  maxHeight: 640,
  builder: (context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    children: [
      const SheetTitle('Статус'),
      const SizedBox(height: 8),
      CheckRow(
        label: 'Авто: ${auto.title}',
        note: 'по месту чтения',
        checked: current == null,
        onTap: () => Navigator.of(context).pop(const (null,)),
      ),
      for (final s in ReadStatus.values)
        CheckRow(
          label: s.title,
          checked: current == s,
          onTap: () => Navigator.of(context).pop((s,)),
        ),
      const SizedBox(height: 8),
      Text(
        '«Читаю» и «Дочитана» Lumen ставит сам, пока вы не выбрали статус. '
        'Статус меняет полку «Читаю» на главной и «Дочитаны» в библиотеке.',
        style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textFaint),
      ),
    ],
  ),
);

// --- Оценка ----------------------------------------------------------------------

/// Оценка книги: общая и, если хочется, отдельные. `null` — отмена.
Future<({double? rating, Map<RatingPart, double> parts})?> pickRating(
  BuildContext context,
  BookInfo info,
) => showGlassDialog(
  context,
  maxWidth: 460,
  maxHeight: 720,
  builder: (_) => _RatingSheet(info: info),
);

class _RatingSheet extends StatefulWidget {
  const _RatingSheet({required this.info});

  final BookInfo info;

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  late double? _rating = widget.info.rating;
  late final _parts = {...widget.info.parts};

  static String text(double? v) => v == null
      ? '—'
      : v == v.roundToDouble()
      ? '${v.round()}'
      : v.toStringAsFixed(1).replaceAll('.', ',');

  /// Значение 0,5…10 с шагом 0,5 из доли полосы.
  static double snap(double fraction) => math.max(.5, (fraction * 20).round() / 2);

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    children: [
      const SheetTitle('Оценка', note: 'Ведите по полосе. Шаг — половина балла'),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 6,
        children: [
          Text(
            text(_rating),
            style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w800, letterSpacing: -1),
          ),
          Text('/ 10', style: TextStyle(fontSize: 20, color: Graphite.textFaint)),
        ],
      ),
      const SizedBox(height: 12),
      ThickSlider(
        value: (_rating ?? 0) / 10,
        label: 'Оценка',
        onChanged: (v) => setState(() => _rating = snap(v)),
      ),
      const SizedBox(height: 22),
      const FieldLabel('Отдельно, если хочется'),
      for (final part in RatingPart.values) ...[
        Row(
          children: [
            Expanded(child: Text(part.title, style: const TextStyle(fontSize: 15))),
            Text(text(_parts[part]), style: const TextStyle(fontWeight: FontWeight.w700)),
            if (_parts[part] != null)
              IconButton(
                tooltip: 'Убрать',
                onPressed: () => setState(() => _parts.remove(part)),
                icon: LineIcon(Icons24.close, size: 14, color: Graphite.textFaint),
              ),
          ],
        ),
        ThickSlider(
          value: (_parts[part] ?? 0) / 10,
          label: part.title,
          onChanged: (v) => setState(() => _parts[part] = snap(v)),
        ),
        const SizedBox(height: 12),
      ],
      const SizedBox(height: 8),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: QuietButton(
              label: 'Без оценки',
              onPressed: () =>
                  Navigator.of(context).pop((rating: null, parts: <RatingPart, double>{})),
            ),
          ),
          Expanded(
            child: AccentButton(
              label: 'Готово',
              onPressed: () => Navigator.of(context).pop((rating: _rating, parts: _parts)),
            ),
          ),
        ],
      ),
    ],
  );
}

/// «8,5» — оценка для подписи.
String ratingText(double v) => _RatingSheetState.text(v);

// --- Жанры и теги -------------------------------------------------------------

const genres = [
  'Фэнтези',
  'Фантастика',
  'Приключения',
  'Детектив',
  'Роман',
  'Классика',
  'Нон-фикшн',
  'Поэзия',
  'Ужасы',
  'Исторический',
  'Детская',
  'Биография',
];

/// Жанры и теги книги; `null` — отмена.
Future<List<String>?> pickTags(BuildContext context, List<String> tags, List<String> used) =>
    showGlassDialog<List<String>>(
      context,
      maxWidth: 520,
      maxHeight: 760,
      builder: (_) => _TagsSheet(tags: tags, used: used),
    );

class _TagsSheet extends StatefulWidget {
  const _TagsSheet({required this.tags, required this.used});

  final List<String> tags;
  final List<String> used;

  @override
  State<_TagsSheet> createState() => _TagsSheetState();
}

class _TagsSheetState extends State<_TagsSheet> {
  late final _picked = [...widget.tags];
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _toggle(String tag) => setState(() {
    if (!_picked.remove(tag)) _picked.add(tag);
  });

  /// Создать из поля свой жанр или, с [asTag], тег `# …`. Такой уже есть — выбрать его.
  void _create({bool asTag = true}) {
    var tag = _field.text.trim();
    if (tag.isEmpty) return;
    final known = [
      ...genres,
      ...widget.used,
      ..._picked,
    ].where((t) => labelKey(t) == labelKey(tag));
    if (known.isNotEmpty) {
      tag = known.first;
    } else if (asTag && !tag.startsWith('#')) {
      tag = '# $tag';
    }
    setState(() {
      if (!_picked.contains(tag)) _picked.add(tag);
      _field.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _field.text.trim().toLowerCase();
    bool fits(String t) => query.isEmpty || t.toLowerCase().contains(query);
    final own = {...widget.used, ..._picked}.where((t) => !genres.contains(t));
    // Тег начинается с «#», остальное своё — жанры (Брэд, 29.12.2026).
    final myGenres = own.where((t) => !t.startsWith('#'));
    final myTags = own.where((t) => t.startsWith('#'));
    final typed = _field.text.trim();
    bool isNew(String t) => ![...genres, ...own].any((x) => labelKey(x) == labelKey(t));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          const SheetTitle('Жанры и теги'),
          Glass(
            radius: 14,
            shadow: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              spacing: 10,
              children: [
                LineIcon(Icons24.search, size: 18, color: Graphite.textFaint),
                Expanded(
                  child: TextField(
                    controller: _field,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _create(),
                    style: const TextStyle(fontSize: 16),
                    cursorColor: Graphite.text,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'Найти или создать',
                      hintStyle: TextStyle(color: Graphite.textFaint),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                const FieldLabel('Жанры'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in [...genres, ...myGenres].where(fits))
                      ChoiceChipButton(
                        label: g,
                        selected: _picked.contains(g),
                        onTap: () => _toggle(g),
                      ),
                    if (query.isNotEmpty && !typed.startsWith('#') && isNew(typed))
                      ChoiceChipButton(
                        label: 'Создать жанр «$typed»',
                        icon: plusIcon,
                        selected: false,
                        dashed: true,
                        onTap: () => _create(asTag: false),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                const FieldLabel('Мои теги'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in myTags.where(fits))
                      ChoiceChipButton(
                        label: t,
                        selected: _picked.contains(t),
                        onTap: () => _toggle(t),
                      ),
                    if (query.isNotEmpty && isNew(typed.startsWith('#') ? typed : '# $typed'))
                      ChoiceChipButton(
                        label: 'Создать тег «$typed»',
                        icon: plusIcon,
                        selected: false,
                        dashed: true,
                        onTap: _create,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Своего жанра или тега нет в списке — напишите его в поле и нажмите «Создать». '
                  'По жанрам и тегам можно искать в библиотеке.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textFaint),
                ),
              ],
            ),
          ),
          AccentButton(
            label: _picked.isEmpty ? 'Готово' : 'Готово · выбрано ${_picked.length}',
            onPressed: () => Navigator.of(context).pop(_picked),
          ),
        ],
      ),
    );
  }
}

// --- Дата ----------------------------------------------------------------------

/// Выбрать дату (или только месяц). Вернёт `(дата,)`, `(null,)` — убрать; `null` — отмена.
Future<(LooseDate?,)?> pickLooseDate(BuildContext context, String title, LooseDate? current) =>
    showGlassDialog<(LooseDate?,)>(
      context,
      maxWidth: 420,
      maxHeight: 720,
      builder: (_) => _DateSheet(title: title, current: current),
    );

class _DateSheet extends StatefulWidget {
  const _DateSheet({required this.title, required this.current});

  final String title;
  final LooseDate? current;

  @override
  State<_DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<_DateSheet> {
  static final _now = DateTime.now();
  late int _year = widget.current?.year ?? _now.year;
  late int _month = widget.current?.month ?? _now.month;
  late int _day = widget.current?.day ?? _now.day;
  late bool _monthOnly = widget.current?.monthOnly ?? false;

  static const _months = [
    'Янв',
    'Фев',
    'Мар',
    'Апр',
    'Май',
    'Июн',
    'Июл',
    'Авг',
    'Сен',
    'Окт',
    'Ноя',
    'Дек',
  ];

  int get _days => DateUtils.getDaysInMonth(_year, _month);

  @override
  Widget build(BuildContext context) {
    final day = math.min(_day, _days);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      children: [
        SheetTitle(widget.title),
        const SizedBox(height: 10),
        Row(
          children: [
            IconButton(
              tooltip: 'Год назад',
              onPressed: () => setState(() => _year--),
              icon: const LineIcon(Icons24.back, size: 18),
            ),
            Expanded(
              child: Text(
                '$_year',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Год вперёд',
              onPressed: () => setState(() => _year++),
              icon: const LineIcon(Icons24.forward, size: 18),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 2.2,
          children: [
            for (var m = 1; m <= 12; m++)
              ChoiceChipButton(
                label: _months[m - 1],
                selected: m == _month,
                onTap: () => setState(() => _month = m),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SwitchRow(
          label: 'Только месяц',
          hint: 'Без числа, если точный день не помните',
          value: _monthOnly,
          onChanged: (v) => setState(() => _monthOnly = v),
        ),
        if (!_monthOnly) ...[
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (var d = 1; d <= _days; d++)
                Semantics(
                  button: true,
                  selected: d == day,
                  label: '$d',
                  child: Material(
                    color: d == day ? Graphite.accent : Colors.transparent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _day = d),
                      child: Center(
                        child: Text(
                          '$d',
                          style: TextStyle(
                            fontSize: 14,
                            color: d == day ? Graphite.onAccent : Graphite.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: QuietButton(
                label: 'Убрать',
                onPressed: () => Navigator.of(context).pop(const (null,)),
              ),
            ),
            Expanded(
              child: AccentButton(
                label: 'Готово',
                onPressed: () =>
                    Navigator.of(context).pop((LooseDate(_year, _month, _monthOnly ? null : day),)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// --- Язык ----------------------------------------------------------------------

const bookLanguages = [
  ('ru', 'Русский'),
  ('en', 'Английский'),
  ('uk', 'Украинский'),
  ('be', 'Белорусский'),
  ('pl', 'Польский'),
  ('de', 'Немецкий'),
  ('fr', 'Французский'),
  ('es', 'Испанский'),
  ('it', 'Итальянский'),
  ('pt', 'Португальский'),
  ('ja', 'Японский'),
  ('zh', 'Китайский'),
  ('ko', 'Корейский'),
];

String languageName(String code) {
  for (final (c, name) in bookLanguages) {
    if (c == code) return name;
  }
  return code;
}

Future<String?> pickLanguage(BuildContext context, String current) => showGlassDialog<String>(
  context,
  maxWidth: 400,
  maxHeight: 640,
  builder: (context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    children: [
      const SheetTitle('Язык', note: 'На этом языке книгу читает и голос'),
      const SizedBox(height: 8),
      for (final (code, name) in bookLanguages)
        CheckRow(
          label: name,
          checked: code == current,
          onTap: () => Navigator.of(context).pop(code),
        ),
    ],
  ),
);
