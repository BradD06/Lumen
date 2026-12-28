import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';
import 'spine_art.dart';

/// Свой вид книг (обложка и корешок) из хранилища; экраны берут его через [BookLooksScope].
class BookLooks extends ChangeNotifier {
  BookLooks(this.store) {
    _sub = store.watchLooks().listen((looks) {
      _looks = looks;
      notifyListeners();
    });
  }

  final BookStore store;
  Map<String, BookLook> _looks = const {};
  StreamSubscription<Map<String, BookLook>>? _sub;

  BookLook of(String bookId) => _looks[bookId] ?? BookLook.none;

  String? picture(String? name) => name == null ? null : store.picturePath(name);

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

/// Даёт [BookLooks] обложкам и корешкам; без него книги выглядят как раньше.
class BookLooksScope extends InheritedNotifier<BookLooks> {
  const BookLooksScope({super.key, required BookLooks looks, required super.child})
    : super(notifier: looks);

  static BookLooks? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BookLooksScope>()?.notifier;

  static BookLook lookOf(BuildContext context, String bookId) =>
      maybeOf(context)?.of(bookId) ?? BookLook.none;
}

/// Цвета на выбор для обложки, корешка и таблички.
const lookColors = [
  0xFF1C1C1F,
  0xFF2B3A67,
  0xFF8C2F2B,
  0xFF1F5E5B,
  0xFFB8862B,
  0xFF5E3A5A,
  0xFF556B2F,
  0xFFE9E2D0,
];

/// Цвет текста на заданном фоне: тёмный на светлом, светлый на тёмном.
Color inkOn(Color bg) =>
    bg.computeLuminance() > .45 ? const Color(0xFF1A1712) : const Color(0xFFF7F2E8);

/// Золото тиснения.
const gold = Color(0xFFD9B35B);

/// Цвет обложки книги с её видом (для корешка «как у обложки»).
Color coverColorOf(String id, BookLook look) =>
    look.coverColor != null && look.cover == CoverSource.drawn
    ? Color(look.coverColor!)
    : coverPalette(id).$1;

/// Цвет обложки по id книги, один и тот же между запусками.
(Color, Color) coverPalette(String id) {
  const palette = [
    (Color(0xFF8C3B2E), Color(0xFFFFF1E6)),
    (Color(0xFF2F6B5A), Color(0xFFE6FFF6)),
    (Color(0xFF7A2E5C), Color(0xFFFFE6F4)),
    (Color(0xFF2E4F8C), Color(0xFFE6EEFF)),
    (Color(0xFFB8862E), Color(0xFF1F1400)),
    (Color(0xFF4A3A8C), Color(0xFFEEE9FF)),
  ];
  return palette[idHash(id) % palette.length];
}

/// Число из id книги: `String.hashCode` в Dart от запуска к запуску разный — считаем сами.
int idHash(String id) {
  var hash = 0;
  for (final unit in id.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash;
}

/// Картинка в кадре: сдвиг [alignX]/[alignY] −1…1 и увеличение [zoom].
class FramedPicture extends StatelessWidget {
  const FramedPicture({
    super.key,
    required this.path,
    this.alignX = 0,
    this.alignY = 0,
    this.zoom = 1,
    this.cacheWidth = 600,
    this.fallback,
  });

  final String path;
  final double alignX;
  final double alignY;
  final double zoom;
  final int cacheWidth;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final align = Alignment(alignX, alignY);
    return ClipRect(
      child: Transform.scale(
        scale: zoom,
        alignment: align,
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          alignment: align,
          cacheWidth: cacheWidth,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, _, _) => fallback ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// Нарисованная обложка: цвет, узор, название шрифтом из вида.
class DrawnCover extends StatelessWidget {
  const DrawnCover({super.key, required this.book, required this.look, required this.titleSize});

  final Book book;
  final BookLook look;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final (autoBg, autoFg) = coverPalette(book.id);
    final bg = look.coverColor == null ? autoBg : Color(look.coverColor!);
    final fg = look.coverColor == null ? autoFg : inkOn(bg);
    final family = look.font.family;
    return CustomPaint(
      painter: _PatternPainter(look.pattern, bg, fg, titleSize),
      child: Padding(
        padding: EdgeInsets.all(titleSize * (look.pattern == CoverPattern.frame ? 1.4 : .85)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          // Flexible: на крошечной обложке длинное название обрезается, а не переполняет.
          children: [
            Flexible(
              child: Text(
                book.author ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: titleSize * .8,
                  fontFamily: family,
                  color: fg.withValues(alpha: .8),
                ),
              ),
            ),
            Flexible(
              child: Text(
                book.title,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: titleSize,
                  height: 1.15,
                  fontFamily: family,
                  fontWeight: FontWeight.w700,
                  fontVariations: const [FontVariation('wght', 700)],
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter(this.pattern, this.bg, this.fg, this.unit);

  final CoverPattern pattern;
  final Color bg;
  final Color fg;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final ink = Paint()..color = fg.withValues(alpha: .18);
    switch (pattern) {
      case CoverPattern.plain:
        break;
      case CoverPattern.frame:
        final inset = unit * .55;
        canvas.drawRRect(
          RRect.fromRectAndRadius((Offset.zero & size).deflate(inset), Radius.circular(unit * .3)),
          Paint()
            ..color = fg.withValues(alpha: .5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, unit * .1),
        );
      case CoverPattern.stripes:
        final step = math.max(4.0, unit * .9);
        final band = Paint()
          ..color = fg.withValues(alpha: .12)
          ..strokeWidth = step * .4;
        for (var x = -size.height; x < size.width; x += step) {
          canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), band);
        }
      case CoverPattern.dots:
        final step = math.max(5.0, unit * 1.1);
        for (var y = step / 2; y < size.height; y += step) {
          final shift = (y / step).floor().isOdd ? step / 2 : 0;
          for (var x = step / 2 + shift; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), step * .14, ink);
          }
        }
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) =>
      old.pattern != pattern || old.bg != bg || old.fg != fg || old.unit != unit;
}

/// Название поверх своей картинки: снизу тень, на ней автор и название.
class PictureTitle extends StatelessWidget {
  const PictureTitle({super.key, required this.book, required this.look, required this.titleSize});

  final Book book;
  final BookLook look;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final family = look.font.family;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0x00000000), Color(0xB3000000)],
          stops: [0, .45, 1],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(titleSize * .85),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (book.author != null)
              Flexible(
                child: Text(
                  book.author!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: titleSize * .75,
                    fontFamily: family,
                    color: const Color(0xD9FFFFFF),
                  ),
                ),
              ),
            Flexible(
              child: Text(
                book.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: titleSize,
                  height: 1.15,
                  fontFamily: family,
                  fontWeight: FontWeight.w700,
                  fontVariations: const [FontVariation('wght', 700)],
                  color: const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Высота книги на полке: «Авто» (`null`) или доля ряда из выбора «Низкая · Средняя · Высокая».
const bookHeights = <(double?, String)>[
  (null, 'Авто'),
  (.15, 'Низкая'),
  (.55, 'Средняя'),
  (.95, 'Высокая'),
];

/// Ширина корешка (pt при масштабе 1) и его высота (доля ряда полки) с видом книги.
/// Сами книги почти одного роста (Брэд, 28.12.2026: ровный ряд смотрится гармоничнее).
/// У корешка из кусочка картинки толщину задаёт сам кусочек.
(double, double) spineSize(String id, BookLook look) {
  final hash = idHash(id);
  final height = look.spineHeight == null
      ? .88 + (hash ~/ 13 % 20) * .0042
      : .70 + .30 * look.spineHeight!;
  final aspect = look.spine == SpineBase.picture && look.spineCrop != null
      ? look.spineAspect
      : null;
  final width = aspect != null
      ? (150 * height * aspect).clamp(14.0, 72.0)
      : look.spineWidth == null
      ? 25 + (hash % 13).toDouble()
      : 18 + 28 * look.spineWidth!;
  return (width, height);
}

/// Высота книги, стоящей обложкой (доля ряда).
double frontHeight(BookLook look) => look.spineHeight == null ? .9 : .70 + .30 * look.spineHeight!;

/// Кусочек картинки [crop] (края 0…1 картинки, повёрнутой на [turns] четвертей),
/// растянутый на весь размер виджета.
class CroppedPicture extends StatelessWidget {
  const CroppedPicture({
    super.key,
    required this.path,
    required this.crop,
    this.turns = 0,
    this.cacheHeight = 900,
    this.fallback,
  });

  final String path;
  final List<double> crop;
  final int turns;
  final int cacheHeight;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = (crop[2] - crop[0]).clamp(.01, 1.0);
      final h = (crop[3] - crop[1]).clamp(.01, 1.0);
      final fullW = box.maxWidth / w;
      final fullH = box.maxHeight / h;
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 0,
          minHeight: 0,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: Transform.translate(
            offset: Offset(-crop[0] * fullW, -crop[1] * fullH),
            child: SizedBox(
              width: fullW,
              height: fullH,
              child: RotatedBox(
                quarterTurns: turns % 4,
                child: Image.file(
                  File(path),
                  fit: BoxFit.fill,
                  cacheHeight: cacheHeight,
                  errorBuilder: (_, _, _) => fallback ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Корешок книги, название снизу вверх. Пока вид корешка не выбирали, он продолжает обложку:
/// полоса её спокойного края в её же цвете, а у книги без обложки — ткань с золотыми линейками
/// (Брэд, 28.12.2026). Иначе — выбранный переплёт или полоса своей картинки.
class BookSpine extends StatelessWidget {
  const BookSpine({
    super.key,
    this.book,
    required this.id,
    required this.look,
    required this.height,
    required this.width,
    this.scale = 1,
    this.worn = false,
    this.picturePath,
  });

  final Book? book;
  final String id;
  final BookLook look;
  final double height;
  final double width;
  final double scale;
  final bool worn;

  /// Путь к картинке корешка (уже найденный); `null` — переплёт.
  final String? picturePath;

  @override
  Widget build(BuildContext context) {
    final photo = look.spine == SpineBase.picture ? picturePath : null;
    // Свой цвет корешка или своя картинка: край обложки не нужен.
    final source = photo != null || look.spineColor != null
        ? null
        : SpineSource.of(book, look, BookLooksScope.maybeOf(context));
    return SpineEdgeBuilder(
      source: source,
      builder: (context, edge, {required loading}) => _art(photo, edge, loading: loading),
    );
  }

  Widget _art(String? photo, SpineEdge? edge, {required bool loading}) {
    final drawnColor = look.cover == CoverSource.drawn && look.coverColor != null;
    // Цвет никто не выбирал и картинки нет: ткань.
    final cloth = edge == null && look.spineColor == null && !drawnColor;
    final base = look.spineColor != null
        ? Color(look.spineColor!)
        : edge?.color ??
              // Пока обложка раскрывается — нейтральный, без вспышки чужого цвета.
              (loading
                  ? const Color(0xFF55565C)
                  : cloth
                  ? clothOf(id)
                  : coverColorOf(id, look));
    final color = worn ? Color.lerp(base, const Color(0xFF6B6B70), .2)! : base;
    final goldText = look.emboss == Emboss.gold;
    final goldLines = goldText || (cloth && !loading && look.emboss == Emboss.two);
    final fg = photo != null
        ? const Color(0xFFFFFFFF)
        : goldText
        ? gold
        : cloth
        ? const Color(0xFFEBD9A8)
        : color.computeLuminance() < .3
        ? const Color(0xFFFBF6EA)
        : const Color(0xFF1B1820);
    final radius = BorderRadius.vertical(
      top: Radius.circular((look.binding == SpineBinding.paper ? 1.5 : 2.4) * scale),
      bottom: Radius.circular(1.2 * scale),
    );
    final family = look.font == LookFont.onest ? 'Literata' : look.font.family;
    final showTitle = book != null && scale >= .5 && (photo == null || look.spineTitle);
    final strip = edge != null && look.binding == SpineBinding.plain;
    final binding = cloth && !loading && look.binding == SpineBinding.plain
        ? SpineBinding.cloth
        : look.binding;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(Graphite.isLight ? 0x4D1D2A33 : 0x80000000),
            blurRadius: 5 * scale,
            offset: Offset(2 * scale, scale),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo != null && look.spineCrop != null)
              CroppedPicture(
                path: photo,
                crop: look.spineCrop!,
                turns: look.spineTurns,
                fallback: ColoredBox(color: color),
              )
            else if (photo != null)
              Image.file(
                File(photo),
                fit: BoxFit.cover,
                alignment: Alignment(look.spineOffset * 2 - 1, 0),
                cacheHeight: 600,
                errorBuilder: (_, _, _) => ColoredBox(color: color),
              )
            else if (strip) ...[
              RawImage(image: edge.image, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
              // Под названием — ровный цвет обложки, рисунок виден снизу.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      for (final a in [.97, .8, .72, .0]) color.withValues(alpha: a),
                    ],
                    stops: const [0, .22, .74, 1],
                  ),
                ),
              ),
            ] else
              CustomPaint(painter: _BindingPainter(binding, color, scale)),
            // Объём: корешок круглый, свет на левой трети.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x66000000),
                    Color(0x0F000000),
                    Color(0x2EFFFFFF),
                    Color(0x00FFFFFF),
                    Color(0x1F000000),
                    Color(0x73000000),
                  ],
                  stops: [0, .1, .27, .5, .8, 1],
                ),
              ),
            ),
            if (photo != null && showTitle) const ColoredBox(color: Color(0x33000000)),
            if (look.emboss != Emboss.none && !loading)
              for (final top in [true, false])
                Positioned(
                  left: 0,
                  right: 0,
                  top: top ? 9 * scale : null,
                  bottom: top ? null : 9 * scale,
                  child: Column(
                    verticalDirection: top ? VerticalDirection.down : VerticalDirection.up,
                    spacing: 1.6 * scale,
                    children: goldLines
                        ? [
                            for (final h in [1.4, .6])
                              Container(height: h * scale, color: gold.withValues(alpha: .8)),
                          ]
                        : [
                            Container(
                              height: (strip ? .7 : 2) * scale,
                              color: fg.withValues(alpha: .35),
                            ),
                          ],
                  ),
                ),
            if (showTitle)
              Center(
                child: SpineTitle(
                  title: book!.title,
                  scale: scale,
                  room: Size(
                    height - (look.emboss == Emboss.none ? 20 : (goldLines ? 34 : 28)) * scale,
                    width - 7 * scale,
                  ),
                  style: TextStyle(
                    inherit: false,
                    fontFamily: family,
                    height: 1,
                    color: fg,
                    fontWeight: FontWeight.w600,
                    fontVariations: const [FontVariation('wght', 640)],
                    shadows: photo == null && !strip
                        ? null
                        : [
                            Shadow(
                              color: color.computeLuminance() < .3 || photo != null
                                  ? const Color(0x80000000)
                                  : const Color(0x66FFFFFF),
                              blurRadius: 3 * scale,
                            ),
                          ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Обложка книги, которая стоит лицом: сгиб у корешка, свет и тень.
class StandingCover extends StatelessWidget {
  const StandingCover({super.key, required this.child, this.scale = 1});

  final Widget child;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(3 * scale);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(Graphite.isLight ? 0x591D2A33 : 0x99000000),
            blurRadius: 7 * scale,
            offset: Offset(2 * scale, 1.5 * scale),
          ),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(
            colors: [
              Color(0x33FFFFFF),
              Color(0x00FFFFFF),
              Color(0x40000000),
              Color(0x1FFFFFFF),
              Color(0x00FFFFFF),
              Color(0x00000000),
              Color(0x26000000),
            ],
            stops: [0, .035, .05, .07, .14, .9, 1],
          ),
        ),
        child: child,
      ),
    );
  }
}

class _BindingPainter extends CustomPainter {
  const _BindingPainter(this.binding, this.color, this.scale);

  final SpineBinding binding;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = color);
    switch (binding) {
      case SpineBinding.plain:
        break;
      case SpineBinding.cloth:
        // Плетение: частые тонкие косые нити в обе стороны.
        final thread = Paint()
          ..color = const Color(0x12FFFFFF)
          ..strokeWidth = .6;
        final step = 2.6 * math.max(scale, .5);
        for (var x = -size.height; x < size.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), thread);
          canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), thread);
        }
      case SpineBinding.leather:
        // Кожа: неровные тёмные крапинки (одни и те же для одного размера).
        final grain = Paint()..color = const Color(0x1A000000);
        final random = math.Random(size.width.round() * 31 + size.height.round());
        final count = (size.width * size.height / 14).clamp(0, 600).toInt();
        for (var i = 0; i < count; i++) {
          canvas.drawCircle(
            Offset(random.nextDouble() * size.width, random.nextDouble() * size.height),
            .5 + random.nextDouble() * .9,
            grain,
          );
        }
      case SpineBinding.paper:
        // Бумага: светлее и с тонкими продольными волокнами.
        canvas.drawRect(rect, Paint()..color = const Color(0x14FFFFFF));
        final fiber = Paint()
          ..color = const Color(0x0F000000)
          ..strokeWidth = .7;
        for (var x = 2.0; x < size.width; x += 3.5) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), fiber);
        }
    }
  }

  @override
  bool shouldRepaint(_BindingPainter old) =>
      old.binding != binding || old.color != color || old.scale != scale;
}
