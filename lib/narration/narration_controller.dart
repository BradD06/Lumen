import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_sync/lumen_sync.dart' show VoiceCloud, VoicedChapter, VoicedPart;
import 'package:lumen_voice/lumen_voice.dart';

import '../figures/book_figures.dart';
import '../library/chapter_content.dart';
import '../sync/sync_controller.dart' show SyncController;
import 'audio_outputs.dart';
import 'book_voicing.dart';
import '../catalog/catalog_shelf.dart';
import 'cloud_voice.dart';
import 'media_session.dart';
import 'book_cues.dart';
import 'book_marking.dart';
import 'music.dart';
import 'prefs.dart';
import 'ready_notice.dart';

/// Как готовится книга: какая часть сделана (0…1) и что делается сейчас.
typedef Preparation = ({double share, String step});

/// Озвучка книги на всё приложение: одна книга играет, пока ходишь по разделам
/// (мини-плеер над островом), в фоне и с экрана блокировки.
///
/// Диктор (`Narrator`) читает главу; здесь — какая книга и глава, голос и сервер,
/// скорость, таймер сна, фоновая музыка с приглушением под голосом, место прослушивания
/// и экран блокировки.
class NarrationController extends ChangeNotifier implements MediaCommands {
  NarrationController({
    required PhrasePlayer player,
    required SystemSpeech speech,
    this.music,
    this.silence,
    SecretStore? secrets,
    Prefs? prefs,
    this.cacheFolder,
    this.voicingFile,
    this.cloudVoiceFile,
    this.onVoicing,
    this.keepAwake = false,
    this.heroVoices = false,
    this.asksConsent = false,
  }) : _settings = VoiceServerSettings(secrets ?? MemorySecretStore()),
       _prefs = prefs ?? MemoryPrefs(),
       _voiceOutputs = [player, speech].whereType<VoiceVolume>().toList(),
       narrator = Narrator(player: player, speech: speech) {
    // Сначала все поля, потом подписка на диктора: его первое же изменение (скорость)
    // читает музыку и тишину. Наоборот на iPhone падало, и звук не включался.
    _speed = _prefs.getDouble(_speedKey) ?? 1;
    _voiceId = _prefs.getString(_voiceKey);
    _voiceName = _prefs.getString(_voiceNameKey);
    _mix = AudioMix(
      musicOn: _prefs.getBool(_musicKey) ?? false,
      musicVolume: _prefs.getDouble(_musicVolumeKey) ?? 0.3,
    );
    _track = _savedTrack;
    _readingMusicOn = _prefs.getBool(_readingMusicKey) ?? false;
    _voiceVolume = _prefs.getDouble(_voiceVolumeKey) ?? 1;
    for (final output in _voiceOutputs) {
      unawaited(output.setVolume(_voiceVolume));
    }
    _sleepFade = SleepFade(
      state: () => narrator.state,
      onLevel: _applySleepLevel,
      onDone: _fellAsleep,
    );
    sleep = SleepTimer(onFire: _sleepFade.start, onChange: notifyListeners);
    narrator
      ..setSpeed(_speed)
      ..addListener(_changed)
      ..onFinished = _chapterFinished;
  }

  /// Без звука (тесты): голос «читает», пока его не остановят.
  factory NarrationController.silent({String? startupError}) =>
      NarrationController(player: _SilentPlayer(), speech: _SilentSpeech())
        ..startupError = startupError;

  /// Готовые книги сервера.
  late final catalog = CatalogShelf(
    server: () => _server,
    folder: cacheFolder,
    cache: () => _cache,
  );

  /// Фигурки за прочитанные книги.
  late final figures = BookFigures(
    prefs: _prefs,
    server: () => _server,
    folder: cacheFolder,
    hold: () => SyncController.firstSyncAhead(_prefs),
    onGiven: (given) {
      if (_onScreen) return;
      for (final (figure, book) in given) {
        unawaited(ReadyNotice.figureGiven(figure.name, book.title));
      }
    },
  );

  /// Озвученные главы на всех устройствах: отправка в облако и загрузка оттуда.
  late final cloudVoice = CloudVoice(
    cache: _openCache,
    describe: _describeVoiced,
    progress: (book) async => await _store?.progress(book) ?? ReadingProgress.empty,
    busy: (book, chapter) => _book?.id == book && _chapter == chapter,
    prefs: _prefs,
    file: cloudVoiceFile,
    onChapter: (book, chapter) {
      // Голос ждал сервер, а глава пришла с другого устройства: можно начинать.
      if (_book?.id == book && _chapter == chapter && !state.sounding) _refreshRecording();
    },
    onActive: (active) => _tellActive(cloud: active),
  );

  var _voicingActive = false;
  var _cloudActive = false;
  var _cuesActive = false;

  void _tellActive({bool? voicing, bool? cloud, bool? cues}) {
    _cuesActive = cues ?? _cuesActive;
    _voicingActive = voicing ?? _voicingActive;
    _cloudActive = cloud ?? _cloudActive;
    onVoicing?.call(_voicingActive || _cloudActive || _cuesActive);
  }

  /// Из каких фраз состоит глава, озвученная заранее.
  Future<VoicedChapter?> _describeVoiced(VoiceToSend ask) async {
    final book = await _store?.book(ask.book);
    final link = await _linkOf(ask.host);
    if (book == null || link == null || ask.chapter >= book.chapters.length) return null;
    final chapter = book.chapters[ask.chapter];
    final (text, parts) = _chapterParts[chapter] ??= _split(book, chapter);
    // Только ради имён фраз: к серверу здесь не обращаются.
    final server = VoiceServer(link);
    final list = [
      for (final part in parts)
        if (part.spoken.trim().isNotEmpty)
          VoicedPart(
            start: part.start,
            length: part.length,
            spoken: part.spoken,
            key: _partKey(server, part, text, voice: ask.voice, book: book.id),
          ),
    ];
    server.close();
    // Глава озвучена до того, как голос стал читать названия: сохраняется без него.
    final cache = await _openCache();
    for (final (i, part)
        in parts.where((p) => p.spoken.trim().isNotEmpty).indexed.toList().reversed) {
      if (part.isHeading && cache != null && !await cache.has(list[i].key, book: book.id)) {
        list.removeAt(i);
      }
    }
    if (list.isEmpty) return null;
    return VoicedChapter(
      book: book.id,
      index: ask.chapter,
      voice: ask.voice,
      voiceName: ask.voiceName,
      text: VoicedChapter.fingerprint(chapter.text),
      parts: list,
    );
  }

  /// Просьбы «озвучить заранее» уходят и в облако: каждая глава — когда озвучится.
  void _offerVoiced() {
    for (final job in voicing.jobs) {
      unawaited(
        cloudVoice.offerJob(
          job.id,
          job.bookId,
          job.chapters,
          voice: job.voice,
          voiceName: job.voiceName,
          host: job.host,
        ),
      );
    }
    final done = voicing.jobs.where((j) => j.state == VoicingState.done).length;
    if (done > _voicedJobs) unawaited(cloudVoice.kick());
    _voicedJobs = done;
  }

  var _voicedJobs = 0;

  /// Сохранить в облако главы, которые уже озвучены на этом устройстве нынешним голосом.
  void saveToCloud(Book book, List<int> chapters) {
    final link = _link;
    final voice = _voiceId;
    if (link == null || voice == null) return;
    cloudVoice.offer(book.id, chapters, voice: voice, voiceName: voiceName, host: hostOf(link));
  }

  /// Глава из облака подходит нынешнему выбору: тот же голос или голос, которого здесь нет
  /// (другой сервер, сервера нет совсем). [mark] — `VoiceCloud.voiceMark`.
  bool playsCloudVoice(String mark) =>
      !_systemOnly &&
      (_voiceId == null ||
          VoiceCloud.voiceMark(_voiceId!) == mark ||
          !_voices.any((v) => VoiceCloud.voiceMark(v.id) == mark));

  /// Скачать озвучку книги, сделанную на другом устройстве, и слушать её тем же голосом;
  /// с [chapter] — только эту главу.
  void downloadVoiced(String book, {int? chapter}) {
    final marks = {for (final c in cloudVoice.missing(book)) c.voice};
    if (_systemOnly) useLumenVoice();
    if (marks.isNotEmpty && !marks.any(playsCloudVoice)) {
      final voice = _voices.where((v) => marks.contains(VoiceCloud.voiceMark(v.id))).firstOrNull;
      if (voice != null) chooseVoice(voice);
    }
    cloudVoice.download(book, chapter: chapter);
  }

  /// Записанный звук главы: книга из каталога или глава, скачанная с другого устройства.
  Recording? _recording(Book book, int index) =>
      catalog.recording(book, index) ?? _voicedRecording(book, index);

