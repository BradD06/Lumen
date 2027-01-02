import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_sync/lumen_sync.dart';

import '../figures/book_figures.dart';
import '../narration/book_marking.dart';
import '../narration/cloud_voice.dart';
import '../narration/prefs.dart';
import 'cloud_account.dart';

/// Что сейчас с синхронизацией.
enum SyncPhase { off, syncing, done, offline, failed }

/// Синхронизация устройств (Брэд, 14.12.2026): вход через Google (позже Apple ID),
/// данные лежат в облаке самого пользователя. Синхронизирует при запуске, когда
/// приложение уходит в фон или возвращается, раз в 5 минут и через 15 с после
/// изменений в библиотеке или на полках.
class SyncController extends ChangeNotifier with WidgetsBindingObserver {
  SyncController({
    required this.store,
    required this.prefs,
    required this.folder,
    this.onSettingsChanged,
    this.cloudVoice,
    List<CloudAccount>? accounts,
  }) : accounts = accounts ?? [GoogleAccount(), AppleAccount()];

  final BookStore store;
  final Prefs prefs;

  /// Папка приложения: там состояние после прошлой синхронизации.
  final String folder;

  /// Настройки пришли с другого устройства: экранам перечитать их.
  final VoidCallback? onSettingsChanged;
  final List<CloudAccount> accounts;

  /// Озвученные главы: идут следом за библиотекой, своим чередом (это сотни мегабайт).
  final CloudVoice? cloudVoice;

  static const _providerKey = 'sync.provider';
  static const _lastKey = 'sync.last';

  /// Вход выполнен, но библиотека с других устройств ещё ни разу не приходила.
  static bool firstSyncAhead(Prefs prefs) =>
      CloudProvider.byName(prefs.getString(_providerKey)) != null &&
      (prefs.getString(_lastKey) ?? '').isEmpty;
  static const _deviceKey = 'sync.device';

  /// Аватарка профиля: имя картинки (сама картинка уходит в облако вместе с настройкой).
  static const avatarKey = 'profile.avatar';

  /// Какие настройки ходят между устройствами. Сервер голоса и его ключ — нет:
  /// ключ живёт только в защищённом хранилище этого устройства.
  static const syncedPrefs = {
    'narration.speed',
    'narration.voice',
    'narration.voiceName',
    'narration.music',
    'narration.musicVolume',
    'narration.musicTrack',
    'narration.voiceVolume',
    'reader.music',
    'voices.favorites',
    'voices.recents',
    'reader.page.theme',
    'reader.page.font',
    'reader.page.size',
    'reader.page.density',
    'reader.page.justify',
    'reader.page.width',
    'reader.page.margin',
    'reader.page.columns',
    'reader.page.light',
    'library.view',
    avatarKey,
  };
  static const syncedPrefixes = [BookMarking.prefix, BookFigures.prefix];

  CloudAccount? _account;
  CloudUser? _user;
  SyncPhase _phase = SyncPhase.off;
  String? _error;
  SyncReport? _report;
  Timer? _timer;
  Timer? _soon;
  bool _again = false;
  final _subscriptions = <StreamSubscription<Object?>>[];

  CloudProvider? get provider => _account?.provider;
  CloudUser? get user => _user;
  SyncPhase get phase => _phase;

  /// Почему не получилось (для экрана).
  String? get error => _error;
  SyncReport? get lastReport => _report;
  bool get signedIn => _user != null;

  /// В прошлый раз был вход: он восстанавливается или восстановится, когда появится сеть.
  bool get remembered => CloudProvider.byName(prefs.getString(_providerKey)) != null;

  DateTime? get lastSync => DateTime.tryParse(prefs.getString(_lastKey) ?? '');

  /// Подтверждение входа Google для аккаунта Lumen.
  Future<String?> idToken() async => _account?.idToken();

  CloudAccount accountFor(CloudProvider p) => accounts.firstWhere((a) => a.provider == p);

