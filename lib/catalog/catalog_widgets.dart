import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:lumen_core/lumen_core.dart' show Book;
import 'package:lumen_voice/lumen_voice.dart' show Catalog, CatalogEntry, CatalogGenre;
import 'package:material_ui/material_ui.dart';

import '../account/subscription_sheet.dart' show hoursLabel;
import '../library/book_cover.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../screens/catalog_book_screen.dart';
import '../theme/graphite.dart';

/// Сколько слушать: «2 ч 10 мин»; пока готова не вся книга — сколько глав уже есть.
String catalogLength(CatalogEntry entry) {
  if (entry.readyChapters == 0) return 'Скоро';
  if (!entry.complete) return '${entry.readyChapters} из ${entry.chapters} гл.';
  return hoursLabel(Duration(seconds: entry.seconds < 60 ? 60 : entry.seconds));
}

/// Цена под обложкой; пусто — книга уже открыта (подписка, покупка, свой сервер).
String catalogPrice(Catalog list, CatalogEntry entry) => list.open(entry.id) ? '' : entry.price;

/// Обложка книги каталога: с сервера или с устройства, иначе нарисованная.
class CatalogCover extends StatefulWidget {
  const CatalogCover({
    super.key,
    required this.entry,
    this.radius = 14,
    this.titleSize = 15,
    this.sharp = false,
  });

  final CatalogEntry entry;
  final double radius;
  final double titleSize;

  /// Обложка во всю ширину экрана: картинка грузится крупнее.
  final bool sharp;

  @override
  State<CatalogCover> createState() => _CatalogCoverState();
}

class _CatalogCoverState extends State<CatalogCover> {
  Future<Uint8List?>? _bytes;
  String? _for;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    if (_for != entry.id) {
      _for = entry.id;
      _bytes = entry.hasCover ? NarrationScope.read(context).catalog.cover(entry.id) : null;
    }
    final drawn = BookCover(
      book: Book(
        id: entry.id,
        title: entry.title,
        author: entry.author.isEmpty ? null : entry.author,
      ),
      radius: widget.radius,
      titleSize: widget.titleSize,
    );
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return drawn;
        return AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.radius),
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              cacheWidth: widget.sharp ? 1200 : 500,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => drawn,
            ),
          ),
        );
      },
    );
  }
}

/// Книга каталога: обложка, под ней длительность и цена, а в каталоге ещё название.
class CatalogTile extends StatelessWidget {
  const CatalogTile({super.key, required this.entry, this.title = true, this.author = false});

  final CatalogEntry entry;
  final bool title;
  final bool author;

  @override
  Widget build(BuildContext context) {
    final price = catalogPrice(NarrationScope.of(context).catalog.list, entry);
    void open() => Navigator.of(context).push(catalogBookRoute(entry.id));
    return Semantics(
      button: true,
      label: [
        entry.title,
        if (entry.author.isNotEmpty) entry.author,
        catalogLength(entry),
        if (price.isNotEmpty) price,
      ].join(', '),
      excludeSemantics: true,
      child: FocusRing(
        radius: 14,
        onActivate: open,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CatalogCover(entry: entry),
              if (title) ...[
                const SizedBox(height: 10),
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, height: 1.25, fontWeight: FontWeight.w600),
                ),
              ],
              if (author && entry.author.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  entry.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      catalogLength(entry),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                    ),
                  ),
                  if (price.isNotEmpty)
                    Text(price, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Карусель жанра: заголовок, «Все» и обложки вбок. Мышью её тоже можно тянуть.
class CatalogCarousel extends StatelessWidget {
  const CatalogCarousel({
    super.key,
    required this.genre,
    required this.coverWidth,
    required this.onAll,
    this.titles = true,
  });

  final CatalogGenre genre;
  final double coverWidth;
  final VoidCallback onAll;
  final bool titles;

  /// Дальше — «Все»: карусель не бесконечная.
  static const _max = 20;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              genre.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.2),
            ),
          ),
          Semantics(
            label: 'Все книги, ${genre.name}',
            button: true,
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: onAll,
              child: Container(
                height: 44,
                padding: const EdgeInsets.only(left: 16),
                alignment: Alignment.centerRight,
                child: Text(
                  'Все',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Graphite.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      ScrollConfiguration(
        behavior: ScrollConfiguration.of(context)
            .copyWith(scrollbars: false, dragDevices: PointerDeviceKind.values.toSet()),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              for (final entry in genre.books.take(_max))
                SizedBox(
                  width: coverWidth,
                  child: CatalogTile(key: ValueKey(entry.id), entry: entry, title: titles),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Карусели жанров: на телефоне одна под другой, на широком окне в две колонки.
class CatalogCarousels extends StatelessWidget {
  const CatalogCarousels({
    super.key,
    required this.genres,
    required this.coverWidth,
    required this.onAll,
    this.titles = true,
    this.last,
  });

  final List<CatalogGenre> genres;
  final double coverWidth;
  final ValueChanged<String> onAll;
  final bool titles;

  /// Что стоит последней клеткой (карточки на главной).
  final Widget? last;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final cells = [
        for (final genre in genres)
          if (genre.books.isNotEmpty)
            CatalogCarousel(
              key: ValueKey(genre.name),
              genre: genre,
              coverWidth: coverWidth,
              titles: titles,
              onAll: () => onAll(genre.name),
            ),
        ?last,
      ];
      if (constraints.maxWidth < 860) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 28, children: cells);
      }
      return Column(
        spacing: 34,
        children: [
          for (var i = 0; i < cells.length; i += 2)
            Row(
              spacing: 40,
              children: [
                // Соседняя карусель не заезжает в колонку этой.
                Expanded(child: ClipRect(child: cells[i])),
                Expanded(
                  child: i + 1 < cells.length
                      ? ClipRect(child: cells[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
        ],
      );
    },
  );
}

/// «1 книга», «3 книги», «14 книг».
String bookCount(int n) {
  final ten = n % 10, hundred = n % 100;
  final word = ten == 1 && hundred != 11
      ? 'книга'
      : ten >= 2 && ten <= 4 && (hundred < 12 || hundred > 14)
      ? 'книги'
      : 'книг';
  return '$n $word';
}
