import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumen/account/account_client.dart';
import 'package:lumen/account/account_controller.dart';
import 'package:lumen/account/purchases.dart';
import 'package:lumen/account/subscription_sheet.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/audio_outputs.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_player/lumen_player.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

const _key = 'LUMEN-AAAAA-BBBBB-CCCCC-DDDDD';
const _hour = 3600;

/// Посредник и сервер голоса в одном лице.
final class _Gateway {
  final accounts = <String, Map<String, Object?>>{};
  final requests = <http.Request>[];
  bool online = true;
  bool storeDown = false;

  /// Видеокарта спит, а копии списка голосов ещё нет.
  /// Чем сервер отказывает в озвучке.
  Map<String, Object> refusal = {
    'error': 'Бесплатные часы на этот месяц закончились',
    'code': 'limit',
  };
  bool voicesAsleep = false;
  bool speaks = false;

  Map<String, Object?> _new(int used) => {
    'id': 'id${accounts.length}',
    'plan': 'free',
    'until': null,
    'used': used,
    'limit': 5 * _hour,
    'resets': DateTime(2027).millisecondsSinceEpoch,
    'linked': false,
  };

  late final client = MockClient((r) async {
    requests.add(r);
    if (!online) throw const SocketException('нет сети');
    http.Response json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    final token = r.headers['Authorization']?.replaceFirst('Bearer ', '');
    final path = '${r.method} ${r.url.path}';
    if (path == 'POST /v1/account') {
      final token = 'lu_${accounts.length}';
      return json(200, {'token': token, 'account': accounts[token] = _new(0)});
    }
    final account = accounts[token];
    if (account == null) return json(401, {'error': 'Вход Lumen устарел'});
    switch (path) {
      case 'GET /v1/account':
        return json(200, {'account': account});
      case 'DELETE /v1/account':
        accounts.remove(token);
        return json(200, {'ok': true});
      case 'POST /v1/account/google':
        account['linked'] = true;
        return json(200, {'account': account});
      case 'POST /v1/account/redeem':
        if ((jsonDecode(r.body) as Map)['key'] != _key) {
          return json(404, {'error': 'Такого ключа нет или он уже использован'});
        }
        account['plan'] = 'lifetime';
        return json(200, {'account': account});
      case 'POST /v1/purchases/apple':
        if (storeDown) return json(503, {'error': 'позже'});
        account
          ..['plan'] = 'subscription'
          ..['until'] = DateTime(2027, 1, 23).millisecondsSinceEpoch;
        return json(200, {'account': account});
      case 'GET /v1/voices':
        if (voicesAsleep) return json(503, {'error': 'просыпается'});
        return json(200, {
          'voices': [
            {'id': 'a', 'name': 'Тёплый баритон', 'removable': true},
          ],
          'languages': ['ru'],
        });
      case 'POST /v1/speak':
        if (speaks) {
          return json(200, {'audio': base64Encode(utf8.encode('звук')), 'words': <Object>[]});
        }
        return json(402, refusal);
    }
    return json(404, {'error': 'нет'});
  });
}

final class _Store implements Purchases {
  _Store({this.supported = false});

  @override
  final bool supported;
  late void Function(StorePurchase) deliver;
  int finished = 0;

  @override
  void listen(void Function(StorePurchase) onPurchase, void Function(String?) onError) =>
      deliver = onPurchase;
  @override
  Future<String?> price() async => '9,99 \$';
  @override
  Future<void> buy() async => deliver(
    StorePurchase(
      apple: true,
      product: 'lumen_monthly',
      proof: 'jws',
      finish: () async => finished++,
    ),
  );
  @override
  Future<String?> bookPrice(String id) async => id == 'viy' ? '3,99 \$' : null;
  @override
  Future<void> buyBook(String id) async => deliver(
    StorePurchase(
      apple: true,
      product: 'lumen_book_$id',
      proof: 'jws-$id',
      finish: () async => finished++,
    ),
  );
  @override
  Future<void> restore() async {}
  @override
  Future<void> redeemStoreCode() async {}
  @override
  Future<void> manage() async {}
}

