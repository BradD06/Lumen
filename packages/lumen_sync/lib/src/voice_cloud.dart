import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'sync_remote.dart';

/// Звук одной фразы и расширение её файла (`mp3` или `wav`).
typedef VoiceSound = ({String extension, List<int> bytes});

/// Часть озвученной главы: место в её тексте, что произнесено и имя фразы в кеше.
final class VoicedPart {
  const VoicedPart({
    required this.start,
    required this.length,
    required this.spoken,
    required this.key,
  });

  final int start;
  final int length;
  final String spoken;
  final String key;
}

/// Озвученная глава: какие фразы и каким голосом. Самого звука здесь нет.
final class VoicedChapter {
  const VoicedChapter({
    required this.book,
    required this.index,
    required this.voice,
    required this.voiceName,
    required this.text,
    required this.parts,
  });

  final String book;

  /// Номер главы.
  final int index;
  final String voice;
  final String voiceName;

  /// Отпечаток текста главы ([fingerprint]): к другому тексту звук не подходит.
  final String text;
  final List<VoicedPart> parts;

  Set<String> get keys => {for (final p in parts) p.key};

  static String fingerprint(String text) =>
      sha256.convert(utf8.encode(text)).toString().substring(0, 16);

  Map<String, Object?> toJson() => {
    'book': book,
    'index': index,
    'voice': voice,
    'voiceName': voiceName,
    'text': text,
    'parts': [
      for (final p in parts) [p.start, p.length, p.spoken, p.key],
    ],
  };

  static VoicedChapter? fromJson(Object? json) {
    if (json case {
      'book': final String book,
      'index': final int index,
      'voice': final String voice,
      'voiceName': final String voiceName,
      'text': final String text,
      'parts': final List<Object?> list,
    }) {
      final parts = [
        for (final p in list)
          if (p case [final int start, final int length, final String spoken, final String key])
            VoicedPart(start: start, length: length, spoken: spoken, key: key),
      ];
      if (parts.isEmpty || parts.length != list.length) return null;
      return VoicedChapter(
        book: book,
        index: index,
        voice: voice,
        voiceName: voiceName,
        text: text,
        parts: parts,
      );
    }
    return null;
  }
}

/// Озвученная глава в облаке — всё, что видно по имени файла, без загрузки.
typedef CloudChapter = ({String book, int chapter, int stamp, int bytes, String voice});

/// Озвученные главы в облаке пользователя, рядом с файлами синхронизации.
///
/// Звук главы лежит кусками по несколько мегабайт (`voice-<книга>-<глава>-<номер>.<кусок>`):
/// оборвалась связь — досылается и докачивается только остаток. Последним пишется список фраз
/// (`…-<номер>-<байт>-<голос>.idx`): пока его нет, главы для других устройств не существует.
///
/// В `state.gz` об этом ничего нет: прошлая версия приложения сочла бы незнакомые записи
/// удалёнными.
final class VoiceCloud {
  const VoiceCloud(this.remote, {this.pieceSize = 4 * 1024 * 1024});

  final SyncRemote remote;
  final int pieceSize;

  static final _index = RegExp(r'^voice-(.+)-(\d+)-(\d+)-(\d+)-([0-9a-f]{8})\.idx$');
  static final _piece = RegExp(r'^voice-(.+)-(\d+)-(\d+)\.(\d+)$');

  /// Голос в имени файла: по нему видно, тот ли это диктор, не скачивая главу.
  static String voiceMark(String voice) =>
      sha256.convert(utf8.encode(voice)).toString().substring(0, 8);

  static String pieceName(String book, int chapter, int stamp, int piece) =>
      'voice-$book-$chapter-$stamp.$piece';

  static String indexName(CloudChapter c) =>
      'voice-${c.book}-${c.chapter}-${c.stamp}-${c.bytes}-${c.voice}.idx';

  static CloudChapter? _parse(String name) {
    final m = _index.firstMatch(name);
    if (m == null) return null;
    return (
      book: m[1]!,
      chapter: int.parse(m[2]!),
      stamp: int.parse(m[3]!),
      bytes: int.parse(m[4]!),
      voice: m[5]!,
    );
  }

  /// Готовые главы среди файлов облака; у каждой главы — самая новая озвучка.
  static List<CloudChapter> chapters(Iterable<String> files) {
    final newest = <(String, int), CloudChapter>{};
    for (final name in files) {
      final c = _parse(name);
      if (c == null) continue;
      final old = newest[(c.book, c.chapter)];
      if (old == null || old.stamp < c.stamp) newest[(c.book, c.chapter)] = c;
    }
    return newest.values.toList()..sort((a, b) => a.chapter.compareTo(b.chapter));
  }

