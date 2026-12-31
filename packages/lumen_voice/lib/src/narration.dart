import 'package:lumen_core/lumen_core.dart';

import 'catalog.dart';
import 'chapter_title.dart';
import 'language.dart';
import 'phrase_cache.dart';
import 'phrase_queue.dart';
import 'speech_text.dart';
import 'speech_timing.dart';
import 'voice_reserve.dart';
import 'voice_server.dart';

/// Текст для озвучки: глава книги или любой другой текст. Вход — простой текст и места
/// абзацев в нём (как `Chapter.text` и `Chapter.paragraphs`), плюс `id` для места
/// прослушивания. Своей модели книги у озвучки нет.
final class NarrationText {
  NarrationText({
    required this.id,
    required this.text,
    List<TextRange> paragraphs = const [],
    this.title = '',
    this.chapterTitle = '',
    this.bookLanguage,
    this.recording,
  }) : _paragraphs = SpeechBlock.paragraphs(text, paragraphs);

  /// Из готовых абзацев: склеиваются через пустую строку, места считаются сами.
  factory NarrationText.fromParagraphs(String id, List<String> paragraphs) {
    final ranges = <TextRange>[];
    final text = StringBuffer();
    for (final paragraph in paragraphs) {
      if (text.isNotEmpty) text.write('\n\n');
      ranges.add(TextRange(text.length, paragraph.length));
      text.write(paragraph);
    }
    return NarrationText(id: id, text: text.toString(), paragraphs: ranges);
  }

  final String id;
  final String text;
  final List<SpeechBlock> _paragraphs;

  /// Абзацы, а перед ними название главы, если его нет в тексте.
  late final List<SpeechBlock> blocks = ChapterTitle.withTitle(
    _paragraphs,
    chapterTitle,
    language: VoiceLanguages.code(language),
  );

  /// Название книги: сервер показывает его в своём окне и панели («озвучка «…»»).
  final String title;

  /// Название главы: голос читает его перед текстом. Пусто — не читать.
  final String chapterTitle;

  /// Язык всей книги: для главы, по которой самой язык не понять.
  final String? bookLanguage;

  /// Глава уже озвучена на сервере (книга из каталога): диктор играет этот звук, а не
  /// просит фразы заново. `null` — обычная озвучка на лету.
  final Recording? recording;

  /// Предложения с местами в главе: по ним идёт подсветка.
  late final List<SpeechPart> sentences = [
    for (final part in systemParts)
      if (!part.isTitle) part,
  ];

  /// Части для системного голоса: предложения, а перед ними название главы.
  late final List<SpeechPart> systemParts = SpeechText.parts(blocks);

  /// Язык текста («ru», «en»…), `null` — не понять.
  late final String? language = SpeechText.language(
    SpeechText.parts(_paragraphs),
    book: bookLanguage,
  );

  /// Сервер [server] знает этот язык; иначе читает системный голос.
  bool readableBy(VoiceServer server) => VoiceLanguages.supports(language, server.languages);

  /// Части для голоса сервера: всегда целые абзацы, ради цельной интонации (Брэд, 17.12.2026:
  /// сначала качество, скорость потом). Чтение с середины абзаца начинается с нужного слова
  /// внутри его звука. Части те же при любом месте старта, поэтому готовый звук из кеша
  /// подходит при любом переходе. `offset` оставлен для разгона (`SpeechText.ramped`).
  List<SpeechPart> serverParts(int offset) =>
      recording?.parts ?? SpeechText.parts(blocks, groupLength: SpeechText.paragraphLength);

  /// Доля прочитанного 0…1 по месту в тексте.
  double progressAt(int offset) {
    if (text.isEmpty) return 0;
    return (offset / text.length).clamp(0.0, 1.0);
  }
}

