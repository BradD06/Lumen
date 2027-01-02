import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'book_cast.dart';
import 'book_moods.dart';
import 'book_order.dart';
import 'language.dart';
import 'server_link.dart';
import 'voice_design.dart';
import 'voice_error.dart';

/// Голос, который знает сервер (`GET /v1/voices`).
final class VoiceInfo {
  const VoiceInfo({
    required this.id,
    required this.name,
    this.custom = false,
    this.about = '',
    bool? removable,
  }) : removable = removable ?? custom;

  final String id;
  final String name;

  /// Короткая подпись: каким голос задуман («Низкий и весомый…»). Пусто — сервер не сказал.
  final String about;

  /// Голос сделан в приложении по описанию.
  final bool custom;

  /// Голос можно убрать из приложения. Новый сервер разрешает любой, кроме последнего
  /// (`removable`), старый — только сделанные в приложении.
  final bool removable;

  @override
  bool operator ==(Object other) =>
      other is VoiceInfo &&
      other.id == id &&
      other.name == name &&
      other.custom == custom &&
      other.removable == removable &&
      other.about == about;

  @override
  int get hashCode => Object.hash(id, name, custom, about, removable);

  @override
  String toString() => 'VoiceInfo($id, $name)';
}

/// Клиент сервера голоса lumen-voice-server (Qwen3-TTS). Сервер отдаёт фразу mp3 или wav,
/// время слов считается по самому звуку (`SpeechAlignment`).
final class VoiceServer {
  VoiceServer(
    this.link, {
    http.Client? client,
    Future<bool> Function()? isOnline,
    this.speakWait = speakTimeout,
  }) : _client = client ?? http.Client(),
       _isOnline = isOnline ?? _probeInternet;

  /// Это устройство для сервера: имя («Mac · MacBook-Pro») и свой номер. Сервер показывает
  /// в окне и в панели («Люди»), что нейросеть делает для какого устройства.
  static ({String id, String name})? device;

  /// Кто вошёл в приложении (вход через Google): сервер показывает людей по почте.
  /// `null` — не вошёл.
  static ({String email, String name})? account;

  final ServerLink link;
  final http.Client _client;
  final Future<bool> Function() _isOnline;

  /// Сколько ждать звук одной фразы.
  final Duration speakWait;

  /// Целый абзац с проверкой слов и разметкой реплик может готовиться минутами. Не дождались,
  /// а сервер на связи — [VoiceErrorKind.slow]: сервер доделает фразу, повтор заберёт её из кэша.
  static const speakTimeout = Duration(minutes: 15);
  static const requestTimeout = Duration(seconds: 20);

  /// Языки, которые читает этот сервер. Новый сервер называет их вместе с голосами ([voices]):
  /// к языкам Qwen добавляются украинский и польский; старый сервер — только языки Qwen. Пока ответил не
  /// сам сервер (не спрашивали или он спит, а посредник дал старую копию), они тоже
  /// здесь: перед первой фразой [speak] дождётся сервера и уточнит.
  Set<String> get languages =>
      _languagesSure ? _languages : {..._languages, ...VoiceLanguages.possible};
  var _languages = VoiceLanguages.supported;
  var _languagesSure = false;

  /// Метка посредника (cloudflare/worker.js): ответ из копии, сервер ещё спит.
  static const _copyHeader = 'x-lumen-copy';

