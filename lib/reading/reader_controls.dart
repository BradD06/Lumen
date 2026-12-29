import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../reader/full_player.dart' show BookPanel, PanelTab;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'reader_look.dart';

/// Значки строки читалки (контуры 24×24).
abstract final class ReaderIcons {
  static const chapters = 'M9 6h11M9 12h11M9 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01';
  static const theme = 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 4v16M12 8h5M12 12h7M12 16h5';
  static const width = 'M4 6v12M20 6v12M8 12h8M10 9l-2 3 2 3M14 9l2 3-2 3';
  static const timer = 'M12 21a8 8 0 1 0 0-16 8 8 0 0 0 0 16zM12 9v4l2.5 2M9.5 2h5';
  static const search = 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM20 20l-4-4';
  static const listen =
      'M4 15v-3a8 8 0 0 1 16 0v3M3 14h5v7H5a2 2 0 0 1-2-2zM21 14h-5v7h3a2 2 0 0 0 2-2z';
  static const book =
      'M12 6c-2-1.5-5-2-8-1.5V19c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5V4.5c-3-.5-6 0-8 1.5zM12 6v14.5';
}

/// Что открыто над панелью читалки. «Шрифт», «Тема», «Поля» — те же карточки,
/// что во вкладке «Текст» шторки плеера.
enum ReaderCard { chapters, type, theme, width, timer, search }

/// Панель внизу при чтении страницами: на месте панели плеера, но без плеера —
/// полоса страниц главы и кнопки настроек читалки. Открытая — в цвет акцента.
class ReaderSettingsPanel extends StatelessWidget {
  const ReaderSettingsPanel({
    super.key,
    required this.open,
    required this.onCard,
    required this.progress,
    required this.place,
    required this.onSeek,
    this.timerLeft,
  });

  final ReaderCard? open;
  final ValueChanged<ReaderCard> onCard;

  /// Сколько главы пролистано, 0…1.
  final double progress;

  /// «Стр. 3 из 12».
  final String place;
  final ValueChanged<double> onSeek;

  /// «12 мин» вместо подписи «Таймер», пока он идёт.
  final String? timerLeft;

  /// Высота панели без отступа снизу.
  static const height = 132.0;

  static const _cards = [
    (ReaderCard.chapters, 'Главы', ReaderIcons.chapters),
    (ReaderCard.type, 'Шрифт', null),
    (ReaderCard.theme, 'Тема', ReaderIcons.theme),
    (ReaderCard.width, 'Поля', ReaderIcons.width),
    (ReaderCard.timer, 'Таймер', ReaderIcons.timer),
  ];

  @override
  Widget build(BuildContext context) => BookPanel(
    height: height,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ThickSlider(
            label: 'Страница главы',
            value: progress,
            color: Shade.of(context).amber,
            onChanged: onSeek,
          ),
        ),
        Text(
          place,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: Shade.of(context).textMuted),
        ),
        const Spacer(),
        Row(
          children: [
            for (final (card, label, icon) in _cards)
              Expanded(
                child: PanelTab(
                  label: card == ReaderCard.timer ? timerLeft ?? label : label,
                  icon: icon,
                  selected: open == card,
                  onPressed: () => onCard(card),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Карточка над строкой: настройка и её «Сбросить».
class ReaderCardPanel extends StatelessWidget {
  const ReaderCardPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 460),
    child: GlassPanel(radius: 24, padding: const EdgeInsets.all(16), child: child),
  );
}

/// Выбор из нескольких: выбранное на светлом стекле. [big] — для экранов разделов,
/// обычный — для панелей и окон.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.values,
    required this.value,
    required this.onChanged,
    this.big = false,
  });

  final List<(T, String)> values;
  final T value;
  final ValueChanged<T> onChanged;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final shade = Shade.of(context);
    final padding = big ? 4.0 : 3.0;
    final height = big ? 44.0 : 28.0;
    return Container(
      height: height + padding * 2,
      padding: EdgeInsets.all(padding),
      decoration: ShapeDecoration(
        color: big ? shade.glassFill : shade.glassFillStrong,
        shape: StadiumBorder(side: BorderSide(color: shade.glassRim)),
      ),
      child: Row(
        spacing: big ? 4 : 0,
        children: [
          for (final (v, label) in values)
            Expanded(
              child: Semantics(
                button: true,
                selected: v == value,
                child: Material(
                  color: v != value
                      ? Colors.transparent
                      : shade.brightness == Brightness.light
                      ? Colors.white
                      : const Color(0x38FFFFFF),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onChanged(v),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: big ? 6 : 2),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: big ? 15 : 13,
                              fontWeight: v == value ? FontWeight.w600 : FontWeight.w500,
                              color: shade.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ResetRow extends StatelessWidget {
  const _ResetRow({required this.text, required this.onReset});

  final String text;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(text, style: TextStyle(fontSize: 13, color: Shade.of(context).textMuted)),
      ),
      TextButton(
        onPressed: onReset,
        style: TextButton.styleFrom(
          foregroundColor: Shade.of(context).text,
          backgroundColor: Shade.of(context).glassFillStrong,
          minimumSize: const Size(0, 30),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
        ),
        child: const Text('Сбросить', style: TextStyle(fontSize: 13)),
      ),
    ],
  );
}

/// «Аа»: шрифт, размер в пунктах, строк на странице, выравнивание.
class TypeCard extends StatelessWidget {
  const TypeCard({super.key, required this.look});

  final ReaderLook look;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: look,
    builder: (context, _) {
      final span = ReaderLook.maxSize - ReaderLook.minSize;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              for (final f in PageFont.values)
                Expanded(
                  child: _Tile(
                    selected: look.font == f,
                    label: 'Шрифт ${f.title}',
                    onTap: () => look.font = f,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Аа', style: TextStyle(fontFamily: f.family, fontSize: 18)),
                        Text(
                          f.title,
                          style: TextStyle(fontSize: 11, color: Shade.of(context).textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          Row(
            spacing: 10,
            children: [
              const Text('А', style: TextStyle(fontFamily: 'Literata', fontSize: 14)),
              Expanded(
                child: ThickSlider(
                  label: 'Размер текста',
                  value: (look.size - ReaderLook.minSize) / span,
                  onChanged: (v) => look.size = ReaderLook.minSize + v * span,
                ),
              ),
              const Text('А', style: TextStyle(fontFamily: 'Literata', fontSize: 22)),
              SizedBox(
                width: 44,
                child: Text(
                  '${look.size.round()} pt',
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 13, color: Shade.of(context).textMuted),
                ),
              ),
            ],
          ),
          _Labeled(
            label: 'Строк на странице',
            child: Segments(
              values: [for (final d in PageDensity.values) (d, d.title)],
              value: look.density,
              onChanged: (d) => look.density = d,
            ),
          ),
          _Labeled(
            label: 'Выравнивание',
            child: Segments(
              values: const [(true, 'По ширине'), (false, 'Влево')],
              value: look.justify,
              onChanged: (v) => look.justify = v,
            ),
          ),
          _ResetRow(text: 'Шрифт, размер и строки', onReset: look.resetType),
        ],
      );
    },
  );
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
      SizedBox(width: 200, child: child),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.selected,
    required this.label,
    required this.onTap,
    required this.child,
    this.color,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: Material(
      color: color ?? Shade.of(context).glassFillStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? Shade.of(context).amber : Shade.of(context).glassBorder,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(height: 54, child: child),
      ),
    ),
  );
}

