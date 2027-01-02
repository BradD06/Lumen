import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:lumen_voice/lumen_voice.dart';

import '../narration/narration_controller.dart';
import 'account_client.dart';
import 'purchases.dart';

/// Аккаунт слушателя Lumen (Брэд, 23.12.2026): 5 часов озвучки в месяц бесплатно, дальше
/// подписка или подарочный ключ. Заводится сам при первом запуске, без почты и пароля;
/// вход через Google соединяет устройства. Лимит считает сервер, здесь его только показывают.
class AccountController extends ChangeNotifier with WidgetsBindingObserver {
  AccountController({
    required this.client,
    required this.secrets,
    required this.narration,
    required this.purchases,
    this.linkGoogle = true,
    this.giftKeys = true,
    this.retryEvery = const Duration(seconds: 30),
  });

  final AccountClient client;
  final SecretStore secrets;
  final NarrationController narration;
  final Purchases purchases;

  /// Соединять ли аккаунт с Google после входа для синхронизации.
  final bool linkGoogle;

  /// Есть ли в этой сборке поле подарочного ключа.
  final bool giftKeys;
  final Duration retryEvery;

  static const tokenName = 'lumen.account.token';
  static const deviceName = 'lumen.account.device';

  LumenAccount? _account;

  /// `null` — ещё не дозвонились (первый запуск без интернета).
  LumenAccount? get account => _account;

  String? _price;

  /// Цена из магазина; `null` — подписку здесь пока не купить.
  String? get price => _price;

  /// Цены книг каталога в магазине; `null` — по отдельности книгу не купить.
  final _bookPrices = <String, String?>{};
  String? bookPrice(String id) => _bookPrices[id];

  /// Узнать цену книги, когда открыли её страницу.
  Future<void> findBookPrice(String id) async {
    if (!purchases.supported || _bookPrices[id] != null) return;
    _bookPrices[id] = await purchases.bookPrice(id);
    _changed();
  }

  bool _buying = false;
  bool get buying => _buying;

  /// Чем кончилась последняя покупка или восстановление (для экрана подписки).
  String? get storeMessage => _storeMessage;
  String? _storeMessage;

  String? _token;
  Timer? _retry;
  bool _closed = false;
  bool _wasPlaying = false;
  Future<void>? _opening;
  DateTime _refreshed = DateTime(0);

  /// Покупки, которые посредник ещё не подтвердил (не было связи).
  final _unconfirmed = <StorePurchase>[];

  Future<void> start() async {
    narration.expectBuiltIn();
    WidgetsBinding.instance.addObserver(this);
    narration.addListener(_narrationChanged);
    if (purchases.supported) {
      purchases.listen(_confirm, (error) {
        _buying = false;
        _storeMessage = error;
        _changed();
      });
    }
    await _open();
    if (purchases.supported) {
      _price = await purchases.price();
      _changed();
    }
  }

  /// Вспомнить вход или завести новый; без связи — повторять, пока не выйдет.
  Future<void> _open() => _opening ??= _openOnce().whenComplete(() => _opening = null);

  Future<void> _openOnce() async {
    _retry?.cancel();
    try {
      _token ??= await secrets.read(tokenName);
      if (_token case final token?) {
        // Голос не ждёт ответа: токен уже есть.
        unawaited(narration.setBuiltIn(client.voiceLink(token)));
        try {
          _set(await client.status(token));
          return;
        } on AccountException catch (e) {
          if (e.status != 401) rethrow;
          // Аккаунт удалён на другом устройстве: заводим новый.
        }
      }
      final (token, account) = await client.create(await _device());
      await secrets.write(tokenName, token);
      if (_closed) return;
      _token = token;
      _linkedGoogle = null;
      unawaited(narration.setBuiltIn(client.voiceLink(token)));
      _set(account);
    } on Object catch (e) {
      debugPrint('Аккаунт Lumen: $e');
      if (_token == null) {
        narration.expectBuiltIn(const VoiceError(VoiceErrorKind.notResponding));
      }
      if (!_closed) _retry = Timer(retryEvery, () => unawaited(_open()));
    }
  }

  /// Номер установки: переустановка и новый аккаунт не дают вторых бесплатных часов.
  Future<String> _device() async {
    final saved = await secrets.read(deviceName);
    if (saved != null) return saved;
    final random = Random.secure();
    final id = List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
    await secrets.write(deviceName, id);
    return id;
  }