  Future<List<VoiceInfo>> voices() async {
    final response = await _send(() => _client.get(link.voices, headers: _headers), requestTimeout);
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return const [];
    }
    if (json is Map) {
      final known = json['languages'];
      final codes = known is List ? known.whereType<String>().toSet() : const <String>{};
      _languages = codes.isEmpty ? VoiceLanguages.supported : codes;
      _languagesSure = !response.headers.containsKey(_copyHeader);
    }
    final list = json is Map ? json['voices'] : null;
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map && item['id'] is String && item['name'] is String)
          VoiceInfo(
            id: item['id'] as String,
            name: item['name'] as String,
            custom: item['custom'] == true,
            removable: item['removable'] is bool ? item['removable'] as bool : null,
            about: item['about'] is String ? (item['about'] as String).trim() : '',
          ),
    ];
  }

  /// Читает ли сервер язык [code]: спрашивает его самого, если ответа ещё не было. Спящий
  /// сервер этот вопрос будит, а очередь фраз ждёт его, как и при обычной озвучке.
  Future<void> _checkLanguage(String code) async {
    if (!_languages.contains(code) && !_languagesSure) {
      // Фразы готовятся по несколько разом: вопрос на всех один.
      await (_asking ??= voices().whenComplete(() => _asking = null));
      if (!_languages.contains(code) && !_languagesSure) {
        throw const VoiceError(VoiceErrorKind.starting);
      }
    }
    if (!_languages.contains(code)) {
      throw const VoiceError(VoiceErrorKind.server, detail: 'сервер не читает на этом языке');
    }
  }

  Future<List<VoiceInfo>>? _asking;

  // ——— Голос по описанию ———

  /// Варианты голоса бывают по 10 секунд wav: дольше обычного запроса.
  static const variantTimeout = Duration(seconds: 60);

  /// Можно ли делать голоса по описанию и что сервер делает сейчас. Старый сервер — [DesignInfo.outdated].
  Future<DesignInfo> designInfo() async {
    try {
      final response = await _send(
        () => _client.get(link.design, headers: _headers),
        requestTimeout,
      );
      return DesignInfo.fromJson(_json(response));
    } on VoiceError catch (error) {
      if (error.status == 404) return DesignInfo.outdated;
      rethrow;
    }
  }

  /// Попросить три варианта голоса. [attempt] — «ещё три»: другие варианты того же описания.
  Future<DesignJob> startDesign(String description, {int attempt = 0}) async {
    final response = await _send(
      () => _client.post(
        link.design,
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({'description': description, 'attempt': attempt}),
      ),
      requestTimeout,
    );
    return DesignJob.fromJson(_json(response)) ??
        (throw const VoiceError(VoiceErrorKind.server, detail: 'сервер не принял описание'));
  }

  /// Как идут дела у просьбы.
  Future<DesignJob> designStatus(String job) async {
    final response = await _send(
      () => _client.get(link.designJob(job), headers: _headers),
      requestTimeout,
    );
    return DesignJob.fromJson(_json(response)) ??
        (throw const VoiceError(VoiceErrorKind.server, detail: 'нет такого голоса'));
  }

  /// Звук варианта (wav), чтобы послушать.
  Future<Uint8List> designVariant(String job, int variant) async {
    final response = await _send(
      () => _client.get(link.designJob(job, variant), headers: _headers),
      variantTimeout,
    );
    if (response.bodyBytes.isEmpty) throw const VoiceError(VoiceErrorKind.noSound);
    return response.bodyBytes;
  }

  /// Оставить вариант: он становится голосом сервера с именем [name].
  Future<VoiceInfo> keepDesign(String job, int variant, {required String name}) async {
    final response = await _send(
      () => _client.post(
        link.designJob(job, variant),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({'name': name}),
      ),
      requestTimeout,
    );
    final voice = switch (_json(response)) {
      {
        'voice':
            {'id': final String id, 'name': final String name} && final Map<Object?, Object?> v,
      } =>
        VoiceInfo(
          id: id,
          name: name,
          custom: true,
          about: v['about'] is String ? v['about'] as String : '',
        ),
      _ => null,
    };
    return voice ?? (throw const VoiceError(VoiceErrorKind.server, detail: 'голос не сохранился'));
  }

  /// Убрать голос, сделанный в приложении.
  Future<void> deleteVoice(String id) async {
    await _send(() => _client.delete(link.voice(id), headers: _headers), requestTimeout);
  }

  // ——— Каталог ———

  /// Список каталога, как пришёл с сервера ([Catalog.parse]). `null` — старый сервер, без
  /// каталога.
  Future<String?> catalog() async {
    try {
      final response = await _send(
        () => _client.get(link.catalog, headers: _headers),
        requestTimeout,
      );
      return utf8.decode(response.bodyBytes);
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Книга каталога, как пришла с сервера: приложение хранит копию на диске, чтобы слушать
  /// скачанное и без сервера ([CatalogBook.parse]). `null` — её убрали.
  Future<String?> catalogBook(String id) async {
    try {
      final response = await _send(
        () => _client.get(link.catalogBook(id), headers: _headers),
        variantTimeout,
      );
      return utf8.decode(response.bodyBytes);
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Обложка книги каталога; `null` — её нет.
  Future<Uint8List?> catalogCover(String id) async {
    try {
      final response = await _send(
        () => _client.get(link.catalogCover(id), headers: _headers),
        requestTimeout,
      );
      return response.bodyBytes.isEmpty ? null : response.bodyBytes;
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Звук части главы, озвученной заранее.
  Future<Uint8List> catalogAudio(String id, int chapter, int part) async {
    final response = await _send(
      () => _client.get(link.catalogAudio(id, chapter, part), headers: _headers),
      variantTimeout,
    );
    if (response.bodyBytes.isEmpty) throw const VoiceError(VoiceErrorKind.noSound);
    return response.bodyBytes;
  }

  /// Имя файла в кеше для части главы из каталога. Текст в нём — чтобы исправленная на
  /// сервере фраза не звучала по-старому.
  static String catalogCacheKey(String id, int chapter, int part, String text) =>
      sha256.convert(utf8.encode('catalog|$id|$chapter|$part|$text')).toString();

  // ——— Фигурки за книги ———

  /// Список фигурок, как пришёл с сервера (`BookFigure.parseList`). Какие книги у читателя,
  /// серверу не говорим. `null` — сервер фигурок не знает.
  Future<String?> figures() async {
    try {
      final response = await _send(
        () => _client.get(link.figures, headers: _headers),
        requestTimeout,
      );
      return utf8.decode(response.bodyBytes);
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Картинка фигурки (PNG).
  Future<Uint8List> figurePicture(String id, String hash) async => (await _send(
    () => _client.get(link.figure(id, hash), headers: _headers),
    variantTimeout,
  )).bodyBytes;

  static Object? _json(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  /// Звук одной фразы (mp3 или wav). [book] — книга, с героями которой сервер знаком
  /// ([startCast]): диктор играет реплики героев. [title] — её название для окна сервера.
  Future<Uint8List> speak(
    String text, {
    required String voice,
    String? language,
    String? book,
    String? title,
  }) async {
    final body = <String, String>{'text': text, 'voice': voice};
    final code = VoiceLanguages.code(language);
    if (VoiceLanguages.possible.contains(code)) await _checkLanguage(code!);
    if (code != null) body['language'] = code;
    if (book != null && book.isNotEmpty) body['book'] = book;
    // Только для окна и панели сервера: на звук и кеш не влияет.
    if (title != null && title.isNotEmpty) body['title'] = title;
    final response = await _send(
      () => _client.post(
        link.speak,
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
      speakWait,
      slowIfAlive: true,
    );
    if (response.bodyBytes.isEmpty) throw const VoiceError(VoiceErrorKind.noSound);
    return response.bodyBytes;
  }

  // ——— Музыка по сценам ———

  /// Размечать кусок книги сервер может около минуты, а ещё просыпается.
  static const moodsTimeout = Duration(minutes: 4);

  /// Сцены и настроения куска книги (абзацы [paragraphs]). `null` — этот кусок разметить не вышло.
  /// Сервер без разметки отвечает 404 ([VoiceErrorKind.server]).
  Future<List<MoodScene>?> moods(List<String> paragraphs) async {
    final Object? json;
    try {
      json = _json(
        await _send(
          () => _client.post(
            link.moods,
            headers: {..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'paragraphs': paragraphs}),
          ),
          moodsTimeout,
        ),
      );
    } on VoiceError catch (error) {
      // 502 — нейросеть ответила не то, 400 и 413 — с самим куском что-то не так.
      if (const {400, 413, 502}.contains(error.status)) return null;
      // 503 с кодом `off`: разметка на сервере не настроена, ждать нечего.
      rethrow;
    }
    if (json case {'scenes': final List<Object?> list}) {
      return [
        for (final item in list)
          if (item case {'from': final int from, 'mood': final Object? name})
            if (Mood.byName(name) case final mood?) (from: from, mood: mood),
      ];
    }
    return null;
  }

  // ——— Интонации заранее ———

  /// Расставить интонации в частях книги [parts] (теми же частями их потом просит [speak]):
  /// решения остаются на сервере. Сервер, который этого не умеет, отвечает 404; нейросеть ещё
  /// загружается — [VoiceErrorKind.starting].
  Future<void> prepareMarks(List<String> parts, {String? language, required String book}) => _send(
    () => _client.post(
      link.marks,
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'parts': parts, 'language': ?VoiceLanguages.code(language), 'book': book}),
    ),
    moodsTimeout,
  );

  // ——— Главы заранее ———

  /// Попросить озвучить главы заранее. `null` — этот сервер заказов не берёт (старый или
  /// общий): приложение озвучит главы само, фраза за фразой. [ref] — номер просьбы: повтор
  /// с тем же номером новый заказ не заводит.
  Future<BookOrder?> addOrder({
    required String ref,
    required String book,
    required String title,
    String? author,
    required String voice,
    String? language,
    required List<OrderChapter> chapters,
  }) => _order(
    () => _client.post(
      link.orders,
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'ref': ref,
        'book': book,
        'title': title,
        'author': ?author,
        'voice': voice,
        'language': ?VoiceLanguages.code(language),
        'chapters': [
          for (final c in chapters)
            {
              'index': c.index,
              'title': c.title,
              'parts': [
                for (final MapEntry(:key, :value) in c.parts.entries) {'key': key, 'text': value},
              ],
            },
        ],
      }),
    ),
    // Текст целой книги — мегабайты.
    variantTimeout,
  );

  /// Как идёт заказ; `null` — сервер о нём не знает.
  Future<BookOrder?> order(String id) =>
      _order(() => _client.get(link.order(id), headers: _headers), requestTimeout);

  /// Части [keys] уже на устройстве: сервер стирает их звук, а неозвученные не озвучивает.
  Future<BookOrder?> orderHave(String id, List<String> keys) => _order(
    () => _client.post(
      link.order(id, 'have'),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'keys': keys}),
    ),
    requestTimeout,
  );

  Future<BookOrder?> _order(Future<http.Response> Function() request, Duration timeout) async {
    try {
      return BookOrder.fromJson(_json(await _send(request, timeout))) ??
          (throw const VoiceError(VoiceErrorKind.server, detail: 'сервер не принял заказ'));
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Звук озвученной части.
  Future<Uint8List> orderAudio(String id, String key) async {
    final response = await _send(
      () => _client.get(link.order(id, 'audio/$key'), headers: _headers),
      variantTimeout,
    );
    if (response.bodyBytes.isEmpty) throw const VoiceError(VoiceErrorKind.noSound);
    return response.bodyBytes;
  }

  /// Отменить заказ.
  Future<void> cancelOrder(String id) async {
    try {
      await _send(() => _client.delete(link.order(id), headers: _headers), requestTimeout);
    } on VoiceError catch (error) {
      if (error.status != 404) rethrow;
    }
  }

  // ——— Герои книги ———

  /// Что сервер знает о героях книги и сыграны ли они диктором [voice]; `null` — с книгой
  /// ещё не знакомился (или сервер старый).
  Future<BookCast?> bookCast(String book, {String? voice}) async {
    try {
      final response = await _send(
        () => _client.get(link.cast(book, voice: voice), headers: _headers),
        requestTimeout,
      );
      return BookCast.fromJson(_json(response));
    } on VoiceError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  /// Отправить текст книги, чтобы сервер познакомился с героями, а диктор [voice] научился
  /// их играть. [again] — заново, даже если уже знаком.
  Future<BookCast> startCast(
    String book, {
    required String title,
    required List<String> chapters,
    String? author,
    String? voice,
    bool again = false,
  }) async {
    final response = await _send(
      () => _client.post(
        link.cast(book),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': title,
          // По названию и автору сервер находит статьи о книге: ударения в именах героев.
          'author': ?author,
          'chapters': [
            for (final text in chapters) {'text': text},
          ],
          'voice': ?voice,
          'again': again,
        }),
      ),
      // Текст целой книги — мегабайты: отправка дольше обычного запроса.
      variantTimeout,
    );
    return BookCast.fromJson(_json(response)) ??
        (throw const VoiceError(VoiceErrorKind.server, detail: 'сервер не принял книгу'));
  }

  /// Сервер жив. Ключ шлём и сюда: спящий сервер посредник будит только для своих.
  Future<bool> isAlive() async {
    try {
      await _send(() => _client.get(link.health, headers: _headers), requestTimeout);
      return true;
    } on VoiceError {
      return false;
    }
  }

  /// Сервер жив и его модель озвучки отвечает: `/health` без `"ready": false`.
  /// Модель может запускаться заново (например, после голоса по описанию), а сам сервер
  /// уже на связи: тогда к нему рано возвращаться.
  Future<bool> isReady() async {
    try {
      final response = await _send(
        () => _client.get(link.health, headers: _headers),
        requestTimeout,
      );
      return switch (_json(response)) {
        {'ready': false} => false,
        _ => true,
      };
    } on VoiceError {
      return false;
    }
  }

  /// Имя файла в кеше: от сервера, голоса, языка и текста. Другой голос — другая озвучка.
  /// Ключ кеша фразы. [book] и [cast] (`BookCast.version`) — только когда диктор уже играет
  /// героев книги: научился играть ещё одного — фразы дальше озвучиваются заново, а кеш без
  /// героев остаётся прежним. [BookCast.oneVoice] — книга одним голосом: заново озвучиваются
  /// только части с репликами, раньше они могли звучать по-другому.
  String cacheKey(
    String text, {
    required String voice,
    String? language,
    String? book,
    String cast = '',
  }) {
    final code = VoiceLanguages.code(language) ?? '';
    final host = link.baseUrl.hasPort
        ? '${link.baseUrl.host}:${link.baseUrl.port}'
        : link.baseUrl.host;
    final heroes = cast == BookCast.oneVoice
        ? (_speech.hasMatch(text) ? '|one' : '')
        : book != null && cast.isNotEmpty
        ? '|cast:$book:$cast'
        : '';
    return sha256.convert(utf8.encode('lumen|$host|$voice|$code|$text$heroes')).toString();
  }

  /// Реплика: тире в начале части или кавычки (сервер делит так же, `scripts/dialogue.py`).
  static final _speech = RegExp(r'^\s*[—–-]|«');

  void close() => _client.close();

  Map<String, String> get _headers => {
    if (link.key != null) 'Authorization': 'Bearer ${link.key}',
    // Слушателю незачем называть себя: общий сервер не получает ни почты, ни имени устройства.
    if (!link.isListener) ..._introduction,
  };

  static Map<String, String> get _introduction => {
    if (device case final d?) ...{
      'X-Lumen-Device': Uri.encodeComponent(d.name),
      'X-Lumen-Device-Id': Uri.encodeComponent(d.id),
    },
    if (account case final a?) ...{
      'X-Lumen-User': Uri.encodeComponent(a.email),
      if (a.name.isNotEmpty) 'X-Lumen-User-Name': Uri.encodeComponent(a.name),
    },
  };

  Future<http.Response> _send(
    Future<http.Response> Function() request,
    Duration timeout, {
    bool slowIfAlive = false,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      if (slowIfAlive && await _answers()) throw const VoiceError(VoiceErrorKind.slow);
      throw await _unreachable();
    } on SocketException {
      throw await _unreachable();
    } on http.ClientException {
      throw await _unreachable();
    } on HandshakeException {
      throw const VoiceError(VoiceErrorKind.notResponding);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw parseError(response.statusCode, response.bodyBytes);
    }
    return response;
  }

  /// Сервер отвечает на `/health` за несколько секунд: он на связи, просто занят.
  Future<bool> _answers() async {
    try {
      final response = await _client
          .get(link.health, headers: _headers)
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Не дозвонились: нет сети вообще или молчит сам сервер.
  Future<VoiceError> _unreachable() async {
    final online = await _isOnline().catchError((_) => false);
    return VoiceError(online ? VoiceErrorKind.notResponding : VoiceErrorKind.noInternet);
  }

  static VoiceError parseError(int status, List<int> body) {
    var detail = '';
    var code = '';
    var stopped = false;
    try {
      final json = jsonDecode(utf8.decode(body, allowMalformed: true));
      if (json is Map && json['error'] is String) detail = json['error'] as String;
      if (json is Map && json['code'] is String) code = json['code'] as String;
      if (json is Map) stopped = json['stopped'] == true;
    } on FormatException {
      // Не JSON: текст ошибки не нужен.
    }
    return switch (status) {
      402 when code == 'book' => VoiceError(VoiceErrorKind.book, status: status, detail: detail),
      402 when code == 'limit' => VoiceError(VoiceErrorKind.limit, status: status, detail: detail),
      // Чужой 402 — не про часы слушателя: так RunPod отвечает, когда кончился баланс.
      402 => VoiceError(VoiceErrorKind.paused, status: status, detail: detail),
      // Сервер работает, а этой возможности у него нет: само не пройдёт.
      503 when code == 'off' => VoiceError(VoiceErrorKind.server, status: status, detail: detail),
      503 when code == 'paused' => VoiceError(
        VoiceErrorKind.paused,
        status: status,
        detail: detail,
        stopped: stopped,
      ),
      403 when code == 'blocked' => VoiceError(
        VoiceErrorKind.blocked,
        status: status,
        detail: detail,
      ),
      401 || 403 => VoiceError(VoiceErrorKind.wrongKey, status: status, detail: detail),
      502 || 503 || 504 => VoiceError(VoiceErrorKind.starting, status: status, detail: detail),
      _ => VoiceError(VoiceErrorKind.server, status: status, detail: detail),
    };
  }

  /// Есть ли интернет: удаётся ли узнать адрес хотя бы одного общеизвестного сайта.
  /// Ничего о пользователе не отправляется, только DNS-запрос.
  static Future<bool> _probeInternet() async {
    for (final host in const ['one.one.one.one', 'dns.google']) {
      try {
        final found = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
        if (found.isNotEmpty) return true;
      } catch (_) {
        // Пробуем следующий.
      }
    }
    return false;
  }
}
