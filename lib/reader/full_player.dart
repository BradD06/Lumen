import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/widgets.dart' show ThickSlider;
import '../theme/graphite.dart';
import 'narration_controls.dart';
import 'player_sheet.dart' show PlayerTab;
import 'vinyl_view.dart';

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

/// Громкость диктора: белая толстая полоса между значками тихо / громко.
class VoiceVolume extends StatelessWidget {
  const VoiceVolume({super.key, required this.value, this.onChanged});

  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      const PlayerIcon(PlayerTabIcons.volumeLow, size: 16, filled: true, color: Graphite.textMuted),
      Expanded(
        child: ThickSlider(value: value, label: 'Громкость диктора', onChanged: onChanged),
      ),
      const PlayerIcon(PlayerTabIcons.volumeHigh, size: 20, color: Graphite.textMuted),
    ],
  );
}

/// Нижний ряд плеера, как в Apple Music: «Текст» (переключает текст и пластинку)
/// и вкладки шторки «Голос · Музыка · Главы · Сон».
class PlayerModeRow extends StatelessWidget {
  const PlayerModeRow({
    super.key,
    required this.vinyl,
    required this.onVinyl,
    required this.onTab,
    this.labels = true,
  });

  /// Сейчас вид «Пластинка».
  final bool vinyl;
  final ValueChanged<bool> onVinyl;
  final ValueChanged<PlayerTab> onTab;

  /// Подписи под значками (у полноэкранного плеера), у панели под текстом — без них.
  final bool labels;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      _ModeButton(
        // Кнопка говорит, куда переключит.
        tooltip: vinyl ? 'Текст' : 'Пластинка',
        label: labels ? 'Текст' : null,
        icon: PlayerTabIcons.text,
        // Текст открыт — кнопка белая; на пластинке — серый кружок.
        style: vinyl ? _ModeStyle.soft : _ModeStyle.on,
        onPressed: () => onVinyl(!vinyl),
      ),
      for (final tab in [PlayerTab.voice, PlayerTab.music, PlayerTab.chapters, PlayerTab.sleep])
        _ModeButton(
          tooltip: tab.label,
          label: labels ? tab.label : null,
          icon: PlayerTabIcons.of(tab),
          onPressed: () => onTab(tab),
        ),
    ],
  );
}

