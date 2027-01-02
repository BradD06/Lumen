import 'dart:math' as math;
import 'dart:typed_data';

import 'cutout_net.dart';

/// Сторона картинки, которую смотрит нейросеть: больше — точнее край, но дольше.
const cutoutSide = 256;

/// Прозрачность каждой точки картинки [rgba] (`width × height`): предмет — 255, фон — 0.
/// `null` — на картинке не нашлось ничего похожего на предмет.
Uint8List? subjectMask(CutoutNet net, Uint8List rgba, int width, int height) {
  const side = cutoutSide;
  final seen = net.run(_input(rgba, width, height, side), side);
  var low = 1.0, high = 0.0;
  for (final v in seen) {
    low = math.min(low, v);
    high = math.max(high, v);
  }
  if (high < .35) return null;
  for (var i = 0; i < seen.length; i++) {
    seen[i] = (seen[i] - low) / (high - low);
  }
  _keepBig(seen, side);
  return _stretch(seen, side, width, height);
}

/// Картинка, сжатая до `side × side` (среднее по точкам, как в обучении сети).
Float32List _input(Uint8List rgba, int width, int height, int side) {
  final out = Float32List(side * side * 3);
  var top = 1.0;
  for (var y = 0; y < side; y++) {
    final y0 = y * height ~/ side, y1 = math.max(y0 + 1, (y + 1) * height ~/ side);
    for (var x = 0; x < side; x++) {
      final x0 = x * width ~/ side, x1 = math.max(x0 + 1, (x + 1) * width ~/ side);
      var r = 0, g = 0, b = 0;
      for (var v = y0; v < y1; v++) {
        for (var u = x0; u < x1; u++) {
          final p = (v * width + u) * 4;
          r += rgba[p];
          g += rgba[p + 1];
          b += rgba[p + 2];
        }
      }
      final n = (y1 - y0) * (x1 - x0);
      final at = (y * side + x) * 3;
      out[at] = r / n;
      out[at + 1] = g / n;
      out[at + 2] = b / n;
      top = math.max(top, math.max(r, math.max(g, b)) / n);
    }
  }
  const mean = [.485, .456, .406], spread = [.229, .224, .225];
  for (var i = 0; i < out.length; i++) {
    out[i] = (out[i] / top - mean[i % 3]) / spread[i % 3];
  }
  return out;
}

/// Оставить предмет и крупные отдельные части, убрать случайные пятна фона.
void _keepBig(Float32List seen, int side) {
  final part = Int32List(seen.length);
  final sizes = <int>[0];
  final queue = <int>[];
  for (var i = 0; i < seen.length; i++) {
    if (part[i] != 0 || seen[i] < .5) continue;
    final id = sizes.length;
    var size = 0;
    part[i] = id;
    queue.add(i);
    while (queue.isNotEmpty) {
      final p = queue.removeLast();
      size++;
      final x = p % side;
      for (final q in [
        if (x > 0) p - 1,
        if (x < side - 1) p + 1,
        if (p >= side) p - side,
        if (p < seen.length - side) p + side,
      ]) {
        if (part[q] == 0 && seen[q] >= .5) {
          part[q] = id;
          queue.add(q);
        }
      }
    }
    sizes.add(size);
  }
  final biggest = sizes.reduce(math.max);
  // Мягкий край (меньше .5) живёт только рядом с оставленной частью.
  final keep = Uint8List(seen.length);
  const near = 3;
  for (var i = 0; i < seen.length; i++) {
    if (part[i] == 0 || sizes[part[i]] < biggest * .08) continue;
    final x = i % side, y = i ~/ side;
    for (var v = math.max(0, y - near); v <= math.min(side - 1, y + near); v++) {
      for (var u = math.max(0, x - near); u <= math.min(side - 1, x + near); u++) {
        keep[v * side + u] = 1;
      }
    }
  }
  for (var i = 0; i < seen.length; i++) {
    if (keep[i] == 0) seen[i] = 0;
  }
}

/// Растянуть до размера картинки и сделать край чётким.
Uint8List _stretch(Float32List seen, int side, int width, int height) {
  final out = Uint8List(width * height);
  final fx = CutoutNet.spread(side, width), fy = CutoutNet.spread(side, height);
  for (var y = 0; y < height; y++) {
    final (y0, y1, ty) = fy[y];
    for (var x = 0; x < width; x++) {
      final (x0, x1, tx) = fx[x];
      final a = seen[y0 * side + x0] * (1 - tx) + seen[y0 * side + x1] * tx;
      final b = seen[y1 * side + x0] * (1 - tx) + seen[y1 * side + x1] * tx;
      final t = ((a * (1 - ty) + b * ty - .4) / .4).clamp(0.0, 1.0);
      out[y * width + x] = (t * t * (3 - 2 * t) * 255).round();
    }
  }
  return out;
}
