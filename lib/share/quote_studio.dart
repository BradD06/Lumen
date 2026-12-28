import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_art.dart';
import '../library/cover_tint.dart';
import '../library/library_scope.dart';
import '../narration/narration_scope.dart';
import '../narration/prefs.dart';
import '../reading/reader_controls.dart' show Segments;
import '../theme/graphite.dart';
import 'picture_page.dart';
import 'quote_card.dart';

/// «Цитата картинкой»: выбрать вид и размер, сохранить или поделиться.
Future<void> showQuotePicture(BuildContext context, Book book, Quote quote) =>
    showOver(context, QuoteStudio(book: book, quote: quote));

class QuoteStudio extends StatefulWidget {
  const QuoteStudio({super.key, required this.book, required this.quote});

  final Book book;
  final Quote quote;

  @override
  State<QuoteStudio> createState() => _QuoteStudioState();
}

class _QuoteStudioState extends State<QuoteStudio> {
  static const _styleKey = 'quote.style';
  static const _formatKey = 'quote.format';
  static const _signKey = 'quote.signed';

  /// Выбор помнится до следующей цитаты.
  late final Prefs _prefs = NarrationScope.read(context).prefs;
  late var _style = QuoteStyle.values.asNameMap()[_prefs.getString(_styleKey)] ?? QuoteStyle.page;
  late var _format =
      PictureFormat.values.asNameMap()[_prefs.getString(_formatKey)] ?? PictureFormat.story;
  late bool _signed = _prefs.getBool(_signKey) ?? true;

  QuoteContext _around = QuoteContext.none;
  Color? _color;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    _load();
  }

  Future<void> _load() async {
    final looks = BookLooksScope.maybeOf(context);
    final look = looks?.of(widget.book.id) ?? BookLook.none;
    final store = LibraryScope.of(context).store;
    final color = await CoverTint.of(widget.book, look, picture: looks?.picture(look.coverPicture));
    final at = widget.quote.chapter;
    final book = at == null ? null : await store.book(widget.book.id);
    if (!mounted) return;
    setState(() {
      _color = color ?? coverPalette(widget.book.id).$1;
      _around = QuoteContext.find(book?.chapters.elementAtOrNull(at!), widget.quote.text);
    });
  }

  Widget _card(QuoteStyle style, PictureFormat format) => QuoteCard(
    book: widget.book,
    text: widget.quote.text.trim(),
    around: _around,
    style: style,
    format: format,
    color: _color!,
    signed: _signed,
  );

  @override
  Widget build(BuildContext context) {
    // Цвет обложки считается доли секунды: пустой экран вместо чужого цвета.
    if (_color == null) return ColoredBox(color: Graphite.background);
    return PicturePage(
      title: 'Цитата картинкой',
      fileName: 'Lumen, цитата',
      size: _format.size,
      picture: _card(_style, _format),
      controls: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 22,
          children: [
            for (final style in QuoteStyle.values)
              _StyleThumb(
                title: style.title,
                selected: style == _style,
                onTap: () {
                  setState(() => _style = style);
                  _prefs.setString(_styleKey, style.name);
                },
                child: _card(style, PictureFormat.post),
              ),
          ],
        ),
        Segments<PictureFormat>(
          big: true,
          values: [for (final f in PictureFormat.values) (f, f.title)],
          value: _format,
          onChanged: (f) {
            setState(() => _format = f);
            _prefs.setString(_formatKey, f.name);
          },
        ),
        MergeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _sign,
            child: Row(
              children: [
                const Expanded(child: Text('Подпись Lumen', style: TextStyle(fontSize: 16))),
                Switch(
                  value: _signed,
                  onChanged: (_) => _sign(),
                  activeThumbColor: Graphite.onAccent,
                  activeTrackColor: Graphite.accent,
                  inactiveThumbColor: Graphite.textMuted,
                  inactiveTrackColor: Graphite.glassFillStrong,
                  trackOutlineColor: WidgetStatePropertyAll(Graphite.glassRim),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _sign() {
    setState(() => _signed = !_signed);
    _prefs.setBool(_signKey, _signed);
  }
}

/// Вид картинки в миниатюре; выбранный — в рамке цвета акцента.
class _StyleThumb extends StatelessWidget {
  const _StyleThumb({
    required this.title,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: title,
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Column(
        spacing: 7,
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                width: 2.5,
                color: selected ? Graphite.accent : Colors.transparent,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(width: 60, height: 75, child: FittedBox(child: child)),
            ),
          ),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? Graphite.text : Graphite.textMuted,
            ),
          ),
        ],
      ),
    ),
  );
}
