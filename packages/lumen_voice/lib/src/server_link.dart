/// Адрес сервера голоса и ключ из ссылки окна сервера `https://…/#key=…`.
/// Ключ потом кладётся только в защищённое хранилище системы.
final class ServerLink {
  const ServerLink({required this.baseUrl, this.key});

  final Uri baseUrl;
  final String? key;

  /// Вход обычного слушателя: свой токен вместо ключа сервера, лимит часов считает посредник
  /// (lumen-voice-server, docs/ACCOUNTS.md). Голоса на сервере общие, менять их он не может.
  bool get isListener => key?.startsWith('lu_') ?? false;

  /// Разбирает то, что пользователь вставил: ссылку с ключом или просто адрес.
  /// Возвращает `null`, если это не http(s)-адрес.
  static ServerLink? parse(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http')) || uri.host.isEmpty) {
      return null;
    }
    final fragment = Uri.splitQueryString(uri.fragment);
    final key = fragment['key']?.trim();
    final path = uri.path.endsWith('/') ? uri.path.substring(0, uri.path.length - 1) : uri.path;
    return ServerLink(
      baseUrl: uri.replace(path: path, fragment: null, query: null).removeFragment(),
      key: (key == null || key.isEmpty) ? null : key,
    );
  }

  Uri get voices => _at('/v1/voices');
  Uri get speak => _at('/v1/speak');
  Uri get health => _at('/health');

  /// Голос по описанию: `GET` — можно ли и что делается, `POST` — сделать.
  Uri get design => _at('/v1/voices/design');

  /// Состояние одной просьбы; с [variant] — звук варианта (`GET`) или «оставить» (`POST`).
  Uri designJob(String job, [int? variant]) =>
      _at('/v1/voices/design/$job${variant == null ? '' : '/$variant'}');

  /// Один голос сервера (`DELETE` убирает сделанный в приложении).
  Uri voice(String id) => _at('/v1/voices/$id');

  /// Герои книги: `GET` — что сервер о них знает (и сыграны ли они диктором [voice]),
  /// `POST` — познакомиться по тексту.
  Uri cast(String book, {String? voice}) {
    final at = _at('/v1/books/${Uri.encodeComponent(book)}/cast');
    return voice == null ? at : at.replace(queryParameters: {'voice': voice});
  }

  /// Настроение сцен в куске книги: под него подбирается музыка.
  Uri get moods => _at('/v1/moods');

  /// Интонации для голоса заранее.
  Uri get marks => _at('/v1/marks');

  /// Каталог: книги, озвученные на сервере заранее.
  Uri get catalog => _at('/v1/catalog');

  /// Книга каталога: карточка, текст по главам и что озвучено.
  Uri catalogBook(String id) => _at('/v1/catalog/${Uri.encodeComponent(id)}');

  Uri catalogCover(String id) => _at('/v1/catalog/${Uri.encodeComponent(id)}/cover');

  /// Звук части [part] главы [chapter].
  Uri catalogAudio(String id, int chapter, int part) =>
      _at('/v1/catalog/${Uri.encodeComponent(id)}/audio/$chapter/$part');

  /// Фигурки за прочитанные книги: весь список и картинка одной из них.
  Uri get figures => _at('/v1/figures');
  Uri figure(String id, String hash) => _at('/v1/figures/$id/$hash');

  /// Заказы «озвучить главы заранее»: `POST` — новый.
  Uri get orders => _at('/v1/orders');

  /// Один заказ: `GET` — состояние, `DELETE` — отменить; `have` — что уже забрали.
  Uri order(String id, [String? what]) =>
      _at('/v1/orders/${Uri.encodeComponent(id)}${what == null ? '' : '/$what'}');

  Uri _at(String path) => baseUrl.replace(path: '${baseUrl.path}$path');
}