  Recording? _voicedRecording(Book book, int index) {
    final voiced = cloudVoice.chapterOf(book.id, index);
    if (voiced == null || !playsCloudVoice(VoiceCloud.voiceMark(voiced.voice))) return null;
    final chapter = book.chapters[index];
    final print = _fingerprints[chapter] ??= VoicedChapter.fingerprint(chapter.text);
    if (print != voiced.text) return null;
    // Название главы и первый абзац начинаются в одном месте.
    final keys = {for (final p in voiced.parts) (p.start, p.length): p.key};
    return Recording(
      parts: [
        for (final p in voiced.parts)
          SpeechPart(spoken: p.spoken, start: p.start, length: p.length, isHeading: p.length == 0),
      ],
      load: (part) async {
        final cache = await _openCache();
        final audio = await cache?.read(
          keys[(part.start, part.length)]!,
          part.spoken,
          book: book.id,
        );
        if (audio != null) return audio;
        // Звук пропал с диска: дальше эту главу читает сервер.
        cloudVoice.lost(book.id, index);
        scheduleMicrotask(_refreshRecording);
        throw const VoiceError(VoiceErrorKind.noSound);
      },
    );
  }

  static final _fingerprints = Expando<String>();

  /// Глава скачалась, стёрлась или сменили голос: читать её записью или сервером.
  void _refreshRecording() {
    final book = _book;
    final text = _text;
    if (_closed || book == null || text == null) return;
    if ((_recording(book, _chapter) == null) == (text.recording == null)) return;
    final playing = state.playing;
    final at = state.offset;
    _saveNow();
    _text = null;
    open(book, _chapter, offset: at);
    if (playing) play();
  }

  /// Главы, которые попросили озвучить заранее.
  late final voicing = BookVoicing(
    linkOf: _linkOf,
    cache: _openCache,
    phrases: (job, server) async {
      final book = await _store?.book(job.bookId);
      return book == null
          ? null
          : voicingText(book, job.chapters, server: server, voice: job.voice);
    },
    file: voicingFile,
    listening: (bookId) => _book?.id == bookId && state.playing,
    starving: () => state.playing && (state.loading || state.waiting != null),
    onActive: (active) => _tellActive(voicing: active),
  )..addListener(_offerVoiced);

  /// Сервер с адресом [host]: нынешний, из списка или голос Lumen.
  Future<ServerLink?> _linkOf(String host) async => [
    ?_link,
    ?_builtIn,
    for (final saved in _saved) saved.link,
  ].where((link) => hostOf(link) == host).firstOrNull;

  Future<PhraseCache?> _openCache() async {
    final folder = cacheFolder;
    if (folder == null) return _cache;
    final dir = await folder;
    return _cache ??= PhraseCache(dir);
  }

  /// Фразы глав [chapters] с теми же именами, под которыми их ищет диктор.
  Future<VoicingText> voicingText(
    Book book,
    List<int> chapters, {
    required VoiceServer server,
    required String voice,
    bool titles = true,
  }) async {
    final result = <OrderChapter>[];
    String? language;
    for (final i in chapters) {
      if (i < 0 || i >= book.chapters.length) continue;
      final chapter = book.chapters[i];
      // Книга делится на фразы долго: экран между главами не замирает.
      await Future<void>.delayed(Duration.zero);
      final (text, parts) = _chapterParts[chapter] ??= _split(book, chapter);
      if (!text.readableBy(server)) continue;
      language ??= text.language;
      result.add((
        index: i,
        title: chapter.title,
        parts: {
          for (final part in parts)
            if (part.spoken.trim().isNotEmpty && (titles || !part.isHeading))
              _partKey(server, part, text, voice: voice, book: book.id): part.spoken,
        },
      ));
    }
    return (author: book.author, language: language, chapters: result);
  }

  /// Имя части в кеше: под ним её ищет диктор.
  String _partKey(
    VoiceServer server,
    SpeechPart part,
    NarrationText text, {
    required String voice,
    required String book,
  }) => server.cacheKey(
    part.spoken,
    voice: voice,
    language: text.language,
    book: book,
    cast: heroVoices ? _castDone(book)?.$2 ?? '' : BookCast.oneVoice,
  );

  /// Главы книги для экрана «Озвучить заранее»: сколько звучат и сколько частей уже на
  /// устройстве нынешним голосом. Глав, которые голос сервера не прочтёт, здесь нет.
  Future<List<({int index, String title, double seconds, int parts, int have})>> voicingRows(
    Book book,
  ) async {
    final server = _server;
    final voice = _voiceId;
    final cache = await _openCache();
    if (server == null || voice == null || cache == null || _systemOnly) return const [];
    final all = await voicingText(
      book,
      [for (var i = 0; i < book.chapters.length; i++) i],
      server: server,
      voice: voice,
      // Главы, озвученные раньше без названия, остаются готовыми.
      titles: false,
    );
    final have = await cache.keys(book.id);
    return [
      for (final chapter in all.chapters)
        if (chapter.parts.isNotEmpty)
          (
            index: chapter.index,
            title: chapter.title,
            seconds: SpeechText.estimatedSeconds(_chapterParts[book.chapters[chapter.index]]!.$2),
            parts: chapter.parts.length,
            have: chapter.parts.keys.where(have.contains).length,
          ),
    ];
  }

  /// Почему книгу нельзя озвучить заранее; `null` — можно.
  String? get voicingProblem {
    if (_systemOnly) return 'Сейчас выбран системный голос. Выберите голос Lumen.';
    if (_server != null && _voiceId != null && cacheFolder != null) return null;
    return awaitingVoice == null ? 'Нет сервера голоса.' : 'Голос Lumen ещё не ответил.';
  }

  /// Озвучить главы заранее нынешним диктором. Согласие на отправку текста уже спросили.
  Future<void> voiceAhead(Book book, List<int> chapters, {bool whole = false}) async {
    final link = _link;
    final voice = _voiceId;
    if (link == null || voice == null || voicingProblem != null) return;
    await voicing.ask(book, chapters, voice: voice, voiceName: voiceName, link: link, whole: whole);
  }

  /// Запас озвучки впереди: «Слушать» звучит сразу, пока сервер просыпается.
  late final _reserve = VoiceReserve(
    ahead: _ahead,
    isReady: () async => await _server?.isReady() ?? false,
  );

  /// Предложение, на котором запас проверяли последний раз.
  Object? _reservedAt;

  /// Главы, уже поделённые на части для голоса сервера.
  final _chapterParts = Expando<(NarrationText, List<SpeechPart>)>();

  /// Фразы от нынешнего места до конца книги тем же голосом, каким читает диктор.
  Iterable<ReservePhrase> _ahead() sync* {
    final book = _book;
    final voice = _serverVoice;
    // Пока диктор учится играть героев, каждая фраза ещё сменит озвучку.
    if (book == null || voice == null || _holds(book.id)) return;
    // Книга из каталога уже озвучена: её звук скачивается, а не готовится заново.
    if (book.catalog != null) return;
    var from = state.offset;
    for (final (i, chapter) in book.chapters.indexed.skip(_chapter)) {
      // Глава скачана с другого устройства: озвучивать её незачем.
      if (_voicedRecording(book, i) != null) {
        from = 0;
        continue;
      }
      final (text, parts) = _chapterParts[chapter] ??= _split(book, chapter);
      // Эту главу прочтёт системный голос.
      if (!text.readableBy(voice.server)) return;
      for (final part in parts) {
        // Название главы нужно, только если она ещё не начата.
        if (part.isTitle ? from > 0 : part.end <= from) continue;
        yield ServerPhrase(
          part,
          server: voice.server,
          cache: voice.cache,
          voice: voice.voice,
          language: text.language,
          book: voice.book,
          cast: voice.cast,
          title: text.title,
        );
      }
      from = 0;
    }
  }

  static (NarrationText, List<SpeechPart>) _split(Book book, Chapter chapter) {
    final text = _narrationText(book, chapter);
    return (text, text.serverParts(0));
  }

  static NarrationText _narrationText(Book book, Chapter chapter, {Recording? recording}) =>
      NarrationText(
        id: chapter.id,
        text: chapter.text,
        paragraphs: chapter.paragraphs,
        title: book.title,
        chapterTitle: _titleToRead(book, chapter),
        bookLanguage: _language(book),
        recording: recording,
      );

  /// Название главы для голоса. Имена, которые приложение придумало само («Начало»,
  /// «Страницы 1–20», «Часть 3» у текста без глав), не читаются.
  static String _titleToRead(Book book, Chapter chapter) {
    final title = chapter.title.trim();
    if (RegExp(r'^Страниц[аы] \d').hasMatch(title)) return '';
    if (title == 'Начало' && identical(chapter, book.chapters.first)) return '';
    final parts = _onlyParts[book] ??=
        book.chapters.length > 1 &&
        book.chapters.indexed.every((c) => c.$2.title == 'Часть ${c.$1 + 1}');
    return parts ? '' : title;
  }

  static final _onlyParts = Expando<bool>();

  static final _languages = Expando<String>();

  /// Язык книги по её тексту: от него зависит, каким голосом сервер её читает. Записанный
  /// у книги — только если по тексту не понять.
  static String _language(Book book) => _languages[book] ??= () {
    final sample = StringBuffer();
    for (final chapter in book.chapters) {
      final text = chapter.text;
      if (text.trim().length < 200) continue; // титул, посвящение
      sample.writeln(text.length > 2000 ? text.substring(0, 2000) : text);
      if (sample.length > 6000) break;
    }
    return detectLanguage(sample.toString(), book: book.language) ?? book.language;
  }();

  /// Звук не запустился на этом устройстве: почему (показывается во вкладке «Голоса»).
  String? startupError;

