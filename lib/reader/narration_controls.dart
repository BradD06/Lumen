import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/music.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';

/// Что показывает блок озвучки; его отдаёт озвучка (`NarrationController`).
@immutable
class NarrationView {
  const NarrationView({
    this.playing = false,
    this.loading = false,
    this.speed = 1.0,
    this.voiceName,
    this.musicOn = false,
    this.musicVolume = 0.3,
    this.voiceVolume = 1,
    this.musicTrack = 0,
    this.musicNote,
    this.sleepTimer,
    this.sleepChoice,
    this.fallingAsleep = false,
    this.notice,
    this.problem,
    this.heroes,
  });

  final bool playing;

  /// Голос ещё готовит фразу: вокруг паузы крутится кольцо.
  final bool loading;
  final double speed;
  final String? voiceName;
  final bool musicOn;

  /// Громкость музыки под голосом, 0…1.
  final double musicVolume;

  /// Громкость диктора, 0…1.
  final double voiceVolume;

  /// Номер в `musicTracks`.
  final int musicTrack;

  /// Что сказать под мелодиями: какое сейчас настроение или что книга ещё размечается.
  final String? musicNote;

  /// Сколько осталось до таймера сна (`Duration.zero` — до конца главы); `null` — выключен.
  final Duration? sleepTimer;

  /// Какое время выбрали в таймере сна (`Duration.zero` — конец главы); `null` — выключен.
  final Duration? sleepChoice;

  /// Таймер сна сработал: книга дочитывает фразу и плавно стихает.
  final bool fallingAsleep;

  /// Что сказать вместо «Глава N из M»: «Сервер не отвечает · жду».
  final String? notice;

  /// Почему голос молчит: заголовок и пояснение для карточки над плеером; `null` — всё хорошо.
  final ({String title, String text})? problem;

  /// Герои книги для вкладки «Голос»: «5, с голосом 3»; `null` — строки нет.
  final String? heroes;

  /// Скорости из макета.
  static const speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];

  /// Выбор музыки: «По сценам», дальше мелодии (`MusicTrack.picks`).
  static final musicTracks = ['По сценам', for (final t in MusicTrack.picks) t.title];

  /// «1,25×» — с запятой, как в макете.
  static String speedLabel(double speed) {
    final s = speed == speed.roundToDouble()
        ? speed.toStringAsFixed(1)
        : speed.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
    return '${s.replaceAll('.', ',')}×';
  }

  @override
  bool operator ==(Object other) =>
      other is NarrationView &&
      other.playing == playing &&
      other.loading == loading &&
      other.speed == speed &&
      other.voiceName == voiceName &&
      other.musicOn == musicOn &&
      other.musicVolume == musicVolume &&
      other.voiceVolume == voiceVolume &&
      other.musicTrack == musicTrack &&
      other.musicNote == musicNote &&
      other.sleepTimer?.inMinutes == sleepTimer?.inMinutes &&
      (other.sleepTimer == null) == (sleepTimer == null) &&
      other.sleepChoice == sleepChoice &&
      other.fallingAsleep == fallingAsleep &&
      other.notice == notice &&
      other.problem == problem &&
      other.heroes == heroes;

  @override
  int get hashCode => Object.hash(
    playing,
    loading,
    speed,
    voiceName,
    musicOn,
    musicVolume,
    voiceVolume,
    musicTrack,
    musicNote,
    sleepTimer?.inMinutes,
    sleepChoice,
    fallingAsleep,
    notice,
    problem,
    heroes,
  );
}

/// Что делают кнопки. Неподключённая кнопка (`null`) видна, но погашена.
@immutable
class NarrationActions {
  const NarrationActions({
    this.playPause,
    this.back15,
    this.forward15,
    this.previousPhrase,
    this.nextPhrase,
    this.speed,
    this.sleep,
    this.voice,
    this.music,
    this.musicVolume,
    this.voiceVolume,
    this.musicTrack,
    this.heroes,
  });

  final VoidCallback? playPause;
  final VoidCallback? back15;
  final VoidCallback? forward15;
  final VoidCallback? previousPhrase;
  final VoidCallback? nextPhrase;
  final ValueChanged<double>? speed;

  /// Таймер сна: через столько минут, `Duration.zero` — в конце главы, `null` — выключить.
  final ValueChanged<Duration?>? sleep;