  /// Отправить главу. [stamp] — номер этой отправки: с тем же номером продолжается прерванная.
  /// `null` — остановили ([go]) или какой-то фразы на устройстве нет.
  Future<CloudChapter?> send(
    VoicedChapter chapter, {
    required int stamp,
    required Future<VoiceSound?> Function(String key) sound,
    bool Function()? go,
  }) async {
    final files = await remote.list();
    final pieces = <List<List<Object>>>[];
    var piece = <List<Object>>[];
    var buffer = BytesBuilder(copy: false);
    var total = 0;

    Future<bool> flush() async {
      if (piece.isEmpty) return true;
      if (!(go?.call() ?? true)) return false;
      final name = pieceName(chapter.book, chapter.index, stamp, pieces.length);
      if (!files.contains(name)) await remote.write(name, buffer.takeBytes());
      pieces.add(piece);
      piece = [];
      buffer = BytesBuilder(copy: false);
      return true;
    }

    for (final key in chapter.keys) {
      final found = await sound(key);
      if (found == null) return null;
      if (buffer.length + found.bytes.length > pieceSize && !await flush()) return null;
      buffer.add(found.bytes);
      piece.add([key, found.extension, found.bytes.length]);
      total += found.bytes.length;
    }
    if (!await flush()) return null;

    final result = (
      book: chapter.book,
      chapter: chapter.index,
      stamp: stamp,
      bytes: total,
      voice: voiceMark(chapter.voice),
    );
    await remote.write(
      indexName(result),
      gzip.encode(utf8.encode(jsonEncode({...chapter.toJson(), 'pieces': pieces}))),
    );
    await _deleteWhere(
      await remote.list(),
      (book, index, other) => book == chapter.book && index == chapter.index && other < stamp,
    );
    return result;
  }

  /// Скачать главу: чего нет на устройстве ([has]), отдаётся в [save].
  /// `null` — остановили или главу из облака уже убрали.
  Future<VoicedChapter?> receive(
    CloudChapter chapter, {
    required Future<bool> Function(String key) has,
    required Future<void> Function(String key, VoiceSound sound) save,
    bool Function()? go,
    void Function(int bytes)? onProgress,
  }) async {
    final packed = await remote.read(indexName(chapter));
    if (packed == null) return null;
    final VoicedChapter? info;
    final List<List<(String, String, int)>> pieces;
    try {
      final json = jsonDecode(utf8.decode(gzip.decode(packed))) as Map<String, Object?>;
      info = VoicedChapter.fromJson(json);
      pieces = [
        for (final piece in json['pieces']! as List)
          [
            for (final item in piece as List)
              if (item case [final String key, final String extension, final int length])
                (key, extension, length),
          ],
      ];
    } on Object {
      throw const SyncRemoteException('Озвучка главы в облаке испорчена');
    }
    if (info == null) throw const SyncRemoteException('Озвучка главы в облаке испорчена');

    var done = 0;
    for (final (n, piece) in pieces.indexed) {
      if (!(go?.call() ?? true)) return null;
      final size = piece.fold(0, (sum, item) => sum + item.$3);
      final missing = <String>{
        for (final (key, _, _) in piece)
          if (!await has(key)) key,
      };
      if (missing.isNotEmpty) {
        final bytes = await remote.read(pieceName(chapter.book, chapter.chapter, chapter.stamp, n));
        if (bytes == null) return null;
        if (bytes.length != size) {
          throw const SyncRemoteException('Озвучка главы скачалась не целиком');
        }
        var at = 0;
        for (final (key, extension, length) in piece) {
          if (missing.contains(key)) {
            await save(key, (extension: extension, bytes: bytes.sublist(at, at + length)));
          }
          at += length;
        }
      }
      done += size;
      onProgress?.call(done);
    }
    return info;
  }

  /// Убрать озвучку книги из облака.
  Future<void> deleteBook(String book) async =>
      _deleteWhere(await remote.list(), (other, _, _) => other == book);

  /// Убрать куски, чью отправку бросили больше суток назад.
  Future<void> clean({required int now}) async {
    final files = await remote.list();
    final whole = {
      for (final name in files)
        if (_parse(name) case final c?) (c.book, c.chapter, c.stamp),
    };
    final old = now - const Duration(days: 1).inMilliseconds;
    await _deleteWhere(
      files,
      (book, chapter, stamp) => stamp < old && !whole.contains((book, chapter, stamp)),
    );
  }

  /// Списки глав удаляются первыми: другое устройство не начнёт качать то, чего уже нет.
  Future<void> _deleteWhere(
    Set<String> files,
    bool Function(String book, int chapter, int stamp) which,
  ) async {
    for (final pattern in [_index, _piece]) {
      for (final name in files) {
        final m = pattern.firstMatch(name);
        if (m != null && which(m[1]!, int.parse(m[2]!), int.parse(m[3]!))) {
          await remote.delete(name);
        }
      }
    }
  }
}