/// Звучащая часть: её слова со временем и местами в главе. По секунде звука говорит,
/// какое слово и какое предложение подсветить.
final class SpokenPart {
  SpokenPart(this.part, List<SpeechWord>? words, {double? duration})
    : words = words ?? SpeechTiming.estimated(part.spoken, duration ?? _guess(part)),
      places = SpeechTiming.places(part);

  final SpeechPart part;
  final List<SpeechWord> words;
  final List<SpeechWordPlace> places;

  /// Слово в главе, которое звучит на секунде `seconds` фразы (с опережением
  /// `SpeechTiming.wordLead`, иначе подсветка отстаёт от голоса).
  TextRange? wordAt(double seconds) {
    final index = SpeechTiming.indexAt(seconds + SpeechTiming.wordLead, words);
    if (index == null) return null;
    return SpeechTiming.chapterRange(words[index].range, places);
  }

  /// Предложение под звучащим словом (часть может быть целым абзацем).
  TextRange sentenceAt(double seconds, List<SpeechPart> sentences) {
    final word = wordAt(seconds);
    return SpeechText.sentenceAt(word?.start ?? part.start, part, sentences);
  }

  /// Место для сохранения: начало звучащего слова, а нет — начало части.
  int placeAt(double seconds) => wordAt(seconds)?.start ?? part.start;

  static double _guess(SpeechPart part) => SpeechText.estimatedSeconds([part]);
}

/// Место прослушивания. Синхронизация оставляет запись с более поздним временем, поэтому
/// место, на котором текст открыли, заново не пишется: иначе устройство, которое лишь
/// открыло книгу, затёрло бы место, где остановились на другом.
final class PlaceKeeper {
  PlaceKeeper({required this.id, required int openedAt}) : _last = openedAt;

  final String id;
  int _last;

  /// Что записать для места `offset`; `null` — писать нечего, место не сдвинулось.
  int? toSave(int offset) {
    if (offset == _last) return null;
    _last = offset;
    return offset;
  }

  /// Место пришло с другого устройства: оно новое «старое», писать его обратно не нужно.
  void followed(int offset) => _last = offset;
}

/// Фраза голосом сервера: из кеша, а нет — с сервера. [book] — книга, чьи герои диктор играет
/// по-разному, [cast] — версия этого (`BookCast.version`). Очередь диктора и запас впереди
/// (`VoiceReserve`) просят фразы одинаково, поэтому готовое в запасе подходит диктору.
final class ServerPhrase implements ReservePhrase {
  ServerPhrase(
    this.part, {
    required this.server,
    required this.cache,
    required this.voice,
    required this.language,
    this.book,
    this.cast = '',
    this.title,
  });

  final SpeechPart part;
  final VoiceServer server;
  final PhraseCache cache;
  final String voice;
  final String? language;
  final String? book;
  final String cast;
  final String? title;

  @override
  late final String key = server.cacheKey(
    part.spoken,
    voice: voice,
    language: language,
    book: book,
    cast: cast,
  );

  @override
  double get seconds => SpeechText.estimatedSeconds([part]);

  @override
  Future<bool> has() => cache.has(key, book: book);

  @override
  Future<void> fetch() => audio();

  Future<PhraseAudio> audio() => cache.audio(
    key,
    part.spoken,
    () => server.speak(part.spoken, voice: voice, language: language, book: book, title: title),
    book: book,
  );
}

/// Очередь для голоса сервера ([ServerPhrase]).
PhraseQueue serverPhraseQueue({
  required VoiceServer server,
  required PhraseCache cache,
  required String Function() voice,
  required String? language,
  String? Function()? book,
  String Function()? cast,
  String? Function()? title,
  void Function(Object error)? onWaiting,
  void Function(bool loading)? onLoading,
}) => PhraseQueue(
  load: (part) => ServerPhrase(
    part,
    server: server,
    cache: cache,
    voice: voice(),
    language: language,
    book: book?.call(),
    cast: cast?.call() ?? '',
    title: title?.call(),
  ).audio(),
  onWaiting: onWaiting,
  onLoading: onLoading,
);
