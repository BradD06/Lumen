import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:lumen_core/lumen_core.dart';

import 'book_look_art.dart';

/// Главный цвет обложки: из него акцент всего приложения, пока книгу слушают.
abstract final class CoverTint {
  static final _known = <String, Future<Color?>>{};

  /// Цвет книги [book] в её виде [look]; [picture] — своя картинка обложки, если она есть.
  static Future<Color?> of(Book book, BookLook look, {String? picture}) {
    final path = switch (look.cover) {
      CoverSource.picture => picture,
      CoverSource.file => book.coverPath,
      CoverSource.drawn => null,
    };
    final drawn = look.coverColor == null ? coverPalette(book.id).$1 : Color(look.coverColor!);
    if (path == null) return Future.value(drawn);
    return (_known[path] ??= _read(path)).then((color) => color ?? drawn);
  }

  static Future<Color?> _read(String path) async {
    try {
      return await ofBytes(await File(path).readAsBytes());
    } catch (_) {
      return null;
    }
  }

  /// Цвет картинки из файла: обложка каталога приходит с сервера.
  static Future<Color?> ofBytes(Uint8List file) async {
    try {
      final codec = await ui.instantiateImageCodec(file, targetWidth: 40);
      final image = (await codec.getNextFrame()).image;
      final bytes = await image.toByteData();
      image.dispose();
      codec.dispose();
      return bytes == null ? null : main(bytes.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  /// Самый заметный оттенок среди точек RGBA: яркие и насыщенные весят больше, поэтому
  /// тёмный фон обложки не перевешивает её краски.
  static Color main(List<int> rgba) {
    const bins = 24;
    final weight = List.filled(bins, 0.0);
    final sum = List.generate(bins, (_) => [0.0, 0.0, 0.0]);
    var all = 0.0, grey = [0.0, 0.0, 0.0];
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final color = Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]);
      final hsv = HSVColor.fromColor(color);
      final w = hsv.saturation * hsv.saturation * hsv.value;
      final bin = (hsv.hue / 360 * bins).floor() % bins;
      weight[bin] += w;
      all++;
      for (final (k, v) in [color.r, color.g, color.b].indexed) {
        sum[bin][k] += v * w;
        grey[k] += v;
      }
    }
    if (all == 0) return const Color(0xFF808080);
    // Соседние оттенки — один цвет: лучшая пара, а не самый полный столбик.
    var best = 0;
    double pair(int i) => weight[i] + weight[(i + 1) % bins];
    for (var i = 1; i < bins; i++) {
      if (pair(i) > pair(best)) best = i;
    }
    Color mix(List<double> c, double by) =>
        Color.from(alpha: 1, red: c[0] / by, green: c[1] / by, blue: c[2] / by);
    // Чёрно-белая обложка: цвета в ней нет.
    if (pair(best) < all * .012) return mix(grey, all);
    final next = (best + 1) % bins;
    return mix([for (var k = 0; k < 3; k++) sum[best][k] + sum[next][k]], pair(best));
  }
}
