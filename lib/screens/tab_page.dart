import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_scope.dart';
import '../shell/app_shell.dart' show islandClearance;
import '../library/widgets.dart';
import '../shell/mini_player.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';

/// Поле страницы слева и справа: телефон — 20, широкое окно — 4 % ширины, как у полки. Брэд,
/// 29.12.2026: на широком экране всё во всю ширину, а не узкой колонкой по центру.
double pageSide(double width) => math.max(20, width * .04);

/// Общая раскладка раздела: заголовок сверху (под кружком профиля в углу),
/// содержимое во всю ширину окна с небольшими полями ([pageSide]), снизу место под остров.
class TabPage extends StatelessWidget {
  const TabPage({
    super.key,
    required this.title,
    this.overline,
    this.onOverline,
    this.trailing,
    this.spacing = 22,
    this.showTitle = true,
    required this.children,
  });

  final String title;
  final String? overline;

  /// Нажатие на подпись над заголовком («‹ Библиотека» — назад).
  final VoidCallback? onOverline;

  /// Кнопка справа от заголовка (вид книг).
  final Widget? trailing;

  /// Шаг между блоками.
  final double spacing;

  /// `false` — раздел без заголовка (профиль).
  final bool showTitle;

  final List<Widget> children;

  /// На Mac кнопки окна лежат поверх приложения (прозрачный заголовок).
  static double get windowBar => defaultTargetPlatform == TargetPlatform.macOS ? 28 : 0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + windowBar;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = pageSide(constraints.maxWidth);
        Widget inset(Widget child) => child is FullWidth
            ? child
            : Padding(
                padding: EdgeInsets.symmetric(horizontal: side),
                child: child,
              );
        return ListView(
          padding: EdgeInsets.only(top: top + (showTitle ? 76 : 82)),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing,
              children: [
                if (showTitle)
                  inset(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        if (overline != null)
                          onOverline == null
                              ? Text(
                                  overline!,
                                  style: TextStyle(fontSize: 13, color: Graphite.textMuted),
                                )
                              : Semantics(
                                  button: true,
                                  child: InkWell(
                                    onTap: onOverline,
                                    borderRadius: BorderRadius.circular(6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      child: Text(
                                        overline!,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Graphite.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 34,
                                  height: 1.12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ),
                            ?trailing,
                          ],
                        ),
                      ],
                    ),
                  ),
                for (final child in children) inset(child),
              ],
            ),
            const BottomRoom(),
          ],
        );
      },
    );
  }
}

/// Содержимое раздела колонками рядом, когда окно широкое; [parts] — его куски сверху вниз.
/// Колонок не больше, чем кусков: окно от 1300 pt — до трёх, от 900 — две, уже — одна.
class PageColumns extends StatefulWidget {
  const PageColumns({super.key, required this.parts, this.spacing = 22, this.gap = 40});

  final List<List<Widget>> parts;
  final double spacing;
  final double gap;

  @override
  State<PageColumns> createState() => _PageColumnsState();
}

class _PageColumnsState extends State<PageColumns> {
  /// Кусок переезжает в другую колонку вместе с тем, что в нём открыто и введено: окно
  /// меняет ширину, а карточки не создаются заново.
  final _keys = <GlobalKey>[];

  @override
  Widget build(BuildContext context) {
    final parts = widget.parts;
    while (_keys.length < parts.length) {
      _keys.add(GlobalKey());
    }
    final width = MediaQuery.sizeOf(context).width;
    final count = math.min(parts.length, width >= 1300 ? 3 : (width >= 900 ? 2 : 1));
    Widget column(Iterable<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: widget.spacing,
      children: [...children],
    );
    final blocks = [
      for (final (i, part) in parts.indexed) KeyedSubtree(key: _keys[i], child: column(part)),
    ];
    if (count <= 1) return column(blocks);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: widget.gap,
      children: [
        for (var i = 0; i < count; i++)
          Expanded(child: column(i < count - 1 ? [blocks[i]] : blocks.skip(i))),
      ],
    );
  }
}

