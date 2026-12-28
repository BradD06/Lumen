import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/screens/settings_screen.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/cloud_voice.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen/shell/tabs.dart';
import 'package:lumen/sync/cloud_account.dart';
import 'package:lumen/sync/sync_controller.dart';
import 'package:lumen/sync/sync_sheet.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_sync/lumen_sync.dart';
import 'package:material_ui/material_ui.dart';

/// Облако для тестов: вход сразу, файлы в памяти.
final class _FakeAccount implements CloudAccount {
  _FakeAccount(this.remoteStore, {this.provider = CloudProvider.google, this.ready = true});

  final MemoryRemote remoteStore;
  final bool ready;
  @override
  final CloudProvider provider;

  @override
  bool get available => ready;

  @override
  String? get unavailableReason => ready ? null : 'Скоро';

  @override
  CloudUser? get user => null;

  @override
  Future<CloudUser?> restore() async => null;

  @override
  Future<CloudUser> signIn() async => const CloudUser(id: 'u1', email: 'reader@example.com');

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> idToken() async => null;
  @override
  SyncRemote remote() => remoteStore;
}

void main() {
  test('озвученные главы уходят следом за библиотекой', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = await Directory.systemTemp.createTemp('lumen-sync-voice');
    addTearDown(() => dir.delete(recursive: true));
    final cloud = MemoryRemote();
    final prefs = MemoryPrefs();
    final voice = CloudVoice(
      cache: () async => null,
      describe: (_) async => null,
      progress: (_) async => ReadingProgress.empty,
      busy: (_, _) => false,
      prefs: prefs,
    );
    final sync = SyncController(
      store: MemoryBookStore(),
      prefs: prefs,
      folder: dir.path,
      cloudVoice: voice,
      accounts: [_FakeAccount(cloud)],
    );
    expect(voice.signedIn, isFalse);
    await sync.signIn(CloudProvider.google);
    await sync.syncNow();
    await voice.kick();
    expect(voice.signedIn, isTrue);
    cloud.files['voice-b1-0-5-100-0a1b2c3d.idx'] = [1];
    expect(await sync.deleteCloud(), isNull);
    expect(cloud.files, isEmpty);
    expect(voice.signedIn, isFalse);
  });

  test('настройки из списка уходят в облако и приходят на другое устройство', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cloud = MemoryRemote();
    final dir = await Directory.systemTemp.createTemp('lumen-sync-app');
    addTearDown(() => dir.delete(recursive: true));

    SyncController device(String name, Prefs prefs, {VoidCallback? changed}) => SyncController(
      store: MemoryBookStore(),
      prefs: prefs,
      folder: '${dir.path}/$name',
      onSettingsChanged: changed,
      accounts: [
        _FakeAccount(cloud),
        _FakeAccount(cloud, provider: CloudProvider.apple),
      ],
    );

    final macPrefs = MemoryPrefs()
      ..setDouble('narration.speed', 1.5)
      ..setString('sync.device', 'mac')
      ..setString('server.secret.not.synced', 'x');
    final mac = device('mac', macPrefs);
    expect(await mac.signIn(CloudProvider.google), isNull);
    await mac.syncNow();
    expect(mac.phase, SyncPhase.done);

    var changed = 0;
    final phonePrefs = MemoryPrefs()..setString('sync.device', 'phone');
    final phone = device('phone', phonePrefs, changed: () => changed++);
    await phone.signIn(CloudProvider.google);
    await phone.syncNow();
    expect(phonePrefs.getDouble('narration.speed'), 1.5);
    expect(phonePrefs.get('server.secret.not.synced'), isNull);
    expect(changed, 1);
    mac.dispose();
    phone.dispose();
  });

  test('«Удалить данные из облака»: облако пустое, вход закончен', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cloud = MemoryRemote();
    final dir = await Directory.systemTemp.createTemp('lumen-sync-delete');
    addTearDown(() => dir.delete(recursive: true));
    final sync = SyncController(
      store: MemoryBookStore(),
      prefs: MemoryPrefs()..setDouble('narration.speed', 1.5),
      folder: dir.path,
      accounts: [_FakeAccount(cloud)],
    );
    addTearDown(sync.dispose);
    await sync.signIn(CloudProvider.google);
    await sync.syncNow();
    expect(cloud.files, isNotEmpty);
    expect(await sync.deleteCloud(), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(cloud.files, isEmpty);
    expect(sync.signedIn, isFalse);
    expect(File('${dir.path}/sync/google-u1.gz').existsSync(), isFalse);
  });

  test('подпись последней синхронизации', () {
    final now = DateTime(2026, 12, 14, 12);
    expect(lastSyncLabel(null, now), 'Ещё не синхронизировали');
    expect(
      lastSyncLabel(now.subtract(const Duration(minutes: 5)), now),
      'Синхронизировано 5 мин назад',
    );
  });

  testWidgets('в профиле строка «Синхронизация» открывает вход через Google', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final sync = SyncController(
      store: MemoryBookStore(),
      prefs: MemoryPrefs(),
      folder: Directory.systemTemp.path,
      accounts: [
        _FakeAccount(MemoryRemote()),
        _FakeAccount(MemoryRemote(), provider: CloudProvider.apple, ready: false),
      ],
    );
    addTearDown(sync.dispose);
    await tester.pumpWidget(LumenApp(sync: sync));
    await tester.tap(find.bySemanticsLabel(AppTab.profile.label));
    await tester.pumpAndSettle();
    // Прокрутить сам профиль (в нём ещё поле ссылки сервера со своей прокруткой).
    await tester.scrollUntilVisible(
      find.text('Синхронизация'),
      200,
      scrollable: find
          .descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable))
          .first,
    );
    await tester.drag(find.text('Синхронизация'), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Синхронизация'));
    await tester.pumpAndSettle();
    expect(find.text('Войти через Google'), findsOneWidget);
    // Apple ID ещё не подключён: кнопки «скоро» в магазине быть не должно.
    expect(find.text('Войти с Apple ID'), findsNothing);
  });
}