enum _ModeStyle { plain, soft, on }

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.label,
    this.style = _ModeStyle.plain,
  });

  final String tooltip;
  final String? label;
  final String icon;
  final VoidCallback onPressed;
  final _ModeStyle style;

  @override
  Widget build(BuildContext context) {
    final on = style == _ModeStyle.on;
    final lit = style != _ModeStyle.plain;
    final circle = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: switch (style) {
          _ModeStyle.on => Graphite.accent,
          _ModeStyle.soft => Graphite.glassFillStrong,
          _ModeStyle.plain => null,
        },
      ),
      alignment: Alignment.center,
      child: PlayerIcon(
        icon,
        size: 21,
        color: on ? Graphite.onAccent : (lit ? Graphite.text : Graphite.textMuted),
      ),
    );
    return Tooltip(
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                circle,
                if (label != null)
                  Text(
                    label!,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: lit ? FontWeight.w600 : FontWeight.w500,
                      color: lit ? Graphite.text : Graphite.textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Полноэкранный плеер в открытой книге — вид «Пластинка» (макет в стиле Apple Music,
/// Брэд, 02.12.2026): большая пластинка, где обложка книги — наклейка, вокруг янтарное
/// кольцо прогресса; под ней глава и книга, толстая полоса со временем и скоростью,
/// кнопки, громкость диктора и ряд «Текст · Голос · Музыка · Главы · Сон».
/// На широком окне пластинка слева, всё остальное справа вместе с звучащим предложением.
class FullPlayer extends StatelessWidget {
  const FullPlayer({
    super.key,
    required this.book,
    required this.chapterTitle,
    required this.view,
    required this.actions,
    required this.progress,
    required this.seconds,
    required this.line,
    required this.onSeek,
    required this.onVinyl,
    required this.onTab,
    this.top = 0,
  });

  final Book book;
  final String chapterTitle;
  final NarrationView view;
  final NarrationActions actions;
  final ValueListenable<double> progress;

  /// Примерная длина главы при текущей скорости.
  final double seconds;

  /// Звучащее предложение (на широком окне — справа от пластинки).
  final ValueListenable<VinylLine?> line;
  final ValueChanged<double> onSeek;
  final ValueChanged<bool> onVinyl;
  final ValueChanged<PlayerTab> onTab;

  /// Место под шапку.
  final double top;

  /// С какой ширины пластинка слева, а кнопки справа.
  static const wideFrom = VinylView.wideFrom;

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final bottom = (safeBottom > 0 ? safeBottom : 0) + 18.0;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= wideFrom;
        final height = box.maxHeight - top - bottom;
        final titles = _Titles(chapter: chapterTitle, book: book.title, wide: wide);
        final timeline = ChapterTimeline(
          progress: progress,
          seconds: seconds,
          speed: view.speed,
          onSeek: onSeek,
          onSpeed: actions.speed,
        );
        final transport = PlayerTransport(view: view, actions: actions);
        final volume = VoiceVolume(value: view.voiceVolume, onChanged: actions.voiceVolume);
        final row = PlayerModeRow(vinyl: true, onVinyl: onVinyl, onTab: onTab);
        if (wide) {
          final size = math.min(height * .72, box.maxWidth * .34).clamp(180.0, 460.0);
          return Padding(
            padding: EdgeInsets.fromLTRB(56, top, 56, bottom),
            child: Row(
              spacing: 64,
              children: [
                Expanded(
                  child: Center(
                    child: Turntable(
                      size: size,
                      book: book,
                      progress: progress,
                      spinning: view.playing,
                      onTap: actions.playPause,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          titles,
                          const SizedBox(height: 18),
                          ValueListenableBuilder<VinylLine?>(
                            valueListenable: line,
                            builder: (context, value, _) =>
                                VinylSentence(line: value, size: 22, align: TextAlign.start),
                          ),
                          const SizedBox(height: 26),
                          timeline,
                          const SizedBox(height: 14),
                          transport,
                          const SizedBox(height: 14),
                          volume,
                          const SizedBox(height: 26),
                          row,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        // Телефон: всё по столбику; пластинка — сколько останется места.
        const fixed = 380.0;
        final size = math.min(box.maxWidth - 84, height - fixed).clamp(140.0, 380.0);
        return Padding(
          padding: EdgeInsets.fromLTRB(28, top, 28, bottom),
          child: Column(
            children: [
              const Spacer(),
              Turntable(
                size: size,
                book: book,
                progress: progress,
                spinning: view.playing,
                onTap: actions.playPause,
              ),
              const Spacer(),
              titles,
              const SizedBox(height: 14),
              timeline,
              const SizedBox(height: 6),
              transport,
              const SizedBox(height: 8),
              volume,
              const Spacer(),
              row,
            ],
          ),
        );
      },
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles({required this.chapter, required this.book, required this.wide});

  final String chapter;
  final String book;
  final bool wide;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 2,
    children: [
      Text(
        chapter,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: wide ? 26 : 21,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      Text(
        book,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: wide ? 19 : 17, color: Graphite.textMuted),
      ),
    ],
  );
}

/// Панель под текстом главы (вид «Текст», как «слова песни» в Apple Music): толстая
/// янтарная полоса со временем и скоростью, кнопки и ряд значков без подписей.
class TextPlayerPanel extends StatelessWidget {
  const TextPlayerPanel({
    super.key,
    required this.view,
    required this.actions,
    required this.progress,
    required this.seconds,
    required this.onSeek,
    required this.onVinyl,
    required this.onTab,
  });

  final NarrationView view;
  final NarrationActions actions;
  final ValueListenable<double> progress;
  final double seconds;
  final ValueChanged<double> onSeek;
  final ValueChanged<bool> onVinyl;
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
            PlayerModeRow(vinyl: false, onVinyl: onVinyl, onTab: onTab, labels: false),
          ],
        ),
      ),
    ),
  );
}