  static const _speedKey = 'narration.speed';
  static const _voiceKey = 'narration.voice';
  static const _voiceNameKey = 'narration.voiceName';
  static const _musicKey = 'narration.music';
  static const _musicVolumeKey = 'narration.musicVolume';
  static const _trackKey = 'narration.musicTrack';
  static const _readingMusicKey = 'reader.music';
  static const _voiceVolumeKey = 'narration.voiceVolume';
  static const _systemKey = 'narration.systemVoice';
  static const _favoritesKey = 'voices.favorites';
  static const _recentsKey = 'voices.recents';
  static const _consentKey = 'voice.textConsent';

  /// Спросить согласие, прежде чем текст книги впервые уйдёт серверу голоса (правило App
  /// Store 5.1.2). Без вопроса — только тесты.
  final bool asksConsent;

  /// Нужен вопрос о тексте книги: окно приложения показывает его и отвечает
  /// [allowServerText] или [declineServerText].
  final consentAsked = ValueNotifier<int>(0);

  bool get needsConsent =>
      asksConsent &&
      !_systemOnly &&
      // Голос Lumen ещё не ответил, но книгу прочтёт он: спросить сразу, а не посреди ожидания.
      (_server != null || awaitingVoice != null) &&
      !(_prefs.getBool(_consentKey) ?? false);

  /// Можно отправлять текст книг серверу: чтение начинается.
  void allowServerText({bool andPlay = true}) {
    _prefs.setBool(_consentKey, true);
    _applyServer();
    resumePreparing();
    if (andPlay) play();
  }

  /// Текст с устройства не уходит: читает системный голос.
  void declineServerText() {
    useSystemVoice();
    play();
  }

  final Narrator narrator;
  final VoiceServerSettings _settings;
  final Prefs _prefs;

  /// Обычные настройки приложения: читалка хранит в них свой вид.
  Prefs get prefs => _prefs;
  final LoopSound? music;
  final LoopSound? silence;

  /// Папка кеша фраз; `null` — голос сервера без кеша на диске не включается.
  final Future<Directory>? cacheFolder;

  /// Где записано, какие главы попросили озвучить заранее; `null` — только в памяти (тесты).
  final Future<File>? voicingFile;

  /// Где записано, какие главы скачаны с других устройств и что ждёт отправки.
  final Future<File>? cloudVoiceFile;

  /// Появилось или кончилось то, что надо доделывать, пока приложение закрыто.
  final void Function(bool active)? onVoicing;

  /// Держать приложение живым тишиной, пока голос ждёт фразу (iPhone, Android).
  final bool keepAwake;

  late final SleepTimer sleep;

  /// Таймер сработал: диктор дочитывает фразу, звук плавно стихает.
  late final SleepFade _sleepFade;
  MediaSession? _media;
  BookStore? _store;

  Book? _book;
  int _chapter = 0;
  NarrationText? _text;

  /// Книга, которая играет или стоит на паузе; `null` — ничего не открыто.
  Book? get book => _book;
  int get chapterIndex => _chapter;
  Chapter? get chapter => _book?.chapters[_chapter];
  NarrationText? get text => _text;
  NarratorState get state => narrator.state;

  var _speed = 1.0;
  double get speed => _speed;

  // Сервер голоса.
  ServerLink? _link;
  List<SavedServer> _saved = const [];
  var _checking = false;
  VoiceServer? _server;
  PhraseCache? _cache;
  ServerState _serverState = ServerState.notSet;
  VoiceError? _serverError;
  List<VoiceInfo> _voices = const [];
  String? _voiceId;
  String? _voiceName;
  late bool _systemOnly = _prefs.getBool(_systemKey) ?? false;

  /// Диктор играет героев по-разному. Выключено (Брэд, 23.12.2026): вся книга одним голосом,
  /// «Слушать» ничего не ждёт. На сервере тот же выключатель — «Герои по-разному» в панели.
  final bool heroVoices;

  // Герои книги: сервер знакомится с ними по тексту, и диктор учится их играть. Один раз
  // на книгу и диктора и только после «Слушать», не при открытии (Брэд, 22.12.2026).
  final _castWatches = <String, CastWatch>{};
  final _casts = <String, BookCast>{};

  /// Книги, которые готовятся сейчас (их текст нужен, чтобы отправить на сервер).
  final _preparing = <String, Book>{};

  /// Книги, о которых сервер ещё не ответил, готовы ли их герои.
  final _asking = <String>{};

  /// Книги, для которых у этого сервера героев не бывает (он старый): больше не спрашивать.
  final _noCast = <String>{};

  /// Нажали «Слушать», а книга ещё готовится: голос начнёт сам, когда она будет готова.
  String? _playWhenReady;

  /// Книги, о готовности которых надо сообщить уведомлением.
  final _toNotify = <String>{};

  /// Что сервер знает о героях открытой книги; `null` — пока ничего.
  BookCast? get cast => _book == null ? null : castOf(_book!.id);

  /// Что сервер знает о героях книги [bookId] для нынешнего диктора.
  BookCast? castOf(String bookId) => _castWatches.containsKey(bookId) ? _casts[bookId] : null;

  /// Где записано, чем кончилась подготовка героев книги для этого сервера и диктора.
  String _castKey(String bookId) => 'cast.${_server?.link.baseUrl.host}|$_voiceId|$bookId';

  /// Чем кончилась подготовка: `(получилось ли, версия героев)`; `null` — ещё не готовили.
  (bool, String)? _castDone(String bookId) {
    final parts = (_prefs.getString(_castKey(bookId)) ?? '').split('|');
    return parts.length == 2 ? (parts[0] == CastState.ready.name, parts[1]) : null;
  }

  /// Книга ещё готовится: это видно на экранах ([preparation]).
  bool preparing(String bookId) => preparation(bookId) != null;

  /// Как идёт подготовка книги; `null` — готова или сейчас ею никто не занят.
  Preparation? preparation(String bookId) {
    if (_castPreparing(bookId)) {
      final cast = castOf(bookId);
      final step = cast?.step ?? '';
      return (share: cast?.progress ?? 0, step: step.isEmpty ? 'Знакомлюсь с героями книги' : step);
    }
    final voice = cues.isMarking(bookId);
    final music = marking.isMarking(bookId);
    if (!voice && !music) return null;
    final moods = marking.of(bookId);
    final heard = moods == null || moods.total == 0 ? 0.0 : moods.done / moods.total;
    if (!voice && !cues.isReady(bookId)) return (share: heard, step: 'Подбираю музыку к сценам');
    // Интонаций в книге больше, чем сцен, и идут они дольше. Музыку сервер может и не
    // размечать: тогда полоса — одни интонации.
    final said = voice ? cues.share : 1.0;
    return (
      share: music || (moods?.isReady ?? false) ? said * .8 + heard * .2 : said,
      step: !voice
          ? 'Подбираю музыку к сценам'
          : cues.awake
          ? 'Расставляю интонации для голоса'
          : 'Сервер просыпается',
    );
  }

  /// «Слушать» нажали, и голос ждёт, пока книга будет готова.
  bool waitsForBook(String bookId) => _playWhenReady == bookId;

  /// Голос подождёт эту книгу: нажавший «Слушать» ещё раз не ждёт ([_early]).
  bool _holds(String bookId) =>
      _castPreparing(bookId) || cues.isMarking(bookId) && !_early.contains(bookId);
  final _early = <String>{};

  /// Сервер ищет героев или диктор учится их играть.
  bool _castPreparing(String bookId) {
    if (!heroVoices) return false;
    if (_asking.contains(bookId)) return true;
    final cast = castOf(bookId);
    return cast != null && _busy(cast);
  }

  static bool _busy(BookCast cast) =>
      cast.enabled && (cast.state.busy || cast.state == CastState.needText);

  ServerLink? get serverLink => _link;

  /// Серверы, к которым подключались («Домашний», «Удалённый»): переключение одним нажатием.
  List<SavedServer> get savedServers => _saved;

  /// Сервер сейчас проверяется (подключение или переключение).
  bool get serverChecking => _checking;
  ServerState get serverState => _serverState;
  VoiceError? get serverError => _serverError;
  List<VoiceInfo> get voices => _voices;
  String? get voiceId => _voiceId;

  /// Имя голоса для кнопки: голос сервера или «Системный».
  String get voiceName {
    if (_systemOnly || _server == null && awaitingVoice == null) return 'Системный голос';
    return _voiceName ?? _voiceId ?? 'Голос Lumen';
  }

  // Музыка.
  late AudioMix _mix;
  late MusicTrack? _track;
  AudioMix get mix => _mix;

  /// Мелодия, выбранная рукой; `null` — «По сценам»: мелодии меняются за настроением книги.
  MusicTrack? get track => _track;

  /// Ничего не выбирали — «По сценам».
  static const _byScenes = 'scenes';
  MusicTrack? get _savedTrack => switch (_prefs.getString(_trackKey)) {
    null || _byScenes => null,
    final id => MusicTrack.byId(id),
  };

  /// Настроение книг: размечается один раз, когда книгу добавили.
  late final marking =
      BookMarking(
        prefs: _prefs,
        book: (id) async => _book?.id == id ? _book : await _store?.book(id),
        server: () => _server,
        allowed: () => !_systemOnly && (!asksConsent || (_prefs.getBool(_consentKey) ?? false)),
      )..addListener(() {
        _updateMusic();
        _preparationMoved();
      });

