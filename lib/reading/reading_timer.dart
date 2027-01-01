import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart' show ThickSlider;
import '../narration/music.dart';
import '../narration/narration_controller.dart';
import '../screens/tab_page.dart' show AccentButton;
import '../theme/graphite.dart';
import 'reader_controls.dart';

/// Таймер чтения глазами (Брэд, 29.12.2026). Идёт, только пока страницы на виду: свернули
/// приложение или закрыли крышку — ждёт. Минуты дня он не пишет: их, как и раньше, считает
/// листание страниц (`_countTime` в `page_reader.dart`), иначе время посчиталось бы дважды.
final class ReadingTimer extends ChangeNotifier {
  ReadingTimer({required this.onDone});

  /// Варианты в карточке «Таймер».
  static const choices = [
    Duration(minutes: 10),
    Duration(minutes: 20),
    Duration(minutes: 30),
    Duration(minutes: 45),
    Duration(minutes: 60),
  ];

  /// «Ещё 10 мин», когда время вышло.
  static const more = Duration(minutes: 10);

  /// Время вышло.
  final VoidCallback onDone;

  static const _second = Duration(seconds: 1);

  Timer? _ticks;
  var _away = false;

  /// Что выбрали в карточке; `null` — выключен.
  Duration? get chosen => _chosen;
  Duration? _chosen;

  /// Сколько осталось; `null` — выключен.
  Duration? get left => _left;
  Duration? _left;

  /// Сколько прочитали под таймером, вместе с добавленными минутами; ноль — ещё не вышло.
  Duration get finished => _finished;
  Duration _finished = Duration.zero;

  /// Время вышло, и человек ещё не ответил.
  bool get isUp => _up;
  var _up = false;

  /// «12 мин», округляя вверх: пока идёт последняя минута — «1 мин».
  String? get leftText {
    final left = _left;
    return left == null ? null : '${(left.inSeconds / 60).ceil()} мин';
  }

  void start(Duration time) {
    _finished = Duration.zero;
    _run(time);
    _chosen = time;
    notifyListeners();
  }

  /// Продолжить после конца.
  void extend() {
    _run(more);
    notifyListeners();
  }

  /// Выключить или закрыть «Время вышло».
  void stop() {
    _ticks?.cancel();
    _ticks = null;
    _left = null;
    _chosen = null;
    _up = false;
    _finished = Duration.zero;
    notifyListeners();
  }

  /// Страницы ушли с глаз или вернулись.
  set away(bool value) {
    if (_away == value) return;
    _away = value;
    _tickIfNeeded();
  }

  void _run(Duration time) {
    _up = false;
    _left = time;
    _tickIfNeeded();
  }

  void _tickIfNeeded() {
    _ticks?.cancel();
    _ticks = _left == null || _away ? null : Timer.periodic(_second, (_) => _tick());
  }

  void _tick() {
    final before = leftText;
    _left = _left! - _second;
    _finished += _second;
    if (_left! <= Duration.zero) {
      _ticks?.cancel();
      _ticks = null;
      _left = null;
      _chosen = null;
      _up = true;
      onDone();
      notifyListeners();
    } else if (leftText != before) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticks?.cancel();
    super.dispose();
  }
}

/// Карточка «Таймер»: сколько читать и какая музыка звучит.
class TimerCard extends StatelessWidget {
  const TimerCard({super.key, required this.timer, required this.narration});

  final ReadingTimer timer;
  final NarrationController narration;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([timer, narration]),
    builder: (context, _) {
      final c = Shade.of(context);
      final on = narration.readingMusicOn;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Segments<Duration?>(
            values: [
              (null, 'Выкл'),
              for (final d in ReadingTimer.choices) (d, '${d.inMinutes} мин'),
            ],
            value: timer.chosen,
            onChanged: (d) => d == null ? timer.stop() : timer.start(d),
          ),
          Text(switch (timer.leftText) {
            null => 'Когда время выйдет, музыка плавно стихнет.',
            final left => 'Осталось $left. В свёрнутом виде таймер ждёт.',
          }, style: TextStyle(fontSize: 13, color: c.textMuted)),
          InkWell(
            onTap: () => narration.setReadingMusic(!on),
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                const Expanded(child: Text('Музыка при чтении', style: TextStyle(fontSize: 15))),
                Switch(
                  value: on,
                  activeThumbColor: c.onAccent,
                  activeTrackColor: c.accent,
                  inactiveThumbColor: c.textMuted,
                  inactiveTrackColor: c.track,
                  onChanged: narration.setReadingMusic,
                ),
              ],
            ),
          ),
          if (on) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final track in [null, ...MusicTrack.picks])
                  _TrackChip(
                    title: track?.title ?? 'По сценам',
                    selected: track == narration.track,
                    onTap: () => narration.setTrack(track),
                  ),
              ],
            ),
            if (narration.musicNote case final note?)
              Text(note, style: TextStyle(fontSize: 13, color: c.textMuted)),
            Row(
              spacing: 10,
              children: [
                Text('Тише', style: TextStyle(fontSize: 12, color: c.textMuted)),
                Expanded(
                  child: ThickSlider(
                    label: 'Громкость музыки',
                    value: narration.mix.musicVolume,
                    onChanged: narration.setMusicVolume,
                  ),
                ),
                Text('Громче', style: TextStyle(fontSize: 12, color: c.textMuted)),
              ],
            ),
          ],
        ],
      );
    },
  );
}

class _TrackChip extends StatelessWidget {
  const _TrackChip({required this.title, required this.selected, required this.onTap});

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Shade.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.accent : c.glassFillStrong,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? c.onAccent : c.text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «Время вышло» внизу страницы: текст остаётся на виду, абзац можно дочитать.
class TimeUpCard extends StatelessWidget {
  const TimeUpCard({super.key, required this.timer});

  final ReadingTimer timer;

  @override
  Widget build(BuildContext context) => ReaderCardPanel(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          'Время вышло: ${timer.finished.inMinutes} мин чтения',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        Row(
          spacing: 10,
          children: [
            Expanded(
              // Цвета от страницы, а не от приложения: страница бывает тёмной в светлом стиле.
              child: FilledButton(
                onPressed: timer.extend,
                style: FilledButton.styleFrom(
                  backgroundColor: Shade.of(context).glassFillStrong,
                  foregroundColor: Shade.of(context).text,
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: const StadiumBorder(),
                ),
                child: FittedBox(
                  child: Text(
                    'Ещё ${ReadingTimer.more.inMinutes} мин',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            Expanded(
              child: AccentButton(label: 'Готово', onPressed: timer.stop),
            ),
          ],
        ),
      ],
    ),
  );
}