/// Блок раздела без его полей: отступ от краёв окна у него свой (полки в библиотеке, Брэд,
/// 27.12.2026).
class FullWidth extends StatelessWidget {
  const FullWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Пустое место в конце списка раздела: последняя кнопка прокручивается выше острова
/// и мини-плеера над ним. Перестраивается только оно, когда мини-плеер появляется или уходит.
class BottomRoom extends StatelessWidget {
  const BottomRoom({super.key});

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final player = n.book != null && n.text != null;
    return SizedBox(
      height:
          islandClearance(context) +
          (player ? MiniPlayer.gap + MiniPlayer.height : 0) +
          (player && n.problem != null ? MiniPlayer.problemRoom : 0) +
          24,
    );
  }
}

/// Пустое место раздела: что здесь будет и (по желанию) одна кнопка.
class EmptyCard extends StatelessWidget {
  const EmptyCard({
    super.key,
    required this.iconPath,
    required this.title,
    required this.text,
    this.action,
    this.onAction,
  });

  final String iconPath;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Glass(
      radius: 28,
      blur: 0,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        spacing: 12,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: Graphite.glassFillStrong, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: SvgPicture.string(
              '<svg viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="1.8" '
              'stroke-linecap="round" stroke-linejoin="round"><path d="$iconPath"/></svg>',
              width: 26,
              height: 26,
              colorFilter: ColorFilter.mode(Graphite.text, BlendMode.srcIn),
            ),
          ),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.45, color: Graphite.textMuted),
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 4),
            AccentButton(label: action!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

/// Кнопка в цвет книги: главное действие экрана.
class AccentButton extends StatelessWidget {
  const AccentButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Shade.of(context).accent,
        foregroundColor: Shade.of(context).onAccent,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const StadiumBorder(),
        side: const BorderSide(color: Color(0x40FFFFFF)),
        textStyle: const TextStyle(
          fontFamily: Graphite.font,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(label),
    );
  }
}

/// Строка настроек в группе: подпись, значение справа и «›», если строка открывает экран.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.label,
    required this.value,
    this.last = false,
    this.onTap,
    this.onDelete,
  });

  final String label;
  final String value;
  final bool last;
  final VoidCallback? onTap;

  /// Корзина в строке: удалить то, что в ней названо.
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      // Строка с корзиной не выше обычной: у кнопки свои поля.
      padding: EdgeInsets.fromLTRB(16, onDelete == null ? 14 : 3, 14, onDelete == null ? 14 : 3),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: Graphite.line)),
      ),
      child: Row(
        spacing: 6,
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
          Text(value, style: TextStyle(fontSize: 15, color: Graphite.textMuted)),
          if (onDelete != null)
            IconButton(
              tooltip: 'Удалить «$label»',
              onPressed: onDelete,
              icon: LineIcon(Icons24.trash, size: 18, color: Graphite.textMuted),
            ),
          if (onTap != null) LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// Группа настроек: подпись и стеклянный блок строк.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.rows});

  final String? title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      if (title != null)
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            title!,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: Graphite.textMuted,
            ),
          ),
        ),
      Glass(
        radius: 22,
        blur: 0,
        shadow: false,
        child: Material(
          type: MaterialType.transparency,
          child: Column(children: rows),
        ),
      ),
    ],
  );
}

/// Вторая кнопка рядом с [AccentButton]: спокойная заливка без рамки.
class QuietButton extends StatelessWidget {
  const QuietButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: Graphite.glassFillStrong,
      foregroundColor: Graphite.text,
      disabledBackgroundColor: Graphite.glassFill,
      disabledForegroundColor: Graphite.textFaint,
      minimumSize: const Size(0, 52),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        fontFamily: Graphite.font,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
    child: Text(label),
  );
}

/// Заголовок полки: крупный текст и серая стрелка «›»; нажатие — весь список.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.onTap});

  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          ),
        ),
        if (onTap != null) LineIcon(Icons24.forward, size: 20, color: Graphite.textFaint),
      ],
    );
    if (onTap == null) return Align(alignment: Alignment.centerLeft, child: row);
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        button: true,
        child: InkWell(borderRadius: BorderRadius.circular(8), onTap: onTap, child: row),
      ),
    );
  }
}

/// Плитка с числом: «24 / книги» в профиле.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Graphite.glassFill,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Graphite.glassRim),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        Text(label, style: TextStyle(fontSize: 12, color: Graphite.textMuted)),
      ],
    ),
  );
}