  /// Интонации книг: сервер голоса расставляет их заранее, когда книгу впервые открыли.
  late final cues = BookCues(
    prefs: _prefs,
    book: (id) async => _book?.id == id ? _book : await _store?.book(id),
    server: () => _server,
    allowed: marking.allowed,
    textOf: (book, index, server) {
      final chapter = book.chapters[index];
      final (text, parts) = _chapterParts[chapter] ??= _split(book, chapter);
      if (!text.readableBy(server)) return null;
      return (
        language: text.language,
        parts: [
          for (final part in parts)
            if (part.spoken.trim().isNotEmpty) part.spoken,
        ],
      );
    },
    onReady: (book, took) {
      // Управились за секунды (сервер эту книгу уже знал) — сообщать не о чем.
      if (took > const Duration(seconds: 20) || !_onScreen) _prepared[book.id] = book.title;
    },
    onActive: (active) => _tellActive(cues: active),
  )..addListener(_preparationMoved);

  /// Книги, о готовности которых осталось сообщить: имя по id.
  final _prepared = <String, String>{};

  /// Книгу открыли: впервые — сервер сразу размечает её целиком, и интонации, и музыку.
  void bookOpened(Book book) {
    if (book.catalog != null || book.chapters.isEmpty) return;
    marking.add(book.id, first: true);
    cues.add(book.id);
  }

  /// Продолжить подготовку: приложение снова перед глазами или его разбудила система.
  Future<void> resumePreparing() {
    marking.kick();
    unawaited(figures.refresh());
    return cues.kick();
  }

  void _preparationMoved() {
    if (_closed) return;
    String? started;
    if (_playWhenReady case final id? when !_holds(id)) {
      _playWhenReady = null;
      if (_book?.id == id && _onScreen) {
        started = id;
        _startVoice();
      }
    }
    for (final MapEntry(key: id, value: title) in _prepared.entries.toList()) {
      if (marking.isMarking(id)) continue;
      _prepared.remove(id);
      if (id != started) unawaited(ReadyNotice.bookReady(title));
    }
    _updateSilence();
    notifyListeners();
  }

  double _musicLevel = 0;
  Timer? _fader;

  // Читатели, открытые на этой книге: они сами пишут место по прокрутке.
  final _readers = <String, int>{};
  Timer? _saveTimer;
  int? _savedOffset;
  bool _wasPlaying = false;
  bool _wasLoading = false;
  DateTime _shownAt = DateTime(0);

  /// Поднять голос сервера и экран блокировки. Вызывается один раз при запуске.
  Future<void> start({BookStore? store, MediaSession? media}) async {
    if (store != null) attachStore(store);
    _media = media;
    _saved = await _settings
        .saved()
        .timeout(const Duration(seconds: 5))
        .catchError((Object _) => const <SavedServer>[]);
    // При запуске — сервер, к которому подключались последним.
    final link = await _settings
        .load()
        .timeout(const Duration(seconds: 5))
        .catchError((Object _) => null);
    _started = true;
    if (link != null) {
      await _useServer(link, check: true);
    } else if (_builtIn case final builtIn?) {
      await _useServer(builtIn, check: true);
    } else if (_saved.isNotEmpty) {
      notifyListeners();
    }
    if (!_ready.isCompleted) _ready.complete();
    await voicing.start();
    await cloudVoice.start();
    _offerVoiced();
    _refreshRecording();
    resumePreparing();
  }

  var _started = false;

  /// Звук и сервер подняты: можно начинать читать (кнопка виджета открыла приложение).
  Future<void> get ready => _ready.future;
  final _ready = Completer<void>();

  /// Голос Lumen для всех: общий сервер с входом слушателя. Работает сам, пока человек
  /// не подключил свой сервер; `null` — входа ещё нет (первый запуск без интернета).
  ServerLink? get builtIn => _builtIn;
  ServerLink? _builtIn;

  /// Сейчас читает голос Lumen, а не свой сервер.
  bool get onBuiltIn => _link?.isListener ?? false;

  /// Свои голоса делают и убирают только на своём сервере: на общем они одни на всех.
  bool get ownsVoices => _link != null && !onBuiltIn;

  /// У приложения есть голос Lumen, даже если вход слушателя ещё не получен: «Слушать» ждёт
  /// его, а не читает голосом устройства (Брэд, 23.12.2026).
  void expectBuiltIn([VoiceError error = const VoiceError(VoiceErrorKind.starting)]) {
    if (_builtInTrouble == error) return;
    _builtInTrouble = error;
    _applyServer();
    notifyListeners();
  }

  VoiceError? _builtInTrouble;

  /// Чего ждёт «Слушать», пока голоса Lumen ещё нет; `null` — голос есть, или читает
  /// системный: его выбрали сами, или другого не бывает.
  VoiceError? get awaitingVoice {
    if (_systemOnly || cacheFolder == null) return null;
    if (_server == null) return _builtInTrouble;
    // Сервер ответил, но голосов на нём нет.
    if (_voiceId != null || _serverState == ServerState.connected && _serverError == null) {
      return null;
    }
    return _serverError ?? const VoiceError(VoiceErrorKind.starting);
  }

  /// «Нет интернета · жду» — чего сейчас ждёт чтение; `null` — ничего.
  String? get waitingText {
    final waiting = state.waiting;
    if (waiting == null) return null;
    // Озвучку остановили: коротко и целиком, пояснение — рядом ([problem]).
    if (waiting.kind == VoiceErrorKind.paused) return waiting.title;
    if (awaitingVoice != null && waiting.kind != VoiceErrorKind.noInternet) {
      return 'Жду голос Lumen, начнёт сам';
    }
    return '${waiting.title} · жду';
  }

  /// Почему голос сейчас молчит: об этом говорят плеер и читалка, целиком (Брэд, 02.01.2027).
  /// `null` — голос читает, на паузе или просто дольше обычного готовит фразу.
  VoiceError? get problem {
    final s = state;
    final error = (s.playing ? s.waiting : null) ?? s.fallback;
    return error?.kind == VoiceErrorKind.slow ? null : error;
  }

  /// Часы снова есть: плеер больше не пишет, что они кончились.
  void limitLifted() {
    if (state.fallback?.kind == VoiceErrorKind.limit) narrator.clearFallback();
  }

  /// Пояснение к [problem]: хозяину своего сервера — что исправить, слушателю — чего ждать.
  String? get problemText => onBuiltIn ? problem?.message : problem?.ownerMessage;

  /// Снова голос Lumen после системного, выбранного до первого ответа сервера.
  void useLumenVoice() {
    _systemOnly = false;
    _prefs.setBool(_systemKey, false);
    _applyServer();
    _watchCast();
    _refreshRecording();
    notifyListeners();
  }

  /// Вход слушателя появился или сменился.
  Future<void> setBuiltIn(ServerLink? link) async {
    if (link?.key == _builtIn?.key && link?.baseUrl == _builtIn?.baseUrl) return;
    _builtIn = link;
    if (!_started || (_link != null && !onBuiltIn)) return;
    if (link != null) await _useServer(link, check: true);
  }

  /// Вернуться со своего сервера на голос Lumen. Свой остаётся в списке.
  Future<void> useBuiltIn() async {
    final link = _builtIn;
    if (link == null) return;
    await _settings.forget();
    _voices = const [];
    _serverError = null;
    await _useServer(link, check: true);
  }

  void attachStore(BookStore store) {
    _store ??= store;
    figures.attach(store);
  }

  // ——— Книга и глава ———

  /// Открыть главу `index` с места `place` (то, где читатель остановился). Если эта глава
  /// уже играет, ничего не меняется.
  void open(Book book, int index, {ChapterPlace? place, int? offset}) {
    if (book.chapters.isEmpty) return;
    final i = index.clamp(0, book.chapters.length - 1);
    if (_book?.id == book.id && _chapter == i && _text != null) {
      _book = book;
      return;
    }
    _saveNow();
    // Запас — только для того, что слушают: новое место доложится после «Слушать».
    _reserve.cancel();
    final newBook = _book?.id != book.id;
    _book = book;
    _chapter = i;
    if (newBook) _playWhenReady = null;
    final chapter = book.chapters[i];
    final text = _text = _narrationText(book, chapter, recording: _recording(book, i));
    final at = offset ?? offsetOfPlace(chapter, place);
    _savedOffset = at;
    narrator.load(text, offset: at.clamp(0, text.text.length));
    if (newBook) _applyServer();
    _sleepFade.cancel();
    notifyListeners();
  }

  /// Перейти к другой главе этой книги и продолжить, если играла.
  void goToChapter(int index, {bool? play}) {
    final book = _book;
    if (book == null || index < 0 || index >= book.chapters.length) return;
    if (!catalog.available(book, index)) return;
    final playing = play ?? state.playing;
    _saveNow();
    _text = null;
    open(book, index, offset: 0);
    if (playing) this.play();
  }

  /// Закрыть книгу (крестик мини-плеера).
  void close() {
    pause();
    _saveNow();
    _reserve.cancel();
    _book = null;
    _text = null;
    _media?.clear();
    notifyListeners();
  }

