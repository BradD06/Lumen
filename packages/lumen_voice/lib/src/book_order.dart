import 'dart:typed_data';

import 'phrase_cache.dart';
import 'voice_error.dart';
import 'voice_server.dart';

/// Состояние заказа на сервере (lumen-voice-server, `scripts/orders.py`).
enum OrderState {
  queued,
  working,
  paused,

  /// Сервер остановился на ошибке; продолжит, когда его владелец нажмёт «Продолжить».
  failed,

  /// Всё озвучено, часть ещё не забрали.
  ready,

  /// Всё забрали: на сервере ничего не осталось.
  delivered,
  cancelled;

  static OrderState parse(Object? name) =>
      values.where((s) => s.name == name).firstOrNull ?? OrderState.queued;
}

/// Глава в заказе: части с именами (ключами кеша) и текстом.
typedef OrderChapter = ({int index, String title, Map<String, String> parts});

/// Заказ «озвучить главы заранее»: сервер озвучивает их сам, пока приложение закрыто.
final class BookOrder {
  const BookOrder({
    required this.id,
    required this.state,
    this.total = 0,
    this.done = 0,
    this.left,
    this.ready = const [],
    this.bad = const {},
    this.error = '',
  });

  final String id;
  final OrderState state;

  /// Частей всего и озвученных.
  final int total;
  final int done;

  /// Сколько примерно осталось вместе с очередью перед книгой; `null` — сервер не сказал.
  final Duration? left;

  /// Части, которые можно забрать, ближние первыми.
  final List<String> ready;

  /// Части, которые сервер озвучить не смог: их попросят, когда до них дойдёт голос.
  final Set<String> bad;
  final String error;

  static BookOrder? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    List<String> keys(Object? list) => list is List ? list.whereType<String>().toList() : const [];
    int number(Object? value) => value is num ? value.toInt() : 0;
    return BookOrder(
      id: json['id'] as String,
      state: OrderState.parse(json['state']),
      total: number(json['total']),
      done: number(json['done']),
      left: json['left'] is num ? Duration(seconds: number(json['left'])) : null,
      ready: keys(json['ready']),
      bad: keys(json['bad']).toSet(),
      error: json['error'] is String ? json['error'] as String : '',
    );
  }
}

/// Забирает озвученное с сервера в кеш книги. Одинаково работает в открытом приложении и в
/// фоне: текст книги для этого не нужен, время слов посчитается, когда фраза зазвучит.
final class OrderCollector {
  const OrderCollector({required this.server, required this.cache, this.parallel = 3});

  final VoiceServer server;
  final PhraseCache cache;

  /// Сколько частей качать разом.
  final int parallel;

  /// Забрать всё, что готово сейчас. Возвращает состояние заказа после этого; `null` — сервер
  /// такого заказа не знает. [go] спрашивается перед каждой пачкой: `false` — пора закончить.
  Future<BookOrder?> collect(
    String id, {
    required String book,
    bool Function()? go,
    void Function(BookOrder order, Set<String> got)? onProgress,
  }) async {
    var order = await server.order(id);
    while (order != null && order.ready.isNotEmpty && (go?.call() ?? true)) {
      // Пачка: сервер узнаёт, что части на устройстве, только когда они записаны на диск.
      final batch = order.ready.take(parallel * 4).toList();
      final got = <String>{};
      for (var i = 0; i < batch.length; i += parallel) {
        await Future.wait([
          for (final key in batch.skip(i).take(parallel))
            _one(id, key, book).then((ok) {
              if (ok) got.add(key);
            }),
        ]);
      }
      if (got.isEmpty) return order;
      order = await server.orderHave(id, got.toList());
      if (order != null) onProgress?.call(order, got);
    }
    return order;
  }

  /// `false` — этой части у сервера уже нет: он озвучит её ещё раз или отметит неудачной.
  Future<bool> _one(String id, String key, String book) async {
    if (await cache.has(key, book: book)) return true;
    final Uint8List data;
    try {
      data = await server.orderAudio(id, key);
    } on VoiceError catch (error) {
      if (error.status == 404) return false;
      rethrow;
    }
    await cache.write(key, PhraseAudio(data: data), book: book);
    return true;
  }
}