  String get _deviceId {
    final saved = prefs.getString(_deviceKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final random = Random.secure();
    final id = List.generate(12, (_) => random.nextInt(36).toRadixString(36)).join();
    prefs.setString(_deviceKey, id);
    return id;
  }

  /// Вспомнить вход с прошлого раза и сразу синхронизировать.
  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    final provider = CloudProvider.byName(prefs.getString(_providerKey));
    if (provider == null) return;
    final account = accountFor(provider);
    try {
      final user = await account.restore();
      if (user == null) return;
      _account = account;
      _user = user;
      _begin();
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<String?> signIn(CloudProvider provider) async {
    final account = accountFor(provider);
    try {
      final user = await account.signIn();
      _account = account;
      _user = user;
      prefs.setString(_providerKey, provider.name);
      _begin();
      return null;
    } on SyncRemoteException catch (e) {
      return e.message;
    } on Object catch (e) {
      return 'Не получилось войти: $e';
    }
  }

  Future<void> signOut() async {
    _stop();
    unawaited(cloudVoice?.signedOut());
    final account = _account;
    _account = null;
    _user = null;
    _phase = SyncPhase.off;
    _error = null;
    prefs.setString(_providerKey, '');
    notifyListeners();
    try {
      await account?.signOut();
    } on Object {
      // Выход на устройстве уже случился.
    }
  }

  /// Стереть всё, что Lumen хранит в облаке пользователя, и выйти. Книги на устройстве
  /// остаются. `null` — получилось, иначе что пошло не так.
  Future<String?> deleteCloud() async {
    final account = _account;
    final user = _user;
    if (account == null || user == null) return 'Вход не выполнен';
    // Чтобы синхронизация не записала данные снова, пока они удаляются.
    _stop();
    _again = false;
    await _current;
    await cloudVoice?.signedOut();
    try {
      final remote = account.remote();
      for (final name in await remote.list()) {
        await remote.delete(name);
      }
      final base = _baseFile(account, user);
      if (await base.exists()) await base.delete();
    } on Object catch (e) {
      _begin();
      return e is SyncRemoteException ? e.message : 'Не получилось удалить: $e';
    }
    await signOut();
    prefs.setString(_lastKey, '');
    return null;
  }

  File _baseFile(CloudAccount account, CloudUser user) => File(
    '$folder${Platform.pathSeparator}sync${Platform.pathSeparator}'
    '${account.provider.name}-${user.id}.gz',
  );

  void _begin() {
    _stop();
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => unawaited(syncNow()));
    _subscriptions
      ..add(store.watchBooks().skip(1).listen((_) => syncSoon()))
      ..add(store.watchShelves().skip(1).listen((_) => syncSoon()))
      ..add(store.watchLooks().skip(1).listen((_) => syncSoon()));
    notifyListeners();
    unawaited(syncNow());
  }

  void _stop() {
    _timer?.cancel();
    _soon?.cancel();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
  }

  /// Синхронизировать чуть позже: несколько изменений подряд — одна синхронизация.
  void syncSoon() {
    if (!signedIn) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 15), () => unawaited(syncNow()));
  }

  /// Синхронизировать сейчас. Если уже идёт — ещё раз сразу после неё; будущее
  /// завершается, когда закончатся обе.
  Future<void> syncNow() {
    if (_account == null || _user == null) return Future.value();
    final running = _current;
    if (running != null) {
      _again = true;
      return running;
    }
    return _current = _loop().whenComplete(() => _current = null);
  }

  Future<void>? _current;

  Future<void> _loop() async {
    do {
      _again = false;
      await _once();
    } while (_again && signedIn);
  }

  Future<void> _once() async {
    final account = _account;
    final user = _user;
    if (account == null || user == null) return;
    _phase = SyncPhase.syncing;
    notifyListeners();
    try {
      final settings = _PrefsSettings(prefs, onSettingsChanged);
      _report = await LibrarySync(
        store: store,
        remote: account.remote(),
        settings: settings,
        deviceId: _deviceId,
        baseFile: _baseFile(account, user),
        pictureSettings: const {avatarKey},
      ).run();
      settings.flush();
      final fresh = account.user;
      if (identical(account, _account) && fresh?.id == _user?.id) _user = fresh ?? _user;
      prefs.setString(_lastKey, DateTime.now().toIso8601String());
      _phase = SyncPhase.done;
      _error = null;
      if (identical(account, _account)) {
        unawaited(
          cloudVoice?.synced(
            account.remote(),
            account: '${account.provider.name}-${user.id}',
            deletedBooks: _report!.deletedBooks,
          ),
        );
      }
    } on Object catch (e) {
      _fail(e);
    } finally {
      notifyListeners();
    }
  }

  void _fail(Object e) {
    if (e is SyncRemoteException && e.signedOut) {
      _user = null;
      _stop();
      _phase = SyncPhase.failed;
      _error = 'Нужно войти ещё раз';
    } else if (e is SyncRemoteException && e.offline) {
      _phase = SyncPhase.offline;
      _error = 'Нет связи с облаком, попробую позже';
    } else {
      _phase = SyncPhase.failed;
      _error = e is SyncRemoteException ? e.message : 'Ошибка: $e';
      debugPrint('Синхронизация: $e');
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Уходя в фон — отдать своё; возвращаясь — забрать чужое.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.resumed) {
      unawaited(syncNow());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }
}

/// Настройки приложения для синхронизации: только из списка `SyncController.syncedPrefs`.
final class _PrefsSettings implements SyncSettings {
  _PrefsSettings(this._prefs, this._changed);

  final Prefs _prefs;
  final VoidCallback? _changed;
  bool _dirty = false;

  static bool synced(String key) =>
      SyncController.syncedPrefs.contains(key) || SyncController.syncedPrefixes.any(key.startsWith);

  @override
  Map<String, Object> read() => {
    for (final key in _prefs.keys)
      if (synced(key))
        if (_prefs.get(key) case final Object v when v is String || v is num || v is bool) key: v,
  };

  @override
  void write(Map<String, Object> changes) {
    for (final MapEntry(:key, :value) in changes.entries) {
      if (!synced(key)) continue;
      switch (value) {
        case final String v:
          _prefs.setString(key, v);
        case final bool v:
          _prefs.setBool(key, v);
        case final num v:
          _prefs.setDouble(key, v.toDouble());
      }
      _dirty = true;
    }
  }

  void flush() {
    if (_dirty) _changed?.call();
  }
}