  void _chapterFinished() {
    final book = _book;
    if (book == null) return;
    final falling = _sleepFade.isOn;
    final from = _sleepFade.from;
    _sleepFade.cancel();
    if (falling && from != null) {
      // Глава кончилась, пока звук стихал: её конец дослушают в следующий раз.
      _fadeMusicOut();
      narrator.jumpTo(from);
      _saveNow();
      notifyListeners();
      return;
    }
    if (!CatalogShelf.isSample(book)) {
      final heard = _chapter;
      _store?.saveProgress(book.id, heard, 1, place: null).then((_) async {
        if (heard == book.chapters.length - 1) await _store?.noteFinished(book.id);
        cloudVoice.heard(book.id, heard);
      });
    }
    final stop = sleep.chapterEnded() || falling;
    if (stop) _fadeMusicOut();
    // Книга из каталога: следующую главу сервер ещё не озвучил или кончился отрывок.
    if (_chapter + 1 < book.chapters.length && catalog.available(book, _chapter + 1)) {
      goToChapter(_chapter + 1, play: !stop);
    } else {
      if (CatalogShelf.isSample(book)) catalog.sampleEnded.value = book.catalog?.id;
      notifyListeners();
    }
  }

  // ——— Кнопки ———

  @override
  void play() {
    final book = _book;
    if (_text == null || book == null) return;
    // Готовая озвучка каталога: текст никуда не отправляется, и ждать нечего.
    if (_text?.recording != null) return _startVoice();
    if (needsConsent) {
      consentAsked.value++;
      return;
    }
    _watchFor(book);
    // Книга готовится: экраны показывают, сколько осталось; голос начнёт, когда готово.
    // Нажали ещё раз — ждать не хотят.
    if (_holds(book.id) && (_castPreparing(book.id) || _playWhenReady != book.id)) {
      _playWhenReady = book.id;
      _updateSilence();
      notifyListeners();
      return;
    }
    _startVoice();
  }

  void _startVoice() {
    _playWhenReady = null;
    // Раз голос начал, подготовка его больше не останавливает, даже если продолжится потом.
    if (_book case final book?) _early.add(book.id);
    _sleepFade.cancel();
    narrator.play();
    _markForMusic();
  }

  @override
  void pause() {
    _playWhenReady = null;
    _updateSilence();
    narrator.pause();
    _sleepFade.cancel();
    _musicStep = _quickStep;
    _saveNow();
  }

  void toggle() => state.playing ? pause() : play();

  @override
  void skip(double seconds) => _move(() => narrator.skip(seconds));

  @override
  void nextPhrase() => _move(narrator.nextPhrase);

  @override
  void previousPhrase() => _move(narrator.previousPhrase);

  /// Перейти к месту главы (например, нажатием на абзац).
  void jumpTo(int offset) => _move(() => narrator.jumpTo(offset));

  /// Перемотали, пока звук стихал: громкость возвращается, и книга засыпает с нового места.
  void _move(void Function() go) {
    go();
    if (_sleepFade.isOn) _sleepFade.start();
  }

  /// Доля главы 0…1 (полоса прогресса).
  void seekFraction(double fraction) {
    final text = _text;
    if (text == null) return;
    jumpTo((text.text.length * fraction.clamp(0.0, 1.0)).floor());
  }

  @override
  void seekTo(Duration position) {
    final total = _chapterSeconds;
    if (total <= 0) return;
    seekFraction(position.inMilliseconds / 1000 / total);
  }

  void setSpeed(double speed) {
    _speed = speed;
    narrator.setSpeed(speed);
    _prefs.setDouble(_speedKey, speed);
    notifyListeners();
  }

  // ——— Сервер голоса и голос диктора ———

  /// Подключить сервер по ссылке из его окна. `null` — получилось, иначе текст ошибки.
  /// Сервер не отвечает или просыпается (на арендованной видеокарте после простоя это
  /// минуты) — ссылка всё равно сохраняется, а голоса подтянутся сами, когда он ответит.
  Future<VoiceError?> connect(String input) async {
    final link = ServerLink.parse(input);
    if (link == null) return const VoiceError(VoiceErrorKind.badAddress);
    if (cacheFolder == null) {
      return VoiceError(VoiceErrorKind.server, detail: startupError ?? 'звук не запустился');
    }
    final server = VoiceServer(link);
    try {
      final voices = await server.voices();
      _saved = await _settings.save(link);
      await _useServer(link, server: server, voices: voices);
      return null;
    } on VoiceError catch (error) {
      if (!error.isTemporary) {
        server.close();
        return error;
      }
      _saved = await _settings.save(link);
      _serverState = error.state;
      _serverError = error;
      await _useServer(link, server: server);
      unawaited(_waitForVoices(server));
      return null;
    }
  }

  /// Сервер сохранён, но ещё не ответил: спрашивать голоса, пока не ответит.
  Future<void> _waitForVoices(VoiceServer server, {Duration every = voicesRetry}) async {
    // Один ждущий на сервер: «Проверить» и переключения не плодят повторы.
    if (identical(_waiting, server)) return;
    _waiting = server;
    try {
      await _pollVoices(server, every);
    } finally {
      if (identical(_waiting, server)) _waiting = null;
    }
  }

  VoiceServer? _waiting;

  Future<void> _pollVoices(VoiceServer server, Duration every) async {
    while (!_closed && identical(_server, server)) {
      await Future<void>.delayed(every);
      if (_closed || !identical(_server, server)) return;
      try {
        final voices = await server.voices();
        if (_closed || !identical(_server, server)) return;
        await _useServer(server.link, server: server, voices: voices);
        return;
      } on VoiceError catch (error) {
        if (_closed || !identical(_server, server)) return;
        _serverState = error.state;
        _serverError = error;
        notifyListeners();
        if (!error.isTemporary) return;
      }
    }
  }

  /// Как часто спрашивать голоса у сервера, который ещё просыпается.
  static const voicesRetry = Duration(seconds: 20);
  var _closed = false;

  /// Переключиться на сервер из списка. Он запоминается последним, даже если сейчас
  /// не отвечает (удалённый может просыпаться несколько минут): голос подождёт его.
  Future<void> switchTo(SavedServer saved) async {
    if (cacheFolder == null) return;
    _saved = await _settings.save(saved.link);
    _voices = const [];
    _serverError = null;
    await _useServer(saved.link, check: true);
  }

  /// Убрать сервер из списка (если он нынешний — отключиться от него).
  Future<void> removeSaved(SavedServer saved) async {
    final current = _link != null && saved.sameAs(_link!);
    _saved = await _settings.remove(saved);
    if (current) {
      await disconnect();
    } else {
      notifyListeners();
    }
  }

  /// Отключить сервер: дальше читает голос Lumen, а без него системный. В списке он остаётся.
  Future<void> disconnect() async {
    if (_builtIn != null) return useBuiltIn();
    await _settings.forget();
    _server?.close();
    _server = null;
    _link = null;
    _checking = false;
    _voices = const [];
    _serverState = ServerState.notSet;
    _serverError = null;
    _applyServer();
    _watchCast();
    notifyListeners();
  }

  /// Стереть озвученные фразы на этом устройстве: после обновления сервера (другая обработка
  /// звука) книга иначе звучала бы по-старому, пока фразы не вытеснятся из кеша.
  Future<void> clearVoiceCache() async {
    final folder = cacheFolder;
    if (folder == null) return;
    await voicing.forgetAll();
    await cloudVoice.forgetAll();
    await (_cache ?? PhraseCache(await folder)).clear();
    narrator.forgetServerAudio();
    _reserve.forget();
    _refreshRecording();
  }

  /// «Очистить озвучку» в меню книги и удаление книги: стереть фразы этой книги на устройстве.
  /// Сервер их не хранит, так что книга озвучится заново, когда её послушают.
  Future<void> clearBookVoice(String bookId) async {
    final folder = cacheFolder;
    if (folder == null) return;
    await voicing.forget(bookId);
    await cloudVoice.forget(bookId);
    cues.forget(bookId);
    await (_cache ?? PhraseCache(await folder)).clearBook(bookId);
    if (_book?.id == bookId) {
      narrator.forgetServerAudio();
      _reserve.forget();
      _refreshRecording();
    }
  }

  /// Озвучка книги на этом устройстве, байт.
  Future<int> bookVoiceSize(String bookId) async {
    final folder = cacheFolder;
    if (folder == null) return 0;
    return (_cache ?? PhraseCache(await folder)).size(book: bookId);
  }

  /// Проверить сервер ещё раз и обновить список голосов.
  Future<void> refreshServer() async {
    final link = _link;
    if (link != null) await _useServer(link, server: _server, check: true);
  }

  Future<void> _useServer(
    ServerLink link, {
    VoiceServer? server,
    List<VoiceInfo>? voices,
    bool check = false,
  }) async {
    final folder = cacheFolder;
    if (folder == null) return;
    _link = link;
    final made = server ?? VoiceServer(link);
    if (!identical(made, _server)) {
      _server?.close();
      // Прежний сервер был на связи, про этот ещё не знаем.
      if (check) _serverState = ServerState.notSet;
    }
    _server = made;
    _cache ??= PhraseCache(await folder);
    if (check) {
      // Новый сервер виден сразу, пока идёт проверка (удалённый может просыпаться долго).
      _applyServer();
      _checking = true;
      notifyListeners();
      try {
        voices = await made.voices();
      } catch (error) {
        // Пока проверяли, могли переключиться на другой сервер: его ответ уже не важен.
        if (!identical(made, _server)) return;
        if (error is! VoiceError) rethrow;
        _serverState = error.state;
        _serverError = error;
        // Сервер спит или просыпается (при запуске или переключении): голоса подтянутся сами.
        if (error.isTemporary) unawaited(_waitForVoices(made));
      } finally {
        if (identical(made, _server)) _checking = false;
      }
      if (!identical(made, _server)) return;
    }
    if (voices != null) {
      _voices = voices;
      _serverState = ServerState.connected;
      _serverError = null;
      final known = voices.any((v) => v.id == _voiceId);
      if (!known && voices.isNotEmpty) _rememberVoice(voices.first);
    }
    _applyServer();
    _watchCast();
    notifyListeners();
  }