final class _App {
  _App(this.gateway, this.secrets, Directory folder, {bool store = false})
    : purchases = _Store(supported: store),
      narration = NarrationController(
        player: _NoPlayer(),
        speech: speech,
        secrets: secrets,
        cacheFolder: Future.value(folder),
      ) {
    account = AccountController(
      client: AccountClient(Uri.parse('https://lumen.example'), client: gateway.client),
      secrets: secrets,
      narration: narration,
      purchases: purchases,
      retryEvery: const Duration(milliseconds: 20),
    );
  }

  final _Gateway gateway;
  final MemorySecretStore secrets;
  static final speech = _NoSpeech();
  final _Store purchases;
  final NarrationController narration;
  late final AccountController account;

  Future<void> start() => http.runWithClient(() async {
    await narration.start();
    await account.start();
    await settle();
  }, () => gateway.client);

  Future<void> run(Future<void> Function() action) => http.runWithClient(() async {
    await action();
    await settle();
  }, () => gateway.client);

  static Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));

  void dispose() {
    account.dispose();
    narration.dispose();
  }
}

/// Приложение на разделе с подсказкой [tab].
Future<void> _open(WidgetTester tester, _App app, String tab) async {
  await tester.pumpWidget(LumenApp(narration: app.narration, account: app.account));
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsLabel(tab).first);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Gateway gateway;
  late MemorySecretStore secrets;
  late Directory folder;

  setUp(() {
    gateway = _Gateway();
    secrets = MemorySecretStore();
    folder = Directory.systemTemp.createTempSync('account');
  });

  test('первый запуск: аккаунт и голос Lumen появляются сами, второй — тот же аккаунт', () async {
    final app = _App(gateway, secrets, folder);
    await app.start();
    expect(app.account.account!.left, const Duration(hours: 5));
    expect(app.narration.onBuiltIn, isTrue);
    expect(app.narration.voices.single.id, 'a');
    expect(app.narration.savedServers, isEmpty);
    app.dispose();

    final again = _App(gateway, secrets, folder);
    await again.start();
    expect(gateway.accounts, hasLength(1));
    expect(again.narration.onBuiltIn, isTrue);
    again.dispose();
  });

  // Брэд, 23.12.2026: 5 часов — это голос Lumen, а не голос устройства.
  test('«Слушать» до первого ответа ждёт голос Lumen, голос устройства молчит', () async {
    _App.speech.said = 0;
    gateway
      ..online = false
      ..speaks = true;
    final app = _App(gateway, secrets, folder);
    await app.start();
    await app.run(() async {
      app.narration
        ..open(_book, 0)
        ..play();
    });
    expect(app.narration.state.playing, isTrue);
    expect(app.narration.waitingText, 'Жду голос Lumen, начнёт сам');
    expect(app.narration.voiceName, 'Голос Lumen');
    gateway.online = true;
    for (var i = 0; i < 5; i++) {
      await app.run(() async {});
    }
    expect(gateway.requests.map((r) => r.url.path), contains('/v1/speak'));
    expect(_App.speech.said, 0);
    app.dispose();
  });

  test('аккаунт есть, а голоса ещё спят: тоже ждёт; системный — только по выбору', () async {
    _App.speech.said = 0;
    gateway.voicesAsleep = true;
    final app = _App(gateway, secrets, folder);
    await app.start();
    await app.run(() async {
      app.narration
        ..open(_book, 0)
        ..play();
    });
    expect(app.narration.state.playing, isTrue);
    expect(app.narration.waitingText, isNotNull);
    expect(_App.speech.said, 0);
    app.narration.pause();
    expect(app.narration.waitingText, isNull);
    await app.run(
      () async => app.narration
        ..useSystemVoice()
        ..play(),
    );
    expect(_App.speech.said, 1);
    app.narration.useLumenVoice();
    expect(app.narration.awaitingVoice, isNotNull);
    app.dispose();
  });

  test('часы кончились: чтение встаёт, голос устройства его не подменяет', () async {
    _App.speech.said = 0;
    final app = _App(gateway, secrets, folder);
    await app.start();
    await app.run(() async {
      app.narration
        ..open(_book, 0)
        ..play();
    });
    expect(app.narration.state.playing, isFalse);
    expect(app.narration.state.fallback?.kind, VoiceErrorKind.limit);
    expect(_App.speech.said, 0);
    app.dispose();
  });

  test('отказ самого сервера голоса не выдаётся за конец бесплатных часов', () async {
    gateway.refusal = {'error': 'Payment Required'};
    final app = _App(gateway, secrets, folder);
    await app.start();
    await app.run(() async {
      app.narration
        ..open(_book, 0)
        ..play();
    });
    expect(app.narration.state.fallback, isNull);
    expect(app.narration.state.waiting?.kind, VoiceErrorKind.paused);
    app.dispose();
  });

  test('без интернета ждёт и подключается, когда он появится', () async {
    gateway.online = false;
    final app = _App(gateway, secrets, folder);
    await app.start();
    expect(app.account.account, isNull);
    gateway.online = true;
    await app.run(() async {});
    await app.run(() async {});
    expect(app.account.account, isNotNull);
    app.dispose();
  });

  test('почта и имя устройства общему серверу не уходят, своему уходят', () async {
    VoiceServer.account = (email: 'me@example.com', name: 'Я');
    VoiceServer.device = (id: '1', name: 'Mac');
    addTearDown(() {
      VoiceServer.account = null;
      VoiceServer.device = null;
    });
    for (final (key, sent) in [('lu_0', false), ('свой', true)]) {
      http.Request? seen;
      final server = VoiceServer(
        ServerLink(baseUrl: Uri.parse('https://x.example'), key: key == 'свой' ? 'own' : key),
        client: MockClient((r) async {
          seen = r;
          return http.Response('{}', 200);
        }),
      );
      await server.voices();
      expect(seen!.headers.containsKey('X-Lumen-User'), sent);
      expect(seen!.headers.containsKey('X-Lumen-Device'), sent);
    }
  });

  test('свой сервер важнее голоса Lumen, а отключили его — Lumen возвращается', () async {
    await VoiceServerSettings(secrets).save(ServerLink.parse('https://own.example/#key=k')!);
    final app = _App(gateway, secrets, folder);
    await app.start();
    expect(app.narration.serverLink!.baseUrl.host, 'own.example');
    expect(app.narration.ownsVoices, isTrue);
    await app.run(app.narration.disconnect);
    expect(app.narration.onBuiltIn, isTrue);
    expect(app.narration.ownsVoices, isFalse);
    expect(app.narration.savedServers, hasLength(1));
    app.dispose();
  });

  test('ключ: чужой не подходит, свой снимает лимит', () async {
    final app = _App(gateway, secrets, folder);
    await app.start();
    expect(await app.account.redeem('LUMEN-0'), contains('Такого ключа нет'));
    expect(await app.account.redeem(_key), isNull);
    expect(app.account.account!.unlimited, isTrue);
    app.dispose();
  });

  test('удаление аккаунта заводит новый, старый токен забыт', () async {
    final app = _App(gateway, secrets, folder);
    await app.start();
    await app.account.redeem(_key);
    expect(await app.account.delete(), isNull);
    expect(app.account.account!.plan, Plan.free);
    expect(gateway.accounts, hasLength(1));
    expect(app.narration.serverLink!.key, secrets.values[AccountController.tokenName]);
    app.dispose();
  });

  test('покупка: магазину говорим «готово» только после подтверждения', () async {
    final app = _App(gateway, secrets, folder, store: true);
    await app.start();
    gateway.storeDown = true;
    await app.run(app.account.buy);
    expect(app.purchases.finished, 0);
    expect(app.account.storeMessage, contains('Оплата прошла'));
    gateway.storeDown = false;
    await app.run(app.account.refresh);
    expect(app.purchases.finished, 1);
    expect(app.account.account!.plan, Plan.subscription);
    app.dispose();
  });

  test('книга из каталога покупается отдельно; без товара в магазине цены нет', () async {
    final app = _App(gateway, secrets, folder, store: true);
    await app.start();
    await app.account.findBookPrice('viy');
    await app.account.findBookPrice('nose');
    expect(app.account.bookPrice('viy'), '3,99 \$');
    expect(app.account.bookPrice('nose'), isNull);
    await app.run(() => app.account.buyBook('viy'));
    expect(app.purchases.finished, 1);
    expect(app.account.storeMessage, 'Книга ваша навсегда');
    app.dispose();
  });

  test('вход через Google соединяет аккаунт один раз', () async {
    final app = _App(gateway, secrets, folder);
    await app.start();
    for (var i = 0; i < 3; i++) {
      app.account.googleChanged('g1', () async => 'token');
      await app.run(app.account.refresh);
    }
    expect(app.account.account!.linked, isTrue);
    expect(gateway.requests.where((r) => r.url.path == '/v1/account/google'), hasLength(1));
    app.dispose();
  });

  testWidgets('часы кончились во время чтения: открывается «Подписка», ключ снимает лимит', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = (await tester.runAsync(() async {
      final app = _App(gateway, secrets, folder);
      await app.start();
      return app;
    }))!;
    gateway.accounts['lu_0']!['used'] = 5 * _hour;
    await _open(tester, app, 'Профиль');
    expect(find.text('осталось 5 ч'), findsOneWidget);
    expect(find.text('Сервер голоса'), findsNothing);

    await tester.runAsync(
      () => app.run(() async {
        app.narration
          ..open(_book, 0)
          ..play();
      }),
    );
    await tester.pumpAndSettle();
    expect(app.narration.state.playing, isFalse);
    // В окне «Подписка» и в мини-плеере под ним.
    expect(find.text('Бесплатные часы закончились'), findsNWidgets(2));
    expect(find.text('Осталось 0 мин из 5 ч'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Подарочный ключ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), _key);
    await tester.tap(find.text('Активировать'));
    await tester.runAsync(_App.settle);
    await tester.pumpAndSettle();
    expect(find.text('Ключ активирован'), findsOneWidget);
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.text('без лимита навсегда'), findsOneWidget);
    expect(find.text('Бесплатные часы закончились'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  testWidgets('на общем сервере голоса не создают и не убирают', (tester) async {
    final app = (await tester.runAsync(() async {
      final app = _App(gateway, secrets, folder);
      await app.start();
      return app;
    }))!;
    await _open(tester, app, 'Голоса');
    expect(find.text('Тёплый баритон'), findsWidgets);
    expect(find.text('Создать голос'), findsNothing);
    expect(find.byTooltip('Убрать голос'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  test('подписи часов и дат', () {
    expect(hoursLabel(const Duration(hours: 5)), '5 ч');
    expect(hoursLabel(const Duration(minutes: 130)), '2 ч 10 мин');
    expect(hoursLabel(const Duration(minutes: 45)), '45 мин');
    expect(dayLabel(DateTime(2027, 1, 23), now: DateTime(2027)), '23 января');
    expect(dayLabel(DateTime(2028, 1, 23), now: DateTime(2027)), '23 января 2028');
  });
}

final _book = Book(
  id: 'b',
  title: 'Книга',
  chapters: [Chapter(id: 'c', title: 'Глава', text: 'Все счастливые семьи похожи друг на друга.')],
);

final class _NoPlayer implements PhrasePlayer, VoiceVolume {
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<bool> play(PhraseAudio audio, {Duration from = Duration.zero, double speed = 1}) async =>
      false;
  @override
  Duration get position => Duration.zero;
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stop() async {}
}

final class _NoSpeech implements SystemSpeech, VoiceVolume {
  /// Сколько раз заговорил голос устройства.
  int said = 0;
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<bool> speak(
    String text, {
    String? language,
    double speed = 1,
    void Function(int start, int end)? onWord,
  }) async {
    said++;
    return false;
  }

  @override
  Future<void> stop() async {}
}
