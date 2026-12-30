import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/widgets.dart' show ThickSlider;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'narration_controls.dart';
import 'player_sheet.dart' show PlayerTab;

/// «14:52», а больше часа — «1:04:52».
String clockOf(Duration d) {
  final s = d.inSeconds.abs();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

/// Значки вкладок и кнопок нижнего ряда плеера (viewBox 24×24, линия).
abstract final class PlayerTabIcons {
  static const text = 'M4 5h16v11H9l-5 4zM8 9h8M8 12h5';
  static const voice =
      'M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3zM5 11a7 7 0 0 0 14 0M12 18v3';
  static const music =
      'M9 18V5l11-2v13M9 18a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0zM20 16a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0z';
  static const chapters = 'M9 6h11M9 12h11M9 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01';
  static const sleep = 'M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z';
  static const volumeLow = 'M4 9h4l5-4v14l-5-4H4z';
  static const volumeHigh =
      'M3 9h4l5-4v14l-5-4H3zM15.5 8.5a5 5 0 0 1 0 7M18.5 6a8.5 8.5 0 0 1 0 12';

  static String of(PlayerTab tab) => switch (tab) {
    PlayerTab.voice => voice,
    PlayerTab.music => music,
    PlayerTab.chapters => chapters,
    PlayerTab.text => text,
    PlayerTab.sleep => sleep,
  };
}

/// Толстая полоса главы (перемотка нажатием и пальцем), под ней
/// прошедшее время, скорость и сколько осталось — как в Apple Music.
class ChapterTimeline extends StatelessWidget {
  const ChapterTimeline({
    super.key,
    required this.progress,
    required this.seconds,
    required this.speed,
    this.onSeek,
    this.onSpeed,
  });

  /// Сколько главы прочитано, 0…1.
  final ValueListenable<double> progress;

  /// Примерная длина главы при текущей скорости.
  final double seconds;
  final double speed;

  final ValueChanged<double>? onSeek;

  /// Следующая скорость по кругу.
  final ValueChanged<double>? onSpeed;

  double get _nextSpeed {
    const all = NarrationView.speeds;
    final i = all.indexWhere((s) => s > speed + .001);
    return i < 0 ? all.first : all[i];
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: Shade.of(context).textMuted,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (context, value, _) {
        final v = value.clamp(0.0, 1.0);
        final done = Duration(seconds: (seconds * v).round());
        final left = Duration(seconds: (seconds * (1 - v)).round());
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ThickSlider(
              value: v,
              label: 'Прочитано',
              color: Shade.of(context).amber,
              onChanged: onSeek,
            ),
            Row(
              children: [
                Expanded(child: Text(clockOf(done), style: muted)),
                _SpeedChip(
                  label: NarrationView.speedLabel(speed),
                  onPressed: onSpeed == null ? null : () => onSpeed!(_nextSpeed),
                ),
                Expanded(
                  child: Text('−${clockOf(left)}', textAlign: TextAlign.end, style: muted),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Скорость',
    child: Material(
      color: Shade.of(context).glassFillStrong,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Shade.of(context).text,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Ряд кнопок плеера: −15 с, предыдущая фраза, крупная пауза, следующая фраза, +15 с.
class PlayerTransport extends StatelessWidget {
  const PlayerTransport({super.key, required this.view, required this.actions});

  final NarrationView view;
  final NarrationActions actions;

  @override
  Widget build(BuildContext context) {
    const skip = 27.0;
    const phrase = 27.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        PlayerButton(
          label: 'Назад на 15 секунд',
          onPressed: actions.back15,
          size: 52,
          child: _Bright(PlayerIcon(PlayerPaths.back15, size: skip)),
        ),
        PlayerButton(
          label: 'Предыдущая фраза',
          onPressed: actions.previousPhrase,
          size: 52,
          child: _Bright(PlayerIcon(PlayerPaths.rewind, size: phrase, filled: true)),
        ),
        PlayPauseButton(
          playing: view.playing,
          loading: view.loading,
          onPressed: actions.playPause,
          size: 74,
        ),
        PlayerButton(
          label: 'Следующая фраза',
          onPressed: actions.nextPhrase,
          size: 52,
          child: _Bright(PlayerIcon(PlayerPaths.fastForward, size: phrase, filled: true)),
        ),
        PlayerButton(
          label: 'Вперёд на 15 секунд',
          onPressed: actions.forward15,
          size: 52,
          child: _Bright(PlayerIcon(PlayerPaths.forward15, size: skip)),
        ),
      ],
    );
  }
}

/// Кнопки плеера яркие, а не серые; погашенная остаётся серой.
class _Bright extends StatelessWidget {
  const _Bright(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final on = IconTheme.of(context).color != Shade.of(context).track;
    return IconTheme(
      data: IconThemeData(color: on ? Shade.of(context).text : Shade.of(context).track),
      child: child,
    );
  }
}

/// Нижний ряд плеера: «Текст» (вид текста: шрифт, тема, поля) и вкладки шторки
/// «Голос · Музыка · Главы · Сон», с подписями.
class PlayerModeRow extends StatelessWidget {
  const PlayerModeRow({super.key, required this.onTab});

  final ValueChanged<PlayerTab> onTab;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final tab in [
        PlayerTab.voice,
        PlayerTab.music,
        PlayerTab.chapters,
        PlayerTab.text,
        PlayerTab.sleep,
      ])
        Expanded(
          child: PanelTab(
            label: tab.label,
            icon: PlayerTabIcons.of(tab),
            onPressed: () => onTab(tab),
          ),
        ),
    ],
  );
}

/// Вкладка нижней панели книги: значок и подпись; открытая — в цвет акцента.
class PanelTab extends StatelessWidget {
  const PanelTab({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.selected = false,
  });

  final String label;

  /// Без значка — буквы «Аа».
  final String? icon;
  final bool selected;
  final VoidCallback onPressed;

  static const height = 54.0;

  @override
  Widget build(BuildContext context) {
    final c = Shade.of(context);
    final color = selected ? c.onAccent : c.text;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? c.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: height,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.15,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 4,
                children: [
                  SizedBox(
                    height: 22,
                    child: icon == null
                        ? Text(
                            'Аа',
                            style: TextStyle(
                              fontSize: 17,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          )
                        : PlayerIcon(icon!, size: 22, color: color),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(fontSize: 12, height: 1.2, color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Плавающая панель книги внизу экрана: плеер под голосом, настройки при чтении.
class BookPanel extends StatelessWidget {
  const BookPanel({super.key, required this.height, required this.child, this.width = maxWidth});

  final double height;

  /// Не шире этого.
  final double width;
  final Widget child;

  /// Отступ от краёв окна на телефоне.
  static const margin = 12.0;
  static const maxWidth = 640.0;

  @override
  Widget build(BuildContext context) {
    final c = Shade.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: margin),
      child: ConstrainedBox(
        constraints: BoxConstraints.tightFor(height: height).copyWith(maxWidth: width, minWidth: 0),
        child: Glass(
          radius: 34,
          blur: 44,
          fill: c.panelFill,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// Панель под текстом главы: полоса главы, время и скорость, кнопки и вкладки.
class TextPlayerPanel extends StatelessWidget {
  const TextPlayerPanel({
    super.key,
    required this.view,
    required this.actions,
    required this.progress,
    required this.seconds,
    required this.onSeek,
    required this.onTab,
    this.wide = false,
  });

  /// В одну строку во всю ширину: под двумя колонками, чтобы тексту осталось больше места.
  final bool wide;

  final NarrationView view;
  final NarrationActions actions;
  final ValueListenable<double> progress;
  final double seconds;
  final ValueChanged<double> onSeek;
  final ValueChanged<PlayerTab> onTab;

  /// Высота панели без отступа снизу.
  static const height = 258.0;
  static const wideHeight = 98.0;

  @override
  Widget build(BuildContext context) => wide ? _row() : _column();

  Widget _row() => BookPanel(
    height: wideHeight,
    width: 1180,
    child: Row(
      spacing: 18,
      children: [
        SizedBox(
          width: 290,
          child: PlayerTransport(view: view, actions: actions),
        ),
        Expanded(
          child: ChapterTimeline(
            progress: progress,
            seconds: seconds,
            speed: view.speed,
            onSeek: onSeek,
            onSpeed: actions.speed,
          ),
        ),
        SizedBox(width: 320, child: PlayerModeRow(onTab: onTab)),
      ],
    ),
  );

  Widget _column() => BookPanel(
    height: height,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ChapterTimeline(
            progress: progress,
            seconds: seconds,
            speed: view.speed,
            onSeek: onSeek,
            onSpeed: actions.speed,
          ),
        ),
        const SizedBox(height: 6),
        PlayerTransport(view: view, actions: actions),
        const Spacer(),
        PlayerModeRow(onTab: onTab),
      ],
    ),
  );
}

/// Маленькая круглая кнопка над плеером: вернуться к строке, которую читает голос
/// (Брэд, 30.12.2026). Видна, только когда этой строки нет на экране; стрелка — в её сторону.
class ReturnToVoiceButton extends StatelessWidget {
  const ReturnToVoiceButton({super.key, required this.away, required this.onPressed});

  /// −1 — голос выше, 1 — ниже, 0 — его строка на экране.
  final ValueListenable<int> away;
  final VoidCallback onPressed;

  static const size = 44.0;
  static const label = 'К месту, где читает голос';

  @override
  Widget build(BuildContext context) {
    final c = Shade.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: away,
      builder: (context, side, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: side == 0
            ? const SizedBox.square(dimension: size)
            : Glass(
                key: ValueKey(side),
                radius: size / 2,
                fill: c.panelFill,
                child: Material(
                  type: MaterialType.transparency,
                  child: PlayerButton(
                    label: label,
                    onPressed: onPressed,
                    size: size,
                    child: Icon(
                      side < 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                      size: 22,
                      color: c.accent,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