  /// Голос сервера, которым читает диктор; `null` — читает системный.
  ServerVoice? _serverVoice;

  void _applyServer() {
    // Системный голос сменили на голос Lumen посреди чтения: без согласия текст не отправляем.
    if (needsConsent && state.playing && _text?.recording == null) {
      narrator.pause();
      consentAsked.value++;
    }
    final server = _server;
    final cache = _cache;
    final voice = _voiceId;
    final cast = this.cast;
    final old = _serverVoice;
    final now = _serverVoice =
        server == null || cache == null || voice == null || _systemOnly || needsConsent
        ? null
        : ServerVoice(
            server: server,
            cache: cache,
            voice: voice,
            book: _book?.id,
            cast: !heroVoices
                ? BookCast.oneVoice
                : cast?.version ?? (_book == null ? null : _castDone(_book!.id)?.$2) ?? '',
          );
    // Выбирают голос на паузе: не озвучивать книгу каждым, на который нажали.
    if (!state.playing && (old?.voice != now?.voice || !identical(old?.server, now?.server))) {
      _reserve.cancel();
    }
    narrator.setServer(now, awaiting: now == null ? awaitingVoice : null);
  }

  /// Для тестов: сервер [server] без проверки, диктор [voice]; с [cache] читает голос сервера.
  @visibleForTesting
  void debugUseServer(VoiceServer server, {required String voice, PhraseCache? cache}) {
    _link = server.link;
    _server = server;
    _voiceId = voice;
    voicing.makeServer = (_) => server;
    if (cache != null) {
      _cache = cache;
      _applyServer();
    }
    _watchCast();
  }

  /// Нажали «Слушать» в окне книги: сервер знакомится с героями, диктор учится их играть.
  /// Уже знакомую книгу сервер не читает заново — только скажет, что она готова.
  Future<void> prepareBook(Book book) async {
    if (_server == null || _systemOnly || needsConsent) return;
    var full = book;
    if (full.chapters.isEmpty) {
      full = await _store?.book(book.id) ?? book;
      if (full.chapters.isEmpty) return;
    }
    _watchFor(full);
    notifyListeners();
  }

  /// «Попробовать снова» в списке героев: прошлая подготовка не вышла.
  void retryCast() {
    final book = _book;
    if (book == null || _server == null) return;
    _prefs.setString(_castKey(book.id), '');
    _forget(book.id);
    _watchFor(book);
    notifyListeners();
  }

  /// Голос или сервер сменился: у другого диктора свои образцы героев. Заново следим только
  /// за книгой, которая играет, и за теми, что готовятся; остальные — после «Слушать».
  void _watchCast() {
    if (_server == null || _systemOnly) {
      _castWatches.keys.toList().forEach(_forget);
      if (_playWhenReady != null) _startVoice();
      return;
    }
    final books = {..._preparing};
    if (_book case final open? when state.playing) books[open.id] = open;
    for (final MapEntry(key: id, value: watch) in _castWatches.entries.toList()) {
      if (watch.voice != _voiceId || !identical(watch.server, _server)) _forget(id);
    }
    books.values.forEach(_watchFor);
    // Другому диктору готовить нечего — ждавший голос начинает.
    if (_playWhenReady case final id? when !_holds(id)) _startVoice();
  }

  void _forget(String bookId) {
    _castWatches.remove(bookId)?.stop();
    _casts.remove(bookId);
    _preparing.remove(bookId);
    _asking.remove(bookId);
    _toNotify.remove(bookId);
  }

  /// Героев диктор играет только по-русски: остальные книги готовить незачем,
  /// «Слушать» начинает сразу.
  static bool _plainVoice(Book book) => _language(book) != 'ru';

  void _watchFor(Book book) {
    final server = _server;
    if (server == null || _systemOnly || _noCast.contains(_castKey(book.id))) return;
    if (_plainVoice(book)) return;
    final old = _castWatches[book.id];
    if (old != null && old.voice == _voiceId && identical(old.server, server)) return;
    _forget(book.id);
    final done = _castDone(book.id);
    // Без героев текст нужен серверу один раз, ради ударений в именах; голос его не ждёт.
    if (!heroVoices && done != null) return;
    _preparing[book.id] = book;
    // Уже готовили: голос начинает сразу, ответа сервера не ждёт.
    if (done == null) _asking.add(book.id);
    late final CastWatch watch;
    watch = _castWatches[book.id] = CastWatch(
      server: server,
      book: book.id,
      title: book.title,
      author: book.author,
      voice: _voiceId,
      // Не вышло в прошлый раз — сам не повторяет: героев готовят один раз.
      retryFailed: done == null,
      // Абзацы — строками: сервер ищет реплики героев по абзацам.
      chapters: () => [for (final c in book.chapters) c.paragraphTexts.join('\n')],
      onChange: (cast) => _castChanged(book, watch, cast),
      onError: (error, {required last}) => _castFailed(book, watch, error, last: last),
    );
    unawaited(watch.start());
  }

  void _castChanged(Book book, CastWatch watch, BookCast cast) {
    if (!identical(_castWatches[book.id], watch)) return;
    if (!heroVoices) {
      _prefs.setString(_castKey(book.id), '${CastState.ready.name}|');
      watch.stop();
      _forget(book.id);
      return;
    }
    final before = _casts[book.id];
    _casts[book.id] = cast;
    _asking.remove(book.id);
    if (book.id == _book?.id && before?.version != cast.version) _applyServer();
    if (_busy(cast)) {
      if (_toNotify.add(book.id)) unawaited(ReadyNotice.ask());
      // Голос ждал, пока сервер проснётся, а тот взялся за героев: начнёт, когда готово.
      if (book.id == _book?.id && state.playing && !state.sounding) {
        _playWhenReady = book.id;
        narrator.pause();
      }
    } else {
      // Готово (или не вышло — тогда читает просто диктор): больше эту книгу не готовим.
      _preparing.remove(book.id);
      if (cast.enabled) {
        _prefs.setString(_castKey(book.id), '${cast.state.name}|${cast.version}');
      }
      final waited = _toNotify.remove(book.id);
      final starts = _playWhenReady == book.id && (!waited || _onScreen);
      if (starts) {
        _startVoice();
      } else {
        if (_playWhenReady == book.id) _playWhenReady = null;
        if (waited) unawaited(ReadyNotice.bookReady(book.title));
      }
    }
    notifyListeners();
  }

