import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:lumen_sync/lumen_sync.dart';
import 'package:url_launcher/url_launcher.dart';

import 'sync_config.dart';

/// Через что синхронизироваться.
enum CloudProvider {
  google('Google', 'Google Drive'),
  apple('Apple ID', 'iCloud');

  const CloudProvider(this.title, this.storage);

  final String title;

  /// Где лежат данные.
  final String storage;

  static CloudProvider? byName(String? name) {
    for (final p in values) {
      if (p.name == name) return p;
    }
    return null;
  }
}

/// Аккаунт облака: вход, выход и папка для файлов синхронизации.
abstract interface class CloudAccount {
  CloudProvider get provider;

  /// Можно ли войти на этом устройстве; если нет — [unavailableReason].
  bool get available;
  String? get unavailableReason;

  /// Вход с прошлого раза, без окон; `null` — не входили.
  Future<CloudUser?> restore();

  /// Кто вошёл сейчас: имя и фото могут обновиться при работе с облаком.
  CloudUser? get user;

  /// Войти (открывает окно или браузер).
  Future<CloudUser> signIn();
  Future<void> signOut();

  /// Подтверждение входа для аккаунта Lumen (`AccountController`); `null` — не выдали.
  Future<String?> idToken();

  /// Папка синхронизации; только после входа.
  SyncRemote remote();
}

/// Защищённое хранилище системы для входа (как ключ сервера голоса).
final class _SecureVault implements TokenVault {
  _SecureVault(this.key);

  final String key;

  static final _storage = Platform.isMacOS
      ? const FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false))
      : const FlutterSecureStorage(
          iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
        );

  @override
  Future<String?> read() => _storage.read(key: key);

  @override
  Future<void> write(String? value) =>
      value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);
}

/// Google: на Mac и Windows — через браузер (`GoogleDesktopAuth`),
/// на iPhone и Android — системным окном входа Google (`google_sign_in`).
final class GoogleAccount implements CloudAccount {
  GoogleAccount();

  static bool get _desktop => Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  @override
  CloudProvider get provider => CloudProvider.google;

  @override
  bool get available => unavailableReason == null;

  @override
  String? get unavailableReason {
    final ready = _desktop
        ? SyncConfig.googleDesktopClientId.isNotEmpty && SyncConfig.googleDesktopSecret.isNotEmpty
        : Platform.isIOS
        ? SyncConfig.googleIosClientId.isNotEmpty
        : SyncConfig.googleWebClientId.isNotEmpty;
    return ready ? null : 'Вход через Google ещё не настроен в этой сборке';
  }

  late final _desktopAuth = GoogleDesktopAuth(
    clientId: SyncConfig.googleDesktopClientId,
    clientSecret: SyncConfig.googleDesktopSecret,
    openUrl: (url) async {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw const SyncRemoteException('Не открылся браузер');
      }
    },
    vault: _SecureVault('sync.google'),
  );

  GoogleSignInAccount? _account;
  Future<void>? _init;

  Future<void> _initMobile() => _init ??= GoogleSignIn.instance.initialize(
    clientId: Platform.isIOS ? SyncConfig.googleIosClientId : null,
    serverClientId: Platform.isAndroid ? SyncConfig.googleWebClientId : null,
  );

  static CloudUser _userOf(GoogleSignInAccount a) =>
      CloudUser(id: a.id, email: a.email, name: a.displayName, photo: a.photoUrl);

  @override
  CloudUser? get user {
    if (_desktop) return available ? _desktopAuth.user : null;
    final account = _account;
    return account == null ? null : _userOf(account);
  }

  @override
  Future<CloudUser?> restore() async {
    if (!available) return null;
    if (_desktop) return _desktopAuth.restore();
    await _initMobile();
    final account = await GoogleSignIn.instance.attemptLightweightAuthentication();
    _account = account;
    return account == null ? null : _userOf(account);
  }

  @override
  Future<CloudUser> signIn() async {
    if (_desktop) return _desktopAuth.signIn();
    await _initMobile();
    try {
      final account = await GoogleSignIn.instance.authenticate(scopeHint: [driveAppDataScope]);
      // Права на папку приложения спрашиваются сразу, пока человек у экрана.
      await account.authorizationClient.authorizeScopes([driveAppDataScope]);
      _account = account;
      return _userOf(account);
    } on GoogleSignInException catch (e) {
      throw SyncRemoteException(
        e.code == GoogleSignInExceptionCode.canceled
            ? 'Вход отменён'
            : 'Google не пустил: ${e.description ?? e.code.name}',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (_desktop) return _desktopAuth.signOut();
    _account = null;
    await _initMobile();
    await GoogleSignIn.instance.disconnect();
  }

  Future<String> _accessToken() async {
    if (_desktop) return _desktopAuth.accessToken();
    final account = _account;
    if (account == null) throw const SyncRemoteException('Не выполнен вход', signedOut: true);
    final auth = await account.authorizationClient.authorizationForScopes([driveAppDataScope]);
    if (auth == null) {
      throw const SyncRemoteException('Google просит войти ещё раз', signedOut: true);
    }
    return auth.accessToken;
  }

  @override
  Future<String?> idToken() async =>
      _desktop ? _desktopAuth.idToken() : _account?.authentication.idToken;

  @override
  SyncRemote remote() => DriveRemote(accessToken: _accessToken);
}

/// Apple ID и iCloud — заготовка, выключена до платного аккаунта разработчика Apple.
///
/// Когда включим: вход «Sign in with Apple» (пакет `sign_in_with_apple`) и файлы
/// в CloudKit или в папке iCloud Drive приложения, тем же `SyncRemote`, что и у Google.
/// На Windows и Android iCloud недоступен, там остаётся Google.
final class AppleAccount implements CloudAccount {
  @override
  CloudProvider get provider => CloudProvider.apple;

  @override
  bool get available => unavailableReason == null;

  @override
  String? get unavailableReason {
    if (!SyncConfig.appleEnabled) return 'Скоро: включим после подключения аккаунта Apple';
    if (!(Platform.isIOS || Platform.isMacOS)) return 'iCloud есть только на Mac, iPhone и iPad';
    return 'Вход с Apple ID ещё не готов в этой версии';
  }

  @override
  CloudUser? get user => null;

  @override
  Future<CloudUser?> restore() async => null;

  @override
  Future<CloudUser> signIn() async => throw SyncRemoteException(unavailableReason!);

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> idToken() async => null;

  @override
  SyncRemote remote() => throw SyncRemoteException(unavailableReason!);
}
