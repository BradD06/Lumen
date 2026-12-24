import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/book_cover.dart';
import '../screens/tab_page.dart';
import '../shell/profile_button.dart';
import '../theme/fading_glass.dart';
import '../theme/graphite.dart';
import 'narration_controls.dart';

/// Верх экрана: кнопки стоят на одной высоте с кружком профиля
/// (на Mac под полосой с кнопками окна).
double _top(BuildContext context) =>
    MediaQuery.paddingOf(context).top + TabPage.windowBar + ProfileButton.top;

/// Кружок в шапке слева от «⋯».
class HeaderAction {
  const HeaderAction({required this.label, required this.icon, required this.onPressed});

  final String label;
  final String icon;
  final VoidCallback onPressed;
}

/// Одна шапка для книги под голосом и для чтения страницами (Брэд, 17.12.2026).
/// Шапка главы, закреплённая сверху: «Назад» в тонком стеклянном кружке на месте
/// профиля, справа такой же кружок «⋯» — шторка плеера. Между ними обложка, глава
/// и книга, как над словами песни в Apple Music (нажатие — шторка плеера), а под
/// шапкой жидкое стекло: уходящий под неё текст размывается.
class ChapterHeader extends StatelessWidget {
  const ChapterHeader({
    super.key,
    required this.book,
    required this.chapterTitle,
    required this.onMore,
    this.moreLabel = 'Плеер и настройки',
    this.actions = const [],
  });

  final Book book;
  final String chapterTitle;

  /// Кружки слева от «⋯», справа налево: «Читать страницами», «Слушать», «Поиск».
  final List<HeaderAction> actions;

  final VoidCallback onMore;

  /// Подпись «⋯»: под голосом — шторка плеера, при чтении — главы.
  final String moreLabel;

  /// Высота строки кнопок вместе с отступом сверху (под ней начинается текст).
  static double heightOf(BuildContext context) => _top(context) + _bar + _gap;

  static const _bar = 44.0;
  static const _gap = 12.0;

  /// Полоса, где стекло сходит на нет.
  static const fade = 30.0;

  @override
  Widget build(BuildContext context) {
    final height = heightOf(context);
    // Кнопки всегда в углах окна, в обоих режимах на одних местах (Брэд, 17.12.2026):
    // «Назад» — на месте кружка профиля, «⋯» и переключатель режима — справа.
    const edge = 20.0;
    final side = edge + _bar + 12;
    final right = side + actions.length * (_bar + 8);
    return SizedBox(
      height: height + fade,
      child: Stack(
        children: [
          const Positioned.fill(
            child: FadingGlass(fadeEdge: AxisDirection.down, fade: fade),
          ),
          Positioned(
            left: edge,
            top: _top(context),
            child: _CircleButton(
              label: 'Назад',
              icon: PlayerPaths.back,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          Positioned(
            left: side,
            right: right,
            top: _top(context),
            height: _bar,
            child: _NowReading(book: book, chapter: chapterTitle, onTap: onMore),
          ),
          for (final (i, a) in actions.indexed)
            Positioned(
              right: edge + (i + 1) * (_bar + 8),
              top: _top(context),
              child: _CircleButton(label: a.label, icon: a.icon, onPressed: a.onPressed),
            ),
          Positioned(
            right: edge,
            top: _top(context),
            child: _CircleButton(
              label: moreLabel,
              icon: PlayerPaths.more,
              filled: true,
              onPressed: onMore,
            ),
          ),
        ],
      ),
    );
  }
}

/// Обложка, глава и книга в шапке; нажатие — шторка плеера.
class _NowReading extends StatelessWidget {
  const _NowReading({required this.book, required this.chapter, required this.onTap});

  final Book book;
  final String chapter;
  final VoidCallback onTap;

  /// Две строки по 15 и 13 pt с высотой строки 1,2 — 34 pt в полосе 44 pt.
  /// Высота задана явно: без неё строку меряют по шрифту системы, и на Windows
  /// (Segoe UI, кириллица) она выше, чем на Mac, — подпись вылезала за полосу.
  /// Крупный системный шрифт растит строки не больше чем в 1,25 раза: 42 pt.
  static const _line = 1.2;
  static const _maxScale = 1.25;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Плеер: $chapter',
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        spacing: 10,
        children: [
          SizedBox(width: 30, height: 42, child: BookCover(book: book, radius: 5, titleSize: 5)),
          Expanded(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: _maxScale,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chapter,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      height: _line,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: _line,
                      color: Shade.of(context).textMuted,
                    ),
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

/// Кнопка шапки: иконка в тонком стеклянном кружке 44 pt.
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.filled = false,
  });

  final String label;
  final String icon;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: HairlineGlass(
        radius: 22,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: PlayerIcon(icon, size: 20, filled: filled, color: Shade.of(context).textMuted),
            ),
          ),
        ),
      ),
    ),
  );
}