  /// Приложение перед глазами: через несколько минут подготовки голос может начать сам.
  /// Свёрнутое только пришлёт уведомление.
  static bool get _onScreen => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false,
  };

  /// Сервер не ответил про героев: книгу читает просто диктор, он сам ждёт сервер.
  void _castFailed(Book book, CastWatch watch, VoiceError error, {required bool last}) {
    if (!identical(_castWatches[book.id], watch)) return;
    _asking.remove(book.id);
    if (last) {
      _forget(book.id);
      if (error.status == 404) _noCast.add(_castKey(book.id));
    }
    if (_playWhenReady == book.id && !_holds(book.id)) _startVoice();
    notifyListeners();
  }

  void _rememberVoice(VoiceInfo voice) {
    _voiceId = voice.id;
    _voiceName = voice.name;
    _prefs.setString(_voiceKey, voice.id);
    _prefs.setString(_voiceNameKey, voice.name);
  }

  /// Голоса с сердечком (id через запятую в настройках).
  Set<String> get favoriteVoices => _idList(_favoritesKey).toSet();

  /// Голоса, которые недавно выбирали диктором: последний первым.
  List<String> get recentVoices => _idList(_recentsKey);

  List<String> _idList(String key) => [
    for (final id in (_prefs.getString(key) ?? '').split(','))
      if (id.isNotEmpty) id,
  ];

  /// Поставить или снять сердечко.
  void toggleFavorite(String voiceId) {
    final ids = favoriteVoices;
    if (!ids.remove(voiceId)) ids.add(voiceId);
    _prefs.setString(_favoritesKey, ids.join(','));
    notifyListeners();
  }

  void _addRecent(String voiceId) {
    final ids = [voiceId, ...recentVoices.where((id) => id != voiceId)].take(12);
    _prefs.setString(_recentsKey, ids.join(','));
  }

  /// Голос диктора для всех книг. Звучит со следующей фразы.
  void chooseVoice(VoiceInfo voice) {
    _addRecent(voice.id);
    _rememberVoice(voice);
    _systemOnly = false;
    _prefs.setBool(_systemKey, false);
    _applyServer();
    _watchCast();
    _refreshRecording();
    notifyListeners();
  }

  /// Сервер голоса для окна «Создать голос»; `null` — сервер не подключён.
  VoiceServer? get voiceServer => _server;

  /// На сервере появился голос, сделанный по описанию: список заново, и он сразу диктор.
  Future<void> voiceAdded(VoiceInfo voice) async {
    await refreshServer();
    chooseVoice(_voices.firstWhere((v) => v.id == voice.id, orElse: () => voice));
  }

  /// Убрать голос, сделанный в приложении. Был диктором — дальше читает первый голос сервера.
  /// `null` — получилось, иначе ошибка для окна.
  Future<VoiceError?> removeVoice(VoiceInfo voice) async {
    final server = _server;
    if (server == null) return const VoiceError(VoiceErrorKind.notResponding);
    try {
      await server.deleteVoice(voice.id);
    } on VoiceError catch (error) {
      return error;
    }
    await refreshServer();
    return null;
  }

  /// Читать системным голосом, даже если сервер есть.
  void useSystemVoice() {
    _systemOnly = true;
    _prefs.setBool(_systemKey, true);
    _applyServer();
    _watchCast();
    _refreshRecording();
    notifyListeners();
  }

  /// Пользователь сам выбрал системный голос.
  bool get systemOnly => _systemOnly;

  // ——— Таймер сна ———

  void startSleep(Duration after) => sleep.start(after);
  void sleepAtChapterEnd() => sleep.startEndOfChapter();
  void cancelSleep() => sleep.cancel();

  /// Таймер из шторки плеера: минуты, `Duration.zero` — в конце главы, `null` — выключить.
  void setSleep(Duration? after) {
    _sleepFade.cancel();
    switch (after) {
      case null:
        cancelSleep();
      case Duration.zero:
        sleepAtChapterEnd();
      case final d:
        startSleep(d);
    }
  }

  /// Таймер сработал: дочитывает фразу или уже стихает.
  bool get fallingAsleep => _sleepFade.isOn;

  void _applySleepLevel() {
    _applyVoiceVolume();
    _updateMusic();
    if (!_sleepFade.isOn) notifyListeners();
  }

  void _fellAsleep(int? from) {
    _playWhenReady = null;
    narrator.pause();
    if (from != null) narrator.jumpTo(from);
    _saveNow();
  }

  // ——— Вид читалки ———

  /// Перечитать настройки: пришли с другого устройства (синхронизация).
  void reloadPrefs() {
    final speed = _prefs.getDouble(_speedKey) ?? 1;
    if (speed != _speed) setSpeed(speed);
    final voice = _prefs.getString(_voiceKey);
    if (voice != _voiceId && voice != null && !_systemOnly) {
      _voiceId = voice;
      _voiceName = _prefs.getString(_voiceNameKey);
      _applyServer();
      _refreshRecording();
    }
    _track = _savedTrack;
    _mix = _mix.copyWith(
      musicOn: _prefs.getBool(_musicKey) ?? false,
      musicVolume: _prefs.getDouble(_musicVolumeKey) ?? 0.3,
    );
    _readingMusicOn = _prefs.getBool(_readingMusicKey) ?? false;
    _updateMusic();
    setVoiceVolume(_prefs.getDouble(_voiceVolumeKey) ?? 1);
  }

  // ——— Музыка ———

  void setMusic(bool on) {
    _musicStep = _quickStep;
    _mix = _mix.copyWith(musicOn: on);
    _prefs.setBool(_musicKey, on);
    _updateMusic();
    _markForMusic();
    notifyListeners();
  }

  void setMusicVolume(double volume) {
    _mix = _mix.copyWith(musicVolume: volume);
    _prefs.setDouble(_musicVolumeKey, volume);
    _updateMusic();
    notifyListeners();
  }

  /// Громкость диктора (голос сервера и системный), отдельно от музыки.
  double get voiceVolume => _voiceVolume;
  late double _voiceVolume;
  final List<VoiceVolume> _voiceOutputs;

  void setVoiceVolume(double volume) {
    _voiceVolume = volume.clamp(0.0, 1.0);
    _prefs.setDouble(_voiceVolumeKey, _voiceVolume);
    _applyVoiceVolume();
    notifyListeners();
  }

  void _applyVoiceVolume() {
    for (final output in _voiceOutputs) {
      unawaited(output.setVolume(_voiceVolume * _sleepFade.level));
    }
  }

  /// Выбрать мелодию; `null` — «По сценам».
  void setTrack(MusicTrack? track) {
    _track = track;
    _prefs.setString(_trackKey, track?.id ?? _byScenes);
    if (_musicWanted) unawaited(music?.play(playingTrack.asset, fade: _pickFade));
    _markForMusic();
    notifyListeners();
  }

  /// За сколько одна мелодия сменяет другую: со сценой — незаметно, по нажатию — сразу слышно.
  static const _sceneFade = Duration(seconds: 10);
  static const _pickFade = Duration(milliseconds: 1500);

  /// Какую книгу и какое место читают глазами: музыка по сценам идёт и за страницами.
  (Book, int, int)? _readingAt;

  void readingAt(Book book, int chapter, ChapterPlace? place) {
    _readingAt = (book, chapter, offsetOfPlace(book.chapters[chapter], place));
    if (_readingMusic) {
      _markForMusic();
      _updateMusic();
    }
  }

  /// Книга и место, за которыми идёт музыка.
  (Book, int, int)? get _musicAt => switch (_book) {
    final book? when state.playing || _readingAt == null => (book, _chapter, state.offset),
    _ => _readingAt,
  };

  (String, BookMoods, MoodPlan)? _plan;

  /// Сцена, которая идёт сейчас; `null` — книга ещё не размечена до этого места.
  ({MoodPlan plan, int index})? get _scene {
    final at = _musicAt;
    if (at == null) return null;
    final (book, chapter, offset) = at;
    final moods = marking.of(book.id);
    if (moods == null || chapter >= book.chapters.length) return null;
    if (_plan?.$1 != book.id || !identical(_plan?.$2, moods)) {
      _plan = (book.id, moods, MoodPlan(book, moods));
    }
    final plan = _plan!.$3;
    final paragraph = book.chapters[chapter].paragraphs.lastIndexWhere((p) => p.start <= offset);
    // Размечено ещё не всё: за последним готовым куском настроение неизвестно.
    if (!moods.isReady && moods.marks.isNotEmpty && chapter > moods.marks.last.chapter) return null;
    final index = plan.indexAt(chapter, paragraph < 0 ? 0 : paragraph);
    return index < 0 ? null : (plan: plan, index: index);
  }

  /// Настроение этого места книги; `null` — неизвестно, и играет спокойная мелодия.
  Mood? get mood => switch (_scene) {
    final s? => s.plan.scenes[s.index].mood,
    _ => null,
  };

  /// Мелодия, которая должна звучать сейчас.
  MusicTrack get playingTrack {
    if (_track case final track?) return track;
    final book = _musicAt?.$1.id ?? '';
    final scene = _scene;
    return scene == null
        ? MusicTrack.forScene(Mood.calm, book: book)
        : MusicTrack.forScene(
            scene.plan.scenes[scene.index].mood,
            book: book,
            turn: scene.plan.turnOf(scene.index),
          );
  }

  /// Музыка по сценам включена, а книга (добавленная раньше) не размечена — разметить.
  void _markForMusic() {
    if (_track != null || !(_mix.musicOn || _readingMusicOn)) return;
    if (_musicAt case (final book, _, _)?) marking.add(book.id);
  }

  /// Под «По сценам»: что играет и почему.
  String? get musicNote {
    if (_track != null) return null;
    final book = _musicAt?.$1;
    final moods = book == null ? null : marking.of(book.id);
    if (moods != null && moods.isReady) {
      final now = mood;
      return now == null ? null : 'Сейчас ${now.title}: «${playingTrack.title}».';
    }
    if (book != null && marking.isMarking(book.id)) {
      final share = moods == null || moods.total == 0 ? 0 : moods.done * 100 ~/ moods.total;
      return 'Lumen читает книгу, чтобы подобрать музыку: $share %.';
    }
    return 'Книга ещё не размечена, пока играет спокойная мелодия.';
  }

  // Музыка при чтении глазами: включается отдельно от музыки под голосом, мелодия
  // и громкость у них общие.
  late bool _readingMusicOn;
  var _reading = false;
  bool get readingMusicOn => _readingMusicOn;

  void setReadingMusic(bool on) {
    _musicStep = _quickStep;
    _readingMusicOn = on;
    _prefs.setBool(_readingMusicKey, on);
    _updateMusic();
    _markForMusic();
    notifyListeners();
  }

  /// Страницы книги открыты и на виду. Музыка чтения звучит, только пока это так;
  /// [slowly] — время чтения вышло: она стихает долго, как от таймера сна.
  void setReading(bool on, {bool slowly = false}) {
    if (_reading == on) return;
    _reading = on;
    _musicStep = _quickStep;
    if (!on && slowly) _fadeMusicOut();
    _updateMusic();
  }

  bool get _readingMusic => _readingMusicOn && _reading && !state.playing;

  /// Нужна ли сейчас музыка: под голосом или под чтение глазами.
  bool get _musicWanted => _mix.musicOn && state.playing || _readingMusic;

  /// На сколько громкость музыки меняется за шаг (40 мс).
  static const _quickStep = 0.03;
  var _musicStep = _quickStep;

  /// Таймер сна остановил книгу в конце главы: музыка стихает так же долго, как голос.
  void _fadeMusicOut() =>
      _musicStep = math.max(.001, _musicLevel * 40 / _sleepFade.duration.inMilliseconds);

  /// Музыка играет, пока играет книга или открыты страницы; под голосом тише. Громкость
  /// меняется плавно.
  /// Приглушение держится всю озвучку, а не по фразам: иначе в паузе между фразами музыка
  /// на миг поднималась и снова опускалась, и на стыках слышался шум. Громче она становится,
  /// только пока голос ждёт сервер.
  void _updateMusic() {
    final player = music;
    if (player == null) return;
    if (state.playing) _musicStep = _quickStep;
    double goal() => _mix.musicOn && state.playing
        ? _mix.musicLevel(speaking: state.waiting == null) * _sleepFade.level
        : _readingMusic
        ? _mix.musicVolume.clamp(0.0, 1.0)
        : 0;
    if (_musicWanted) unawaited(player.play(playingTrack.asset, fade: _sceneFade));
    if ((goal() - _musicLevel).abs() < 0.001) {
      // Громкость уже ноль (ползунок в начале), затихать нечему: просто остановить.
      if (!_musicWanted && _fader == null) unawaited(player.pause());
      return;
    }
    _fader ??= Timer.periodic(const Duration(milliseconds: 40), (timer) {
      final target = goal();
      _musicLevel += (target - _musicLevel).clamp(-_musicStep, _musicStep);
      if ((target - _musicLevel).abs() < 0.001) {
        _musicLevel = target;
        timer.cancel();
        _fader = null;
        if (target == 0) unawaited(player.pause());
      }
      unawaited(player.setVolume(_musicLevel));
    });
  }

  /// Тишина под голосом сервера: иначе в паузах система усыпит приложение в фоне (PORTING.md).
  /// Играет всё время, пока книга играет, а не только между фразами: второй плеер, который
  /// включался и выключался на каждом стыке, давал щелчок и шум.
  void _updateSilence() {
    final player = silence;
    if (player == null || !keepAwake) return;
    // И пока голос ждёт книгу: свёрнутое приложение доведёт подготовку до конца.
    final needed = state.playing && !(_mix.musicOn) || _playWhenReady != null;
    if (needed) {
      unawaited(_silenceFile().then((path) => player.play(path, asset: false)));
    } else {
      unawaited(player.pause());
    }
  }

  String? _silencePath;
  Future<String> _silenceFile() async {
    final known = _silencePath;
    if (known != null) return known;
    final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}lumen_silence.wav');
    await file.writeAsBytes(silentWave(), flush: true);
    return _silencePath = file.path;
  }

  // ——— Место прослушивания ———

  /// Экран текста этой книги открыт: место пишет он (по прокрутке, которая идёт за голосом).
  void attachReader(String bookId) => _readers[bookId] = (_readers[bookId] ?? 0) + 1;

  void detachReader(String bookId) {
    final n = (_readers[bookId] ?? 1) - 1;
    if (n <= 0) {
      _readers.remove(bookId);
    } else {
      _readers[bookId] = n;
    }
  }

  void _saveNow() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final book = _book;
    final text = _text;
    final store = _store;
    if (book == null || text == null || store == null) return;
    if (_readers.containsKey(book.id) || CatalogShelf.isSample(book)) return;
    final offset = state.offset;
    if (offset == _savedOffset) return;
    _savedOffset = offset;
    final chapter = book.chapters[_chapter];
    store.saveProgress(
      book.id,
      _chapter,
      text.progressAt(offset),
      place: placeOfOffset(chapter, offset),
    );
  }

  // ——— Изменения диктора ———

  double get _chapterSeconds {
    final text = _text;
    if (text == null) return 0;
    // Записанная глава из каталога: длина звука точно известна.
    if (text.recording?.seconds case final seconds? when seconds > 0) return seconds.toDouble();
    return SpeechText.estimatedSeconds(text.sentences);
  }

  /// Слово под голосом: меняется несколько раз в секунду, поэтому отдельно от остального.
  /// Экраны, которым не нужна подсветка, слушают только сам контроллер.
  final live = ValueNotifier<NarratorState>(const NarratorState());

  Object? _coarse;

  void _changed() {
    final s = state;
    if (s.playing && _saveTimer == null) {
      _saveTimer = Timer(const Duration(seconds: 5), _saveNow);
    }
    _countListening(s.playing);
    _reserve.listen(s.playing);
    final place = (_chapter, s.sentence);
    if (place != _reservedAt) {
      _reservedAt = place;
      _reserve.moved();
    }
    _updateMusic();
    _updateSilence();
    _showMedia();
    live.value = s;
    final coarse = (s.playing, s.loading, s.sounding, s.engine, s.waiting, s.fallback, s.speed);
    if (coarse != _coarse) {
      _coarse = coarse;
      notifyListeners();
    }
    // Последним: отсюда книга может встать на паузу, и это вызовет `_changed` ещё раз.
    _sleepFade.update();
  }

  void _showMedia() {
    final media = _media;
    final book = _book;
    final text = _text;
    if (media == null || book == null || text == null) return;
    final s = state;
    final now = DateTime.now();
    final changed = s.playing != _wasPlaying || s.loading != _wasLoading;
    if (!changed && now.difference(_shownAt) < const Duration(seconds: 5)) return;
    _wasPlaying = s.playing;
    _wasLoading = s.loading;
    _shownAt = now;
    final total = _chapterSeconds;
    media.show(
      NowPlaying(
        id: text.id,
        title: book.chapters[_chapter].title,
        book: book.title,
        author: book.author,
        cover: book.coverPath,
        playing: s.playing,
        loading: s.loading,
        position: Duration(milliseconds: (total * text.progressAt(s.offset) * 1000).round()),
        duration: Duration(milliseconds: (total * 1000).round()),
        speed: _speed,
      ),
    );
  }

  /// С какого момента голос играет без перерыва; `null` — не играет.
  DateTime? _listeningFrom;

  /// Минуты слушания идут в цель на день и в дни подряд: раз в полминуты и на паузе.
  void _countListening(bool playing) {
    final now = DateTime.now();
    final from = _listeningFrom;
    if (playing && from == null) {
      _listeningFrom = now;
      return;
    }
    if (from == null) return;
    final seconds = now.difference(from).inSeconds;
    if (!playing || seconds >= 30) {
      _listeningFrom = playing ? now : null;
      // Больше пяти минут без единого события — скорее сон устройства, чем слушание.
      if (seconds > 0 && seconds <= 300) {
        unawaited(
          _store?.addReadingTime(
            now,
            seconds,
            bookId: _book == null || CatalogShelf.isSample(_book!) ? null : _book!.id,
            listening: true,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    _countListening(false);
    _saveNow();
    _fader?.cancel();
    _saveTimer?.cancel();
    sleep.dispose();
    _sleepFade.dispose();
    _reserve.cancel();
    voicing.dispose();
    cloudVoice.dispose();
    marking.dispose();
    figures.dispose();
    cues.dispose();
    narrator.dispose();
    live.dispose();
    consentAsked.dispose();
    for (final watch in _castWatches.values) {
      watch.stop();
    }
    _server?.close();
    super.dispose();
  }
}

/// Место в главе (как его пишет экран текста) → место в тексте для голоса.
int offsetOfPlace(Chapter chapter, ChapterPlace? place) {
  if (place == null || chapter.paragraphs.isEmpty) return 0;
  final items = chapterItems(chapter);
  if (items.isEmpty) return 0;
  var i = place.item.clamp(0, items.length - 1);
  var within = place.within;
  // Картинка: голос начинает со следующего абзаца.
  while (i < items.length && items[i] is! ParagraphItem) {
    i++;
    within = 0;
  }
  if (i >= items.length) return chapter.text.length;
  final paragraph = chapter.paragraphs[(items[i] as ParagraphItem).index];
  return paragraph.start + (within.clamp(0.0, 1.0) * paragraph.length).floor();
}

/// Место в тексте → место для экрана текста (абзац и доля его высоты).
ChapterPlace? placeOfOffset(Chapter chapter, int offset) {
  if (chapter.paragraphs.isEmpty) return null;
  var p = 0;
  for (var i = 0; i < chapter.paragraphs.length; i++) {
    if (chapter.paragraphs[i].start <= offset) p = i;
  }
  final items = chapterItems(chapter);
  final item = items.indexWhere((it) => it is ParagraphItem && it.index == p);
  if (item < 0) return null;
  final range = chapter.paragraphs[p];
  final within = range.length == 0 ? 0.0 : ((offset - range.start) / range.length).clamp(0.0, 1.0);
  return ChapterPlace(item: item, within: within);
}

final class _SilentPlayer implements PhrasePlayer {
  Completer<bool>? _done;

  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) =>
      (_done = Completer<bool>()).future;

  @override
  Duration get position => Duration.zero;

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> stop() async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(false);
  }
}

final class _SilentSpeech implements SystemSpeech {
  Completer<bool>? _done;

  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) => (_done = Completer<bool>()).future;

  @override
  Future<void> stop() async {
    final done = _done;
    if (done != null && !done.isCompleted) done.complete(false);
  }
}
