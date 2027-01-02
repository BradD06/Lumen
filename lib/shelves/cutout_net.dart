import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Нейросеть, которая находит предмет на фото (U²-Net-P, Apache 2.0), целиком на Dart:
/// работает на устройстве, одинаково на всех платформах и без сторонних библиотек.
/// Файл модели делает `tool/cutout/convert.py`.
final class CutoutNet {
  CutoutNet._(this._steps, this._out, this._weights);

  factory CutoutNet(Uint8List file) {
    final data = ByteData.sublistView(file);
    final length = data.getUint32(0, Endian.little);
    final head = jsonDecode(utf8.decode(Uint8List.sublistView(file, 4, 4 + length))) as Map;
    return CutoutNet._(
      (head['steps'] as List).cast<Map<String, Object?>>(),
      head['out'] as int,
      ByteData.sublistView(file, 4 + length),
    );
  }

  final List<Map<String, Object?>> _steps;
  final int _out;
  final ByteData _weights;

  /// Где на картинке предмет: [rgb] — `side × side` точек по три числа, уже приведённых
  /// к виду, на котором сеть училась. Вернёт `side × side` чисел 0…1.
  Float32List run(Float32List rgb, int side) {
    final input = _Layer(side, side, 3);
    for (var i = 0; i < side * side; i++) {
      input.data[i] = Float32x4(rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2], 0);
    }
    final layers = <int, _Layer>{0: input};
    for (final s in _steps) {
      _Layer at(String key) => layers[s[key]]!;
      List<_Layer> ins() => [for (final i in s['ins']! as List) layers[i]!];
      layers[s['out']! as int] = switch (s['op']) {
        'conv' => _conv(at('in'), s),
        'pool' => _pool(at('in')),
        'resize' => _resize(at('in'), at('like')),
        'concat' => _concat(ins()),
        'add' => _add(ins()),
        final op => throw FormatException('Неизвестный шаг $op'),
      };
      for (final i in s['free'] as List? ?? const []) {
        layers.remove(i);
      }
    }
    final out = layers[_out]!;
    return Float32List.fromList([for (final v in out.data) 1 / (1 + math.exp(-v.x))]);
  }

  /// Веса float16 → float32.
  double _weight(int i) {
    final h = _weights.getUint16(i * 2, Endian.little);
    final sign = h & 0x8000 == 0 ? 1.0 : -1.0;
    final exp = (h >> 10) & 31;
    final frac = h & 1023;
    return exp == 0 ? sign * frac * _tiny : sign * (1 + frac / 1024) * _powers[exp];
  }

  static final double _tiny = math.pow(2, -24).toDouble();
  static final _powers = [for (var e = 0; e < 32; e++) math.pow(2, e - 15).toDouble()];

  /// Свёртка k×k с шагом между точками `d`; за краем картинки нули.
  _Layer _conv(_Layer a, Map<String, Object?> s) {
    final cin = s['cin']! as int;
    final cout = s['cout']! as int;
    final k = s['k']! as int;
    final relu = s['relu']! as bool;
    final d = s['d']! as int;
    final at = s['at']! as int;
    final pad = d * (k ~/ 2);
    final gi = a.groups;
    final out = _Layer(a.w, a.h, cout);
    final go = out.groups;

    // Картинка с нулевой каймой: внутри цикла не надо проверять края.
    final pw = a.w + 2 * pad;
    final src = pad == 0 ? a.data : Float32x4List(pw * (a.h + 2 * pad) * gi);
    if (pad > 0) {
      for (var y = 0; y < a.h; y++) {
        src.setRange(
          ((y + pad) * pw + pad) * gi,
          ((y + pad) * pw + pad + a.w) * gi,
          a.data,
          y * a.w * gi,
        );
      }
    }
    final taps = k * k;
    final steps = Int32List(taps);
    for (var t = 0; t < taps; t++) {
      steps[t] = (t ~/ k * d * pw + t % k * d) * gi;
    }

    final kernel = Float32x4List(taps * gi * 4);
    final plain = Float32List.sublistView(kernel);
    final dst = out.data;
    final zero = Float32x4.zero();
    final bias = at + cin * cout * taps;
    for (var o = 0; o < go; o++) {
      plain.fillRange(0, plain.length, 0);
      for (var lane = 0; lane < 4 && o * 4 + lane < cout; lane++) {
        for (var c = 0; c < cin; c++) {
          for (var t = 0; t < taps; t++) {
            plain[((t * gi + c ~/ 4) * 4 + c % 4) * 4 + lane] = _weight(
              at + ((o * 4 + lane) * cin + c) * taps + t,
            );
          }
        }
      }
      double b(int lane) => o * 4 + lane < cout ? _weight(bias + o * 4 + lane) : 0;
      final start = Float32x4(b(0), b(1), b(2), b(3));
      for (var y = 0; y < a.h; y++) {
        var q = (y * a.w) * go + o;
        var from = y * pw * gi;
        for (var x = 0; x < a.w; x++, q += go, from += gi) {
          var s0 = start, s1 = zero, s2 = zero, s3 = zero;
          var w = 0;
          for (var t = 0; t < taps; t++) {
            var p = from + steps[t];
            for (var i = 0; i < gi; i++, p++, w += 4) {
              final v = src[p];
              s0 += v.shuffle(Float32x4.xxxx) * kernel[w];
              s1 += v.shuffle(Float32x4.yyyy) * kernel[w + 1];
              s2 += v.shuffle(Float32x4.zzzz) * kernel[w + 2];
              s3 += v.shuffle(Float32x4.wwww) * kernel[w + 3];
            }
          }
          final sum = (s0 + s1) + (s2 + s3);
          dst[q] = relu ? sum.max(zero) : sum;
        }
      }
    }
    return out;
  }

  /// Самое большое из каждых 2×2 точек; нечётный край — сам по себе.
  _Layer _pool(_Layer a) {
    final out = _Layer((a.w + 1) ~/ 2, (a.h + 1) ~/ 2, a.c);
    final g = a.groups;
    for (var y = 0; y < out.h; y++) {
      final y0 = y * 2, y1 = math.min(y0 + 1, a.h - 1);
      for (var x = 0; x < out.w; x++) {
        final x0 = x * 2, x1 = math.min(x0 + 1, a.w - 1);
        for (var i = 0; i < g; i++) {
          out.data[(y * out.w + x) * g + i] = a.data[(y0 * a.w + x0) * g + i]
              .max(a.data[(y0 * a.w + x1) * g + i])
              .max(a.data[(y1 * a.w + x0) * g + i].max(a.data[(y1 * a.w + x1) * g + i]));
        }
      }
    }
    return out;
  }

  /// Растянуть до размера [like] со сглаживанием.
  _Layer _resize(_Layer a, _Layer like) {
    final out = _Layer(like.w, like.h, a.c);
    final g = a.groups;
    final fx = spread(a.w, out.w), fy = spread(a.h, out.h);
    for (var y = 0; y < out.h; y++) {
      final (y0, y1, ty) = fy[y];
      for (var x = 0; x < out.w; x++) {
        final (x0, x1, tx) = fx[x];
        for (var i = 0; i < g; i++) {
          final top =
              a.data[(y0 * a.w + x0) * g + i].scale(1 - tx) +
              a.data[(y0 * a.w + x1) * g + i].scale(tx);
          final low =
              a.data[(y1 * a.w + x0) * g + i].scale(1 - tx) +
              a.data[(y1 * a.w + x1) * g + i].scale(tx);
          out.data[(y * out.w + x) * g + i] = top.scale(1 - ty) + low.scale(ty);
        }
      }
    }
    return out;
  }

  /// Каналы подряд. Кроме последнего слоя (по одному каналу) их всегда поровну на четыре.
  _Layer _concat(List<_Layer> all) {
    final c = all.fold(0, (n, l) => n + l.c);
    final out = _Layer(all.first.w, all.first.h, c);
    final g = out.groups;
    if (all.every((l) => l.c % 4 == 0)) {
      var at = 0;
      for (final l in all) {
        for (var p = 0; p < l.w * l.h; p++) {
          for (var i = 0; i < l.groups; i++) {
            out.data[p * g + at + i] = l.data[p * l.groups + i];
          }
        }
        at += l.groups;
      }
      return out;
    }
    final to = Float32List.sublistView(out.data);
    var at = 0;
    for (final l in all) {
      final from = Float32List.sublistView(l.data);
      for (var p = 0; p < l.w * l.h; p++) {
        for (var i = 0; i < l.c; i++) {
          to[p * g * 4 + at + i] = from[p * l.groups * 4 + i];
        }
      }
      at += l.c;
    }
    return out;
  }

  _Layer _add(List<_Layer> all) {
    final [a, b] = all;
    final out = _Layer(a.w, a.h, a.c);
    for (var i = 0; i < out.data.length; i++) {
      out.data[i] = a.data[i] + b.data[i];
    }
    return out;
  }

  /// Для каждой точки растянутой линии: между какими двумя исходными она лежит и ближе к какой.
  static List<(int, int, double)> spread(int from, int to) => [
    for (var i = 0; i < to; i++)
      if (((i + .5) * from / to - .5).clamp(0.0, from - 1.0) case final double at)
        (at.floor(), math.min(at.floor() + 1, from - 1), at - at.floor()),
  ];
}

/// Слой сети: точки по строкам, каналы точки — четвёрками подряд.
final class _Layer {
  _Layer(this.w, this.h, this.c) : data = Float32x4List(w * h * ((c + 3) ~/ 4));

  final int w;
  final int h;
  final int c;
  final Float32x4List data;

  int get groups => (c + 3) ~/ 4;
}
