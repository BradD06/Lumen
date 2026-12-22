import 'dart:async';

import 'narrator.dart';

/// Конец таймера сна: диктор дочитывает фразу, дальше звук за [duration] плавно стихает,
/// и только потом пауза. Резкий обрыв на полуслове будил слушателя (Брэд, 21.12.2026).
final class SleepFade {
  SleepFade({
    required this.state,
    required this.onLevel,
    required this.onDone,
    this.duration = const Duration(seconds: 12),
  });

  /// Состояние диктора сейчас.
  final NarratorState Function() state;

  /// Сменилась громкость [level] или затухание началось или отменено.
  final void Function() onLevel;

  /// Стихло, пора на паузу. `from` — место, с которого звук начал стихать: дальше слушатель
  /// уже мог не расслышать, поэтому продолжать стоит отсюда.
  final void Function(int? from) onDone;
  final Duration duration;

  static const _tick = Duration(milliseconds: 100);

  var _on = false;
  var _due = false;
  Timer? _timer;
  int? _from;
  Object? _sentence;

  /// Дочитывает фразу или уже стихает.
  bool get isOn => _on;

  int? get from => _from;

  /// Во сколько раз тише голос и музыка: 1 — как обычно.
  double get level => _level;
  var _level = 1.0;

  /// Таймер сработал. Повторный вызов начинает заново с полной громкости: слушатель
  /// перемотал книгу, пока она стихала.
  void start() {
    if (!state().playing) return cancel();
    _reset();
    _on = true;
    _sentence = state().sentence;
    onLevel();
    update();
  }

  /// Диктор изменился: началась следующая фраза, пропал звук.
  void update() {
    if (!_on) return;
    final s = state();
    if (!s.playing) {
      // Остановился сам: звонок, ошибка сервера. Конец главы плеер обработает раньше.
      scheduleMicrotask(() {
        if (_on && !state().playing) cancel();
      });
      return;
    }
    final next = s.sentence != _sentence;
    if (next) _from ??= s.sentence?.start;
    // Голос ждёт сервер: дочитывать нечего.
    if (_timer == null && !_due && (next || s.loading)) {
      _timer = Timer.periodic(_tick, (timer) => _fade(_tick * timer.tick));
    }
    if (_due && !s.sounding) _finish();
  }

  void _fade(Duration passed) {
    final left = 1 - passed.inMilliseconds / duration.inMilliseconds;
    // Квадрат: на слух громкость убывает ровнее, чем по прямой.
    _level = left <= 0 ? 0 : left * left;
    onLevel();
    if (left > 0) return;
    _timer?.cancel();
    _timer = null;
    _due = true;
    // Системный голос меняет громкость только со следующей фразы, поэтому и встаёт
    // на её границе, а не посреди слова.
    final s = state();
    if (s.engine == VoiceEngine.server || !s.sounding) _finish();
  }

  void _finish() {
    final from = _from;
    // Громкость возвращаем после паузы, чтобы голос не вскрикнул напоследок.
    _timer?.cancel();
    _on = false;
    onDone(from);
    _reset();
    onLevel();
  }

  /// Не засыпать: громкость снова обычная.
  void cancel() {
    if (!_on) return;
    _reset();
    onLevel();
  }

  void _reset() {
    _timer?.cancel();
    _timer = null;
    _on = false;
    _due = false;
    _from = null;
    _level = 1;
  }

  void dispose() => _reset();
}
