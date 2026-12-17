import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../reader/narration_controls.dart' show PlayerIcon;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'reader_look.dart';

/// Значки строки читалки (контуры 24×24).
abstract final class ReaderIcons {
  static const chapters = 'M9 6h11M9 12h11M9 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01';
  static const theme = 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 4v16M12 8h5M12 12h7M12 16h5';
  static const width = 'M4 6v12M20 6v12M8 12h8M10 9l-2 3 2 3M14 9l2 3-2 3';
  static const search = 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM20 20l-4-4';
  static const listen =
      'M4 15v-3a8 8 0 0 1 16 0v3M3 14h5v7H5a2 2 0 0 1-2-2zM21 14h-5v7h3a2 2 0 0 0 2-2z';
  static const book =
      'M12 6c-2-1.5-5-2-8-1.5V19c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5V4.5c-3-.5-6 0-8 1.5zM12 6v14.5';
}

/// Что открыто над панелью читалки. «Шрифт», «Тема», «Поля» — те же карточки,
/// что во вкладке «Текст» шторки плеера.
enum ReaderCard { chapters, type, theme, width, search }

/// Панель внизу при чтении страницами: на месте панели плеера, но без плеера —
/// полоса страниц главы и кнопки настроек читалки. Открытая — белый кружок.
class ReaderSettingsPanel extends StatelessWidget {
  const ReaderSettingsPanel({
    super.key,
    required this.open,
    required this.onCard,
    required this.progress,
    required this.place,
    required this.onSeek,
  });

  final ReaderCard? open;
  final ValueChanged<ReaderCard> onCard;

  /// Сколько главы пролистано, 0…1.
  final double progress;

  /// «Стр. 3 из 12».
  final String place;
  final ValueChanged<double> onSeek;

  /// Высота панели без отступа снизу.
  static const height = 132.0;

  static const maxWidth = 520.0;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: maxWidth),
    child: SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ThickSlider(label: 'Страница главы', value: progress, onChanged: onSeek),
            const SizedBox(height: 6),
            Text(
              place,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Graphite.textMuted),
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final (card, label) in const [
                  (ReaderCard.chapters, 'Главы'),
                  (ReaderCard.type, 'Шрифт'),
                  (ReaderCard.theme, 'Тема'),
                  (ReaderCard.width, 'Поля'),
                ])
                  _SettingButton(
                    label: label,
                    icon: switch (card) {
                      ReaderCard.chapters => ReaderIcons.chapters,
                      ReaderCard.theme => ReaderIcons.theme,
                      ReaderCard.width => ReaderIcons.width,
                      _ => null,
                    },
                    selected: open == card,
                    onPressed: () => onCard(card),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Кнопка панели читалки: значок в кружке и подпись под ним.
class _SettingButton extends StatelessWidget {
  const _SettingButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;

  /// Без значка — буквы «Аа».
  final String? icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Graphite.onAccent : Graphite.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onPressed,
        radius: 34,
        child: SizedBox(
          width: 68,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Graphite.accent : Colors.transparent,
                ),
                child: Center(
                  child: icon == null
                      ? Text(
                          'Аа',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: color),
                        )
                      : PlayerIcon(icon!, size: 21, color: color),
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: selected ? Graphite.text : Graphite.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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

/// Выбор из нескольких: выбранный — белый, как вкладки шторки плеера.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.values, required this.value, required this.onChanged});

  final List<(T, String)> values;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: Graphite.glassFillStrong,
      borderRadius: BorderRadius.circular(17),
    ),
    child: Row(
      children: [
        for (final (v, label) in values)
          Expanded(
            child: Semantics(
              button: true,
              selected: v == value,
              child: Material(
                color: v == value ? Graphite.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onChanged(v),
                  child: Center(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: v == value ? FontWeight.w700 : FontWeight.w500,
                        color: v == value ? Graphite.onAccent : Graphite.text,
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

class _ResetRow extends StatelessWidget {
  const _ResetRow({required this.text, required this.onReset});

  final String text;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(text, style: const TextStyle(fontSize: 13, color: Graphite.textMuted)),
      ),
      TextButton(
        onPressed: onReset,
        style: TextButton.styleFrom(
          foregroundColor: Graphite.text,
          backgroundColor: Graphite.glassFillStrong,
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
                          style: const TextStyle(fontSize: 11, color: Graphite.textMuted),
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
                  style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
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
    this.color = Graphite.glassFill,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? Graphite.accent : Graphite.glassBorder,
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
                    Text(t.title, style: const TextStyle(fontSize: 11, color: Graphite.textMuted)),
                  ],
                ),
              ),
          ],
        ),
        Row(
          spacing: 10,
          children: [
            const Text('Темнее', style: TextStyle(fontSize: 12, color: Graphite.textMuted)),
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
            const Text('Теплее', style: TextStyle(fontSize: 12, color: Graphite.textMuted)),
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

  static const _hint = TextStyle(fontSize: 12, color: Graphite.textMuted);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: look,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text('Ширина текста', style: TextStyle(fontSize: 14)),
        Row(
          spacing: 10,
          children: [
            const Text('Уже', style: _hint),
            Expanded(
              child: ThickSlider(
                label: 'Ширина страницы',
                value: look.width,
                onChanged: (v) => look.width = v,
              ),
            ),
            const Text('Шире', style: _hint),
          ],
        ),
        const Text('Поля сверху и снизу', style: TextStyle(fontSize: 14)),
        Row(
          spacing: 10,
          children: [
            const Text('Меньше', style: _hint),
            Expanded(
              child: ThickSlider(
                label: 'Поля сверху и снизу',
                value: look.margin,
                onChanged: (v) => look.margin = v,
              ),
            ),
            const Text('Больше', style: _hint),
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
