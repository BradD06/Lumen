import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/widgets.dart' show ThickSlider;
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

/// Толстая янтарная полоса главы (перемотка нажатием и пальцем), под ней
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
    const muted = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: Graphite.textMuted,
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
            ThickSlider(value: v, label: 'Прочитано', color: Graphite.amber, onChanged: onSeek),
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
      color: Graphite.glassFillStrong,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Graphite.text),
          ),
        ),
      ),
    ),
  );
}

/// Ряд кнопок плеера: −15 с, предыдущая фраза, крупная пауза, следующая фраза, +15 с.
class PlayerTransport extends StatelessWidget {
  const PlayerTransport({super.key, required this.view, required this.actions, this.big = true});

  final NarrationView view;
  final NarrationActions actions;

  /// Полноэкранный плеер — крупнее; панель под текстом — чуть меньше.
  final bool big;

  @override
  Widget build(BuildContext context) {
    final skip = big ? 30.0 : 26.0;
    final phrase = big ? 36.0 : 30.0;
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
          size: 60,
          child: _Bright(PlayerIcon(PlayerPaths.rewind, size: phrase, filled: true)),
        ),
        PlayPauseButton(
          playing: view.playing,
          loading: view.loading,
          onPressed: actions.playPause,
          size: big ? 80 : 68,
          bare: true,
        ),
        PlayerButton(
          label: 'Следующая фраза',
          onPressed: actions.nextPhrase,
          size: 60,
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

/// Кнопки полноэкранного плеера белые, а не серые; погашенная остаётся серой.
class _Bright extends StatelessWidget {
  const _Bright(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final on = IconTheme.of(context).color != Graphite.track;
    return IconTheme(
      data: IconThemeData(color: on ? Graphite.text : Graphite.track),
      child: child,
    );
  }
}

/// Нижний ряд плеера, как в Apple Music: «Текст» (вид текста: шрифт, тема, поля)
/// и вкладки шторки «Голос · Музыка · Главы · Сон».
class PlayerModeRow extends StatelessWidget {
  const PlayerModeRow({super.key, required this.onTab});

  final ValueChanged<PlayerTab> onTab;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (final tab in [
        PlayerTab.text,
        PlayerTab.voice,
        PlayerTab.music,
        PlayerTab.chapters,
        PlayerTab.sleep,
      ])
        _ModeButton(tooltip: tab.label, icon: PlayerTabIcons.of(tab), onPressed: () => onTab(tab)),
    ],
  );
}

/// Значок нижнего ряда: открывает шторку на своей вкладке.
class _ModeButton extends StatelessWidget {
  const _ModeButton({required this.tooltip, required this.icon, required this.onPressed});

  final String tooltip;
  final String icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onPressed,
        radius: 30,
        child: SizedBox(
          width: 60,
          height: 44,
          child: Center(child: PlayerIcon(icon, size: 21, color: Graphite.textMuted)),
        ),
      ),
    ),
  );
}

/// Панель под текстом главы (как «слова песни» в Apple Music): толстая
/// янтарная полоса со временем и скоростью, кнопки и ряд значков без подписей.
class TextPlayerPanel extends StatelessWidget {
  const TextPlayerPanel({
    super.key,
    required this.view,
    required this.actions,
    required this.progress,
    required this.seconds,
    required this.onSeek,
    required this.onTab,
  });

  final NarrationView view;
  final NarrationActions actions;
  final ValueListenable<double> progress;
  final double seconds;
  final ValueChanged<double> onSeek;
  final ValueChanged<PlayerTab> onTab;

  /// Высота панели без отступа снизу.
  static const height = 196.0;

  static const maxWidth = 520.0;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: maxWidth),
    child: SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            ChapterTimeline(
              progress: progress,
              seconds: seconds,
              speed: view.speed,
              onSeek: onSeek,
              onSpeed: actions.speed,
            ),
            PlayerTransport(view: view, actions: actions, big: false),
            const Spacer(),
            PlayerModeRow(onTab: onTab),
          ],
        ),
      ),
    ),
  );
}
