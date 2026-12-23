/// Герои книги: сервер голоса знакомится с ними по тексту книги (как книга описывает их вид
/// и голос), и диктор учится их играть: тот же голос, но дракон ниже и грознее, жрица мягче
/// (Брэд, 18.12.2026: не отдельные голоса, а интонация). Слова автора — обычным голосом
/// диктора. Сервер: `/v1/books/<книга>/cast`.
library;

import 'dart:async';

import 'voice_error.dart';
import 'voice_server.dart';

/// Где сейчас знакомство с героями.
enum CastState {
  /// Сервер читает книгу и ищет героев.
  reading,

  /// Герои найдены, диктор учится их играть.
  voicing,

  /// Всё готово.
  ready,

  /// Сервер перезапускали посреди чтения: нужно прислать текст ещё раз.
  needText,

  /// Не получилось, причина в [BookCast.error].
  failed;

  static CastState parse(Object? value) => switch (value) {
    'voicing' => voicing,
    'ready' => ready,
    'need_text' => needText,
    'failed' => failed,
    _ => reading,
  };

  /// Сервер ещё работает: стоит спросить снова.
  bool get busy => this == reading || this == voicing;
}

/// Один герой книги.
final class CastCharacter {
  const CastCharacter({
    required this.id,
    required this.name,
    this.kind = '',
    this.gender = '',
    this.look = '',
    this.voice = '',
    this.quote = '',
    this.lines = 0,
    this.voiced = false,
  });

  final String id;
  final String name;

  /// Кто он: «дракон», «эльфийка-жрица».
  final String kind;

  /// `male`, `female` или `unknown`.
  final String gender;

  /// Внешность по книге.
  final String look;

  /// Как диктор его играет: что сказано в книге о голосе, а нет — как звучит такой герой.
  final String voice;

  /// Цитата из книги о его голосе или виде.
  final String quote;

  /// Сколько его реплик нашлось.
  final int lines;

  /// Диктор уже умеет его играть.
  final bool voiced;

  static CastCharacter? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! String || name is! String || id.isEmpty || name.trim().isEmpty) return null;
    String text(String key) => json[key] is String ? (json[key] as String).trim() : '';
    return CastCharacter(
      id: id,
      name: name.trim(),
      kind: text('kind'),
      gender: text('gender'),
      look: text('look'),
      voice: text('voice'),
      quote: text('quote'),
      lines: json['lines'] is int ? json['lines'] as int : 0,
      voiced: json['voiced'] == true,
    );
  }

  /// Подпись под именем: «дракон · низкий, глубокий».
  String get about => [
    if (kind.isNotEmpty && kind.toLowerCase() != name.toLowerCase()) kind,
    if (voice.isNotEmpty) voice,
  ].join(' · ');
}

/// Что сервер знает о героях книги.
final class BookCast {
  const BookCast({
    required this.book,
    required this.state,
    this.step = '',
    this.progress = 0,
    this.error,
    this.version = '',
    this.enabled = true,
    this.characters = const [],
  });

  /// Вместо [version], когда всю книгу читает один голос, без героев ([VoiceServer.cacheKey]).
  static const oneVoice = 'one';

  final String book;
  final CastState state;

  /// Что сервер делает сейчас, по-русски: «Диктор учится играть: Аргос (1 из 5)».
  final String step;
  final double progress;
  final String? error;

  /// Меняется, когда диктор научился играть ещё одного героя: фразы дальше озвучиваются заново.
  final String version;

  /// Героев играть включено на сервере.
  final bool enabled;
  final List<CastCharacter> characters;

  static BookCast? fromJson(Object? json) {
    if (json is! Map || json['book'] is! String) return null;
    final list = json['characters'];
    return BookCast(
      book: json['book'] as String,
      state: CastState.parse(json['state']),
      step: json['step'] is String ? json['step'] as String : '',
      progress: json['progress'] is num ? (json['progress'] as num).toDouble().clamp(0, 1) : 0,
      error: json['error'] is String ? json['error'] as String : null,
      version: json['version'] is String ? json['version'] as String : '',
      enabled: json['enabled'] != false,
      characters: [
        if (list is List)
          for (final item in list) ?CastCharacter.fromJson(item),
      ],
    );
  }

  int get voiced => characters.where((c) => c.voiced).length;
}

/// Знакомит сервер с героями одной книги (для диктора [voice]) и следит, как идут дела. Текст книги уходит на
/// сервер один раз (или ещё раз, если сервер его потерял); пока сервер работает, состояние
/// спрашивается каждые [every]. [onChange] — новое состояние (новый голос героя, готово).
/// Сервер не ответил — [onError]; после [maxErrors] неудач подряд (или ошибки, которая сама
/// не пройдёт) вопросы прекращаются: иначе они без конца будили бы арендованную видеокарту.
final class CastWatch {
  CastWatch({
    required this.server,
    required this.book,
    required this.title,
    required this.chapters,
    this.author,
    required this.onChange,
    this.onError,
    this.retryFailed = true,
    this.voice,
    this.every = const Duration(seconds: 20),
  });

  final VoiceServer server;
  final String book;
  final String title;

  /// Автор книги: по названию и автору сервер ищет ударения в именах героев.
  final String? author;

  /// Диктор, которым слушают книгу.
  final String? voice;

  /// Текст глав по порядку; спрашивается, только когда его надо отправить.
  final List<String> Function() chapters;
  final void Function(BookCast cast) onChange;

  /// Сервер не ответил; `last` — больше не спрашиваем.
  final void Function(VoiceError error, {required bool last})? onError;

  /// Прошлая попытка не вышла: попробовать ещё раз. `false` — уже пробовали, хватит.
  final bool retryFailed;
  final Duration every;

  /// Сколько неудач подряд терпим: с паузой в шесть [every] это около десяти минут,
  /// удалённый сервер успевает проснуться.
  static const maxErrors = 5;

  BookCast? _cast;
  var _errors = 0;
  Timer? _timer;
  bool _stopped = false;
  bool _sent = false;

  BookCast? get cast => _cast;

  /// Начать: узнать, знаком ли сервер с книгой, а нет — отправить её текст.
  Future<void> start() => _check();

  void stop() {
    _stopped = true;
    _timer?.cancel();
  }

  Future<void> _check() async {
    if (_stopped) return;
    BookCast? cast;
    try {
      cast = await server.bookCast(book, voice: voice);
      if (_stopped) return;
      final resend = cast == null || cast.state == CastState.needText;
      final again = cast?.state == CastState.failed && !_sent && retryFailed;
      if (resend || again) {
        _sent = true;
        cast = await server.startCast(
          book,
          title: title,
          author: author,
          chapters: chapters(),
          voice: voice,
          again: again,
        );
      }
      _errors = 0;
    } on VoiceError catch (error) {
      if (_stopped) return;
      // Старый сервер без героев (404 на отправку) или нет связи: читает просто диктор.
      cast = null;
      final last = !error.isTemporary || ++_errors >= maxErrors;
      if (last) stop();
      onError?.call(error, last: last);
    }
    if (_stopped) return;
    if (cast != null) {
      final changed =
          _cast == null ||
          cast.version != _cast!.version ||
          cast.state != _cast!.state ||
          cast.step != _cast!.step ||
          cast.characters.length != _cast!.characters.length;
      _cast = cast;
      if (changed) onChange(cast);
      if (!cast.state.busy && cast.state != CastState.needText) return;
    }
    _timer?.cancel();
    _timer = Timer(cast == null ? every * 6 : every, _check);
  }
}
