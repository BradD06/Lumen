import 'package:lumen_voice/lumen_voice.dart';
import 'package:test/test.dart';

/// Книга из минутных фраз и сервер, который может спать.
final class Book {
  Book(int minutes) : phrases = List.generate(minutes, (i) => i);

  final List<int> phrases;
  final stored = <String>{};
  final asked = <int>[];
  var place = 0;
  var voice = 'a';
  var awake = true;
  var checks = 0;
  VoiceError? Function(int phrase)? error;

  late final reserve = VoiceReserve(
    ahead: () => [for (final i in phrases.skip(place)) Phrase(this, i, voice)],
    isReady: () async {
      checks++;
      return awake;
    },
    target: const Duration(minutes: 5),
    wakeEvery: const Duration(milliseconds: 10),
    afterPause: const Duration(milliseconds: 60),
  );
}

final class Phrase implements ReservePhrase {
  Phrase(this.book, this.index, this.voice);

  final Book book;
  final int index;
  final String voice;

  @override
  String get key => '$voice$index';

  @override
  double get seconds => 60;

  @override
  Future<bool> has() async => book.stored.contains(key);

  @override
  Future<void> fetch() async {
    book.asked.add(index);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    if (book.error?.call(index) case final error?) throw error;
    book.stored.add(key);
  }
}

Future<void> wait([int ms = 40]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('докладывает запас и останавливается, дальше — по мере чтения', () async {
    final b = Book(20);
    b.reserve.listen(true);
    await wait();
    expect(b.asked, [0, 1, 2, 3, 4]);
    b.place = 1;
    b.reserve.moved();
    await wait();
    expect(b.asked, [0, 1, 2, 3, 4, 5]);
    b.reserve.cancel();
  });

  test('всё впереди уже лежит на устройстве — сервер не трогаем', () async {
    final b = Book(3)..stored.addAll(['a0', 'a1', 'a2']);
    b.reserve.listen(true);
    await wait();
    expect(b.checks, 0);
    expect(b.asked, isEmpty);
    b.reserve.cancel();
  });

  test('сервер спит: его будят проверкой, фразы просят, когда проснулся', () async {
    final b = Book(20)..awake = false;
    b.reserve.listen(true);
    await wait();
    expect(b.checks, greaterThan(1));
    expect(b.asked, isEmpty);
    b.awake = true;
    await wait();
    expect(b.stored, hasLength(5));
    b.reserve.cancel();
  });

  test('пауза: проснувшийся сервер доделывает запас', () async {
    final b = Book(20)..awake = false;
    b.reserve
      ..listen(true)
      ..listen(false);
    await wait(20);
    b.awake = true;
    await wait();
    expect(b.stored, hasLength(5));
    b.reserve.cancel();
  });

  test('пауза, а сервер так и не ответил: вопросы прекращаются', () async {
    final b = Book(20)..awake = false;
    b.reserve
      ..listen(true)
      ..listen(false);
    await wait(120);
    final checks = b.checks;
    b.awake = true;
    await wait(60);
    expect(b.checks, checks);
    expect(b.asked, isEmpty);
    // Снова «Слушать» — снова докладывает.
    b.reserve.listen(true);
    await wait();
    expect(b.stored, hasLength(5));
    b.reserve.cancel();
  });

  test('отмена останавливает сразу', () async {
    final b = Book(20)..awake = false;
    b.reserve.listen(true);
    await wait(15);
    b.reserve.cancel();
    final checks = b.checks;
    b.awake = true;
    await wait();
    expect(b.checks, checks);
    expect(b.asked, isEmpty);
  });

  test('другой голос — запас заново, стёрли озвучку — тоже', () async {
    final b = Book(20);
    b.reserve.listen(true);
    await wait();
    b.voice = 'b';
    b.reserve.moved();
    await wait();
    expect(b.stored, containsAll(['b0', 'b4']));
    b.stored.clear();
    b.reserve
      ..forget()
      ..moved();
    await wait();
    expect(b.stored, hasLength(5));
    b.reserve.cancel();
  });

  test('связь моргнула — пробует снова; одна плохая фраза запас не останавливает', () async {
    final b = Book(20);
    var blinks = 2;
    b.error = (i) {
      if (i == 1) return const VoiceError(VoiceErrorKind.server, status: 500);
      return i == 0 && blinks-- > 0 ? const VoiceError(VoiceErrorKind.noInternet) : null;
    };
    b.reserve.listen(true);
    await wait(80);
    expect(b.stored, {'a0', 'a2', 'a3', 'a4'});
    expect(b.asked.where((i) => i == 1), hasLength(1));
    b.reserve.cancel();
  });

  test('ключ не подошёл: до следующего «Слушать» не просит', () async {
    final b = Book(20)..error = (_) => const VoiceError(VoiceErrorKind.wrongKey, status: 401);
    b.reserve.listen(true);
    await wait();
    final asked = b.asked.length;
    expect(asked, lessThanOrEqualTo(2));
    b.place = 1;
    b.reserve.moved();
    await wait();
    expect(b.asked, hasLength(asked));
    b.reserve.cancel();
  });
}
