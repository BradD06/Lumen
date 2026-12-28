import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/app.dart';
import 'package:lumen/narration/narration_controller.dart';
import 'package:lumen/screens/book_screen.dart';
import 'package:lumen/widget/widget_bridge.dart';
import 'package:lumen/widget/listen_now.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:lumen_storage/lumen_storage.dart';

void main() {
  const channel = MethodChannel('lumen/widget');

  Book book(String id, String title) => parsePlainText(
    'Глава 1\n\n${'Ночь была тиха. ' * 300}\n\nГлава 2\n\nНаступило утро.',
    title: title,
  ).toBook(id, addedAt: DateTime(2026, 12));

  group('Что на виджете', () {
    late MemoryBookStore store;
    late NarrationController n;
    setUp(() {
      store = MemoryBookStore();
      n = NarrationController.silent();
    });
    tearDown(() => n.dispose());

    Future<ListenNow> read() async =>
        ListenNow.read(n, store, await store.watchBooks().first, await store.watchInfos().first);

    test('книг нет, книга не начата, начата, играет, дочитана', () async {
      expect((await read()).kind, ListenKind.empty);

      await store.save(book('b1', 'Тихая ночь'));
      var s = await read();
      expect((s.kind, s.left, s.done), (ListenKind.book, 'Начать слушать', 0.0));

      await store.saveProgress('b1', 0, .5);
      s = await read();
      expect((s.book!.id, s.line, s.left, s.short), ('b1', 'Глава 1', 'Осталось 3 мин', '3 мин'));
      expect(s.done, closeTo(.5, .01));
      expect((s.playing, s.live), (false, false));

      n
        ..open((await store.book('b1'))!, 1)
        ..play();
      s = await read();
      expect((s.line, s.playing, s.live), ('Глава 2', true, true));
    });

    test('дочитанная книга зовёт к следующей, но начатая важнее', () async {
      await store.save(book('b1', 'Тихая ночь'));
      await store.save(book('b2', 'Утро'));
      await store.saveProgress('b1', 1, 1);
      await store.noteFinished('b1', now: DateTime(DateTime.now().year, 1, 8));
      var s = await read();
      expect((s.kind, s.book!.id, s.left), (ListenKind.done, 'b1', 'Что дальше?'));
      expect(s.line, 'Дочитана 8 января');
      await store.saveProgress('b2', 0, .2);
      s = await read();
      expect((s.kind, s.book!.id), (ListenKind.book, 'b2'));
    });
  });

  testWidgets('Обложка уходит на виджет один раз, нажатия с него работают', (tester) async {
    final shown = <Map<Object?, Object?>>[];
    String? first = 'toggle';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'show') shown.add(call.arguments as Map);
      if (call.method != 'ready') return null;
      final pending = first;
      first = null;
      return pending;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );
    WidgetBridge.instance = WidgetBridge();
    addTearDown(() => WidgetBridge.instance = null);

    final store = MemoryBookStore();
    await store.save(book('b1', 'Тихая ночь'));
    await store.saveProgress('b1', 0, .5);
    final n = NarrationController.silent()..attachStore(store);
    await n.start(store: store);
    await tester.pumpWidget(LumenApp(store: store, narration: n));
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    await settle();
    // Приложение открыли кнопкой «Слушать»: книга открыта и читается с места.
    expect(find.byType(BookScreen), findsOneWidget);
    expect((n.book?.id, n.state.playing), ('b1', true));
    Map<String, Object?> last() =>
        jsonDecode(shown.last['state']! as String) as Map<String, Object?>;
    expect((last()['title'], last()['playing'], last()['live']), ('Тихая ночь', true, true));
    expect(shown.where((s) => s['cover'] != null), hasLength(1));
    // PNG обложки 2:3.
    final head = ByteData.sublistView(
      shown.firstWhere((s) => s['cover'] != null)['cover']! as Uint8List,
    );
    expect((head.getUint32(16), head.getUint32(20)), (400, 600));

    // Пауза с виджета, приложение открыто.
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('command', 'toggle')),
      (_) {},
    );
    await settle();
    expect(n.state.playing, isFalse);
    expect(last()['playing'], isFalse);

    final count = shown.length;
    await settle();
    expect(shown.length, count);
    await tester.pumpWidget(const SizedBox());
    n.dispose();
    await tester.pump(const Duration(seconds: 60));
  });
}
