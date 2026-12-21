import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:test/test.dart';

void main() {
  late NarratorState state;
  late List<double> levels;
  late List<int?> done;
  late SleepFade fade;

  setUp(() {
    state = const NarratorState(
      playing: true,
      sounding: true,
      engine: VoiceEngine.server,
      sentence: TextRange(0, 10),
    );
    levels = [];
    done = [];
    fade = SleepFade(
      state: () => state,
      onLevel: () => levels.add(fade.level),
      onDone: done.add,
      duration: const Duration(milliseconds: 400),
    );
  });
  tearDown(() => fade.dispose());

  void change(NarratorState next) {
    state = next;
    fade.update();
  }

  test('голос сервера: стихает со следующей фразы и встаёт в тишине', () async {
    fade.start();
    // Пауза между частями — ещё не новая фраза.
    change(state.copyWith(sounding: false));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(fade.level, 1);
    change(state.copyWith(sounding: true, sentence: const TextRange(11, 9)));
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(done, [11]);
    expect(fade.isOn, isFalse);
    final falling = levels.sublist(1, levels.length - 1);
    expect(falling, orderedEquals([...falling]..sort((a, b) => b.compareTo(a))));
    expect(falling.last, 0);
    expect(levels.last, 1);
  });

  test('голос ждёт сервер — стихает сразу', () async {
    state = state.copyWith(sounding: false, loading: true);
    fade.start();
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(done, [null]);
  });

  test('на паузе таймер ничего не делает; звонок отменяет затухание', () async {
    state = state.copyWith(playing: false);
    fade.start();
    expect(fade.isOn, isFalse);
    state = state.copyWith(playing: true);
    fade.start();
    expect(fade.isOn, isTrue);
    change(state.copyWith(playing: false));
    await Future<void>.delayed(Duration.zero);
    expect(fade.isOn, isFalse);
    expect(done, isEmpty);
  });
}
