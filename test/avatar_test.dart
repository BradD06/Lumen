import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumen/app.dart';
import 'package:lumen/narration/prefs.dart';
import 'package:lumen/profile/avatar.dart';
import 'package:lumen/profile/avatar_controller.dart';
import 'package:lumen/profile/avatar_sheet.dart';
import 'package:lumen/shell/profile_button.dart';
import 'package:lumen/sync/cloud_account.dart';
import 'package:lumen/sync/sync_controller.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_sync/lumen_sync.dart';
import 'package:material_ui/material_ui.dart';

const _photoUrl = 'https://lh3.googleusercontent.com/a/abc=s96-c';

final class _Account implements CloudAccount {
  _Account(this.user);

  @override
  CloudUser? user;

  @override
  CloudProvider get provider => CloudProvider.google;
  @override
  bool get available => true;
  @override
  String? get unavailableReason => null;
  @override
  Future<CloudUser?> restore() async => user;
  @override
  Future<CloudUser> signIn() async => user!;
  @override
  Future<void> signOut() async {}
  @override
  Future<String?> idToken() async => null;
  @override
  SyncRemote remote() => MemoryRemote();
}

/// Фото: левая половина красная, правая синяя.
Uint8List _halves(int w, int h) {
  final p = img.Image(width: w, height: h);
  img.fillRect(p, x1: 0, y1: 0, x2: w ~/ 2 - 1, y2: h, color: img.ColorRgb8(255, 0, 0));
  img.fillRect(p, x1: w ~/ 2, y1: 0, x2: w, y2: h, color: img.ColorRgb8(0, 0, 255));
  return img.encodePng(p);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('lumen-avatar'));
  tearDown(() => dir.deleteSync(recursive: true));

  SyncController syncOf(BookStore store, Prefs prefs, CloudUser user) =>
      SyncController(store: store, prefs: prefs, folder: dir.path, accounts: [_Account(user)]);

  test('фото Google, своё фото, без фото', () async {
    final store = MemoryBookStore();
    final prefs = MemoryPrefs();
    final sync = syncOf(
      store,
      prefs,
      const CloudUser(id: 'u', email: 'reader@example.com', name: 'Анна', photo: _photoUrl),
    );
    final asked = <Uri>[];
    final google = Uint8List.fromList([1, 2]);
    final avatar = AvatarController(
      store: store,
      prefs: prefs,
      sync: sync,
      fetch: (url) async {
        asked.add(url);
        return google;
      },
    );
    expect(avatar.letter, isNull);
    expect(avatar.photo, isNull);

    await sync.signIn(CloudProvider.google);
    await sync.syncNow();
    await pumpEventQueue();
    expect(avatar.letter, 'А');
    expect(avatar.photo, google);
    expect(asked.single.toString(), endsWith('=s512-c'));

    await avatar.useOwn(Uint8List.fromList([7]));
    await pumpEventQueue();
    expect(avatar.photo, [7]);
    expect(avatar.googlePhoto, google);

    avatar.remove();
    await pumpEventQueue();
    expect(avatar.photo, isNull);

    avatar.useGoogle();
    await pumpEventQueue();
    expect(avatar.photo, google);

    // Вышли: чужого фото на кнопке нет.
    await sync.signOut();
    await pumpEventQueue();
    expect(avatar.photo, isNull);
    expect(avatar.letter, isNull);
    avatar.dispose();
    sync.dispose();
  });

  test('фото качается только с адресов Google', () {
    expect(googlePhotoUrl(_photoUrl), isNotNull);
    expect(googlePhotoUrl('http://lh3.googleusercontent.com/a'), isNull);
    expect(googlePhotoUrl('https://example.com/a.jpg'), isNull);
    expect(googlePhotoUrl('https://googleusercontent.com.example.com/a'), isNull);
  });

  testWidgets('кнопка: значок без входа, буква после входа', (tester) async {
    await tester.pumpWidget(const LumenApp());
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(ProfileButton), matching: find.byType(AvatarCircle)),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());

    final store = MemoryBookStore();
    final sync = syncOf(
      store,
      MemoryPrefs(),
      const CloudUser(id: 'u', email: 'reader@example.com'),
    );
    await tester.runAsync(() async {
      await sync.signIn(CloudProvider.google);
      await sync.syncNow();
    });
    await tester.pumpWidget(LumenApp(store: store, sync: sync));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(ProfileButton), matching: find.text('R')),
      findsOneWidget,
    );
    await tester.tap(find.byType(ProfileButton));
    await tester.pumpAndSettle();
    expect(find.text('reader@example.com'), findsOneWidget);
    expect(find.text('Google · синхронизация включена'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Изменить фото'));
    await tester.pumpAndSettle();
    expect(find.text('Фото профиля'), findsOneWidget);
    expect(find.text('Выбрать фото'), findsOneWidget);
    expect(find.text('Взять фото из Google'), findsNothing);
    expect(find.text('Убрать фото'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    sync.dispose();
  });

  testWidgets('фото выбирается, двигается в круге и сохраняется', (tester) async {
    final avatar = AvatarController(store: MemoryBookStore(), prefs: MemoryPrefs());
    addTearDown(avatar.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              enableDrag: false,
              builder: (_) => AvatarSheet(avatar: avatar, pick: () async => _halves(400, 200)),
            ),
            child: const Text('открыть'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('открыть'));
    await tester.pumpAndSettle();
    // Декодирование и сжатие идут вне часов теста.
    Future<void> settle(bool Function() ready) async {
      for (var i = 0; i < 100 && !ready(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Выбрать фото'));
    await settle(() => find.byType(AvatarCropper).evaluate().isNotEmpty);
    expect(find.byType(AvatarCropper), findsOneWidget);
    // Фото вправо до упора: в круге левая, красная половина.
    await tester.drag(find.byType(AvatarCropper), const Offset(400, 0));
    await tester.pump();
    await tester.tap(find.text('Готово'));
    await settle(() => avatar.photo != null);
    expect(find.byType(AvatarSheet), findsNothing);
    final saved = img.decodeJpg(avatar.photo!)!;
    expect((saved.width, saved.height), (512, 512));
    for (final x in [20, 490]) {
      final c = saved.getPixel(x, 256);
      expect(c.r, greaterThan(200));
      expect(c.b, lessThan(60));
    }
  });

  testWidgets('большое фото открывается не больше 1600 точек', (tester) async {
    await tester.runAsync(() async {
      final ui.Image image = await decodePhoto(_halves(2000, 1000));
      expect((image.width, image.height), (1600, 800));
      image.dispose();
    });
  });
}