  /// Полный список голосов (окно «Голос диктора»).
  final VoidCallback? voice;
  final ValueChanged<bool>? music;
  final ValueChanged<double>? musicVolume;
  final ValueChanged<double>? voiceVolume;

  /// Выбрать дорожку музыки (номер в `NarrationView.musicTracks`).
  final ValueChanged<int>? musicTrack;

  /// Окно «Герои книги».
  final VoidCallback? heroes;
}

/// Контуры иконок плеера (viewBox 24×24).
abstract final class PlayerPaths {
  static const back15 = 'M3 12a9 9 0 1 0 3-6.7M3 4v5h5';
  static const forward15 = 'M21 12a9 9 0 1 1-3-6.7M21 4v5h-5';
  static const previous = 'M18 5L8 12l10 7zM5 5h2v14H5z';
  static const next = 'M6 5l10 7-10 7zM17 5h2v14h-2z';
  static const play = 'M7 4l13 8-13 8z';
  static const pause = 'M7 4h4v16H7zM13 4h4v16h-4z';
  static const back = 'M15 5l-7 7 7 7';

  /// Предыдущая и следующая фраза — двойные треугольники, как в Apple Music.
  static const rewind = 'M21 6.5v11l-8-5.5zM12 6.5v11l-8-5.5z';
  static const fastForward = 'M3 6.5v11l8-5.5zM12 6.5v11l8-5.5z';

  /// «Ещё»: три точки.
  static const more =
      'M5 10.2a1.8 1.8 0 1 1 0 3.6 1.8 1.8 0 0 1 0-3.6zM12 10.2a1.8 1.8 0 1 1 0 3.6 '
      '1.8 1.8 0 0 1 0-3.6zM19 10.2a1.8 1.8 0 1 1 0 3.6 1.8 1.8 0 0 1 0-3.6z';

  /// «Текст»: строки.
  static const lines = 'M4 6h16M4 11h16M4 16h10';
}

/// Иконка плеера: линия 1.6 или заливка; цвет — из `IconTheme`, если не задан.
class PlayerIcon extends StatelessWidget {
  const PlayerIcon(this.path, {super.key, this.size = 22, this.filled = false, this.color});

  final String path;
  final double size;
  final bool filled;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? IconTheme.of(context).color ?? Shade.of(context).text;
    final paint = filled
        ? 'fill="#FFFFFF"'
        : 'fill="none" stroke="#FFFFFF" stroke-width="1.6" '
              'stroke-linecap="round" stroke-linejoin="round"';
    return SvgPicture.string(
      '<svg viewBox="0 0 24 24" $paint><path d="$path"/></svg>',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Тонкое стекло читалки: размытие, еле заметная заливка, светлая кромка, без тени.
class HairlineGlass extends StatelessWidget {
  const HairlineGlass({
    super.key,
    required this.child,
    this.radius = 22,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Glass(
    radius: radius,
    blur: 24,
    fill: Shade.of(context).hairlineFill,
    shadow: false,
    padding: padding,
    child: child,
  );
}

/// Голая кнопка-иконка 44 pt с подсказкой; погашена без [onPressed].
class PlayerButton extends StatelessWidget {
  const PlayerButton({
    super.key,
    required this.label,
    required this.child,
    this.onPressed,
    this.size = 44,
  });

  final String label;
  final Widget child;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final on = onPressed != null;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        enabled: on,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: size / 2,
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: IconTheme(
                data: IconThemeData(
                  color: on ? Shade.of(context).textMuted : Shade.of(context).track,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Пауза / «Слушать»: круг в цвет акцента; пока голос готовит фразу — в нём бежит кольцо.
class PlayPauseButton extends StatelessWidget {
  const PlayPauseButton({
    super.key,
    required this.playing,
    required this.loading,
    this.onPressed,
    this.size = 52,
  });

  final bool playing;
  final bool loading;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Shade.of(context);
    final label = playing ? 'Пауза' : 'Слушать';
    final icon = AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: PlayerIcon(
        playing ? PlayerPaths.pause : PlayerPaths.play,
        key: ValueKey(playing),
        size: size * .46,
        filled: true,
        color: c.onAccent,
      ),
    );
    return Tooltip(
      message: '$label  Пробел',
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: size / 2,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: onPressed == null ? c.track : c.accent,
                  border: Border.all(color: const Color(0x59FFFFFF)),
                ),
                child: icon,
              ),
              if (loading)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: size - 10,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: c.onAccent),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