  void _set(LumenAccount account) {
    final exhausted = _account?.exhausted ?? false;
    _account = account;
    _refreshed = DateTime.now();
    if (account.unlimited || exhausted && !account.exhausted) narration.limitLifted();
    _changed();
    if (_unconfirmed.isNotEmpty) {
      final waiting = [..._unconfirmed];
      _unconfirmed.clear();
      waiting.forEach(_confirm);
    }
    unawaited(_link());
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  /// Спросить, сколько часов осталось.
  Future<void> refresh() => _open();

  void _narrationChanged() {
    final playing = narration.state.playing;
    final stopped = _wasPlaying && !playing;
    _wasPlaying = playing;
    final limited = narration.state.fallback?.kind == VoiceErrorKind.limit;
    final expired =
        narration.onBuiltIn && narration.state.fallback?.kind == VoiceErrorKind.wrongKey;
    if (stopped && (limited || expired || _older(const Duration(seconds: 30)))) {
      unawaited(refresh());
    }
  }

  bool _older(Duration age) => DateTime.now().difference(_refreshed) > age;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _older(const Duration(minutes: 1))) {
      unawaited(refresh());
    }
  }

  // ——— Google ———

  ({String id, Future<String?> Function() idToken})? _google;
  String? _googleId;
  String? _linkedGoogle;
  bool _linking = false;

  /// Кто вошёл через Google для синхронизации; `null` — никто. Выход аккаунт не меняет.
  void googleChanged(String? id, Future<String?> Function() idToken) {
    if (id == _googleId) return;
    _googleId = id;
    _google = id == null ? null : (id: id, idToken: idToken);
    unawaited(_link());
  }

  Future<void> _link() async {
    final google = _google;
    final token = _token;
    if (!linkGoogle || google == null || token == null || _account == null) return;
    if (_linking || _linkedGoogle == google.id) return;
    _linking = true;
    try {
      final idToken = await google.idToken();
      if (idToken == null) return;
      final account = await client.linkGoogle(token, idToken);
      _linkedGoogle = google.id;
      _set(account);
    } on Object catch (e) {
      // Попробует снова, когда обновится аккаунт.
      debugPrint('Аккаунт Lumen и Google: $e');
    } finally {
      _linking = false;
    }
  }

  // ——— Ключ, покупки, удаление ———

  /// Ввести подарочный ключ. `null` — получилось, иначе что не так.
  Future<String?> redeem(String key) async {
    final token = _token;
    if (token == null) return _offline;
    try {
      _set(await client.redeem(token, key));
      return null;
    } on AccountException catch (e) {
      return e.message;
    }
  }

  static const _offline = 'Нет связи с Lumen. Проверьте интернет и попробуйте ещё раз';

  Future<void> buy() => _shop(purchases.buy);

  Future<void> buyBook(String id) => _shop(() => purchases.buyBook(id));

  Future<void> restore() async {
    await _shop(purchases.restore);
    // Магазин молчит, когда восстанавливать нечего.
    await Future<void>.delayed(const Duration(seconds: 4));
    if (!_buying) return;
    _buying = false;
    _storeMessage = 'Покупок не нашлось';
    _changed();
  }

  Future<void> _shop(Future<void> Function() action) async {
    _buying = true;
    _storeMessage = null;
    _changed();
    try {
      await action();
    } on Object catch (e) {
      debugPrint('Магазин: $e');
      _buying = false;
      _storeMessage = 'Магазин не ответил. Попробуйте позже';
      _changed();
    }
  }

  Future<void> _confirm(StorePurchase purchase) async {
    final token = _token;
    if (token == null) {
      _unconfirmed.add(purchase);
      return;
    }
    try {
      final account = purchase.apple
          ? await client.applePurchase(token, purchase.proof)
          : await client.googlePurchase(token, purchase.proof, purchase.product);
      await purchase.finish();
      _storeMessage = purchase.product != AppStorePurchases.product
          ? 'Книга ваша навсегда'
          : account.plan == Plan.subscription
          ? 'Подписка работает'
          : null;
      _buying = false;
      _set(account);
      unawaited(narration.catalog.refresh());
    } on AccountException catch (e) {
      // Деньги не теряются: не подтверждённую покупку магазин пришлёт снова.
      if (e.isTemporary) _unconfirmed.add(purchase);
      _storeMessage = e.isTemporary
          ? 'Оплата прошла, доступ откроется, когда появится связь'
          : e.message;
      _buying = false;
      _changed();
    }
  }

  /// Удалить аккаунт Lumen на сервере; приложение сразу заводит новый, пустой.
  /// `null` — получилось.
  Future<String?> delete() async {
    final token = _token;
    if (token == null) return _offline;
    try {
      await client.delete(token);
    } on AccountException catch (e) {
      if (e.status != 401) return e.message;
    }
    await secrets.delete(tokenName);
    _token = null;
    _account = null;
    // Удалённый аккаунт сам с Google не соединяется заново: только после нового входа.
    _google = null;
    _changed();
    await _open();
    return null;
  }

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    narration.removeListener(_narrationChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Даёт экранам аккаунт; в тестах его нет (`null`).
class AccountScope extends InheritedNotifier<AccountController> {
  const AccountScope({super.key, required AccountController? controller, required super.child})
    : super(notifier: controller);

  static AccountController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccountScope>()?.notifier;
}