/// Тема страницы и свет: левее — темнее, чем позволяет экран, правее — теплее.
class ThemeCard extends StatelessWidget {
  const ThemeCard({super.key, required this.look});

  final ReaderLook look;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: look,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Row(
          spacing: 8,
          children: [
            for (final t in PageTheme.values)
              Expanded(
                child: Column(
                  spacing: 5,
                  children: [
                    _Tile(
                      selected: look.theme == t,
                      label: 'Тема ${t.title}',
                      color: t.page,
                      onTap: () => look.theme = t,
                      child: Center(
                        child: Text(
                          'Аа',
                          style: TextStyle(fontFamily: 'Literata', fontSize: 19, color: t.text),
                        ),
                      ),
                    ),
                    Text(
                      t.title,
                      style: TextStyle(fontSize: 11, color: Shade.of(context).textMuted),
                    ),
                  ],
                ),
              ),
          ],
        ),
        Row(
          spacing: 10,
          children: [
            Text('Темнее', style: TextStyle(fontSize: 12, color: Shade.of(context).textMuted)),
            Expanded(
              child: ThickSlider(
                label: 'Свет страницы',
                value: (look.light + 1) / 2,
                onChanged: (v) {
                  // Середина притягивает: легко вернуть обычный свет.
                  final x = v * 2 - 1;
                  look.light = x.abs() < .06 ? 0 : x;
                },
              ),
            ),
            Text('Теплее', style: TextStyle(fontSize: 12, color: Shade.of(context).textMuted)),
          ],
        ),
        _ResetRow(text: 'Тема и свет', onReset: look.resetTheme),
      ],
    ),
  );
}

/// Поля страницы: по бокам (ширина колонки) и сверху-снизу.
class WidthCard extends StatelessWidget {
  const WidthCard({super.key, required this.look});

  final ReaderLook look;

  static TextStyle _hint(BuildContext context) =>
      TextStyle(fontSize: 12, color: Shade.of(context).textMuted);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: look,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        // Две колонки помещаются только на широком окне.
        if (SpreadGeometry.fits(MediaQuery.sizeOf(context)))
          Segments(
            values: const [(true, 'Две колонки'), (false, 'Одна колонка')],
            value: look.twoColumns,
            onChanged: (v) => look.twoColumns = v,
          ),
        const Text('Ширина текста', style: TextStyle(fontSize: 14)),
        Row(
          spacing: 10,
          children: [
            Text('Уже', style: _hint(context)),
            Expanded(
              child: ThickSlider(
                label: 'Ширина страницы',
                value: look.width,
                onChanged: (v) => look.width = v,
              ),
            ),
            Text('Шире', style: _hint(context)),
          ],
        ),
        const Text('Поля сверху и снизу', style: TextStyle(fontSize: 14)),
        Row(
          spacing: 10,
          children: [
            Text('Меньше', style: _hint(context)),
            Expanded(
              child: ThickSlider(
                label: 'Поля сверху и снизу',
                value: look.margin,
                onChanged: (v) => look.margin = v,
              ),
            ),
            Text('Больше', style: _hint(context)),
          ],
        ),
        _ResetRow(text: 'Поля страницы', onReset: look.resetWidth),
      ],
    ),
  );
}

/// Затемнение и тёплый свет поверх страницы.
class PageLight extends StatelessWidget {
  const PageLight({super.key, required this.light});

  final double light;

  @override
  Widget build(BuildContext context) {
    if (light == 0) return const SizedBox.shrink();
    final color = light < 0
        ? Colors.black.withValues(alpha: -light * .6)
        : const Color(0xFFFF8A2A).withValues(alpha: light * .16);
    return IgnorePointer(child: ColoredBox(color: color));
  }
}
