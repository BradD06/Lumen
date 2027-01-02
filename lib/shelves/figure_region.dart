import 'dart:math' as math;
import 'dart:typed_data';

import 'package:lumen_core/lumen_core.dart';

// «Нажали на глаз — светится глаз»: деталь одного цвета вокруг точки, её край становится
// многоугольником. Так он занимает мало места, синхронизируется и виден чётко в любом размере.

/// Картинка, на которой ищут деталь: точки RGBA.
typedef RegionPicture = ({Uint8List rgba, int width, int height});

/// Длинная сторона сетки поиска.
const _grid = 420;

/// Сколько разных краёв хранить у детали: остальное — крошки.
const _loopsMax = 24;

/// Деталь вокруг точки [x], [y] (доли картинки); [reach] 0…1 — насколько разные цвета
/// считать одной деталью. `null` — там пусто.
GlowMark? findRegion(RegionPicture p, double x, double y, double reach) {
  final step = math.max(1, (math.max(p.width, p.height) / _grid).ceil());
  final w = (p.width / step).ceil(), h = (p.height / step).ceil();
  // Яркость, два цветных канала и прозрачность каждой клетки.
  final cells = Float32List(w * h * 4);
  for (var cy = 0; cy < h; cy++) {
    for (var cx = 0; cx < w; cx++) {
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0, n = 0;
      for (var py = cy * step; py < math.min((cy + 1) * step, p.height); py++) {
        for (var px = cx * step; px < math.min((cx + 1) * step, p.width); px++) {
          final i = (py * p.width + px) * 4;
          r += p.rgba[i];
          g += p.rgba[i + 1];
          b += p.rgba[i + 2];
          a += p.rgba[i + 3];
          n++;
        }
      }
      r /= n;
      g /= n;
      b /= n;
      final i = (cy * w + cx) * 4;
      cells[i] = .299 * r + .587 * g + .114 * b;
      cells[i + 1] = .5 * r - .419 * g - .081 * b;
      cells[i + 2] = -.169 * r - .331 * g + .5 * b;
      cells[i + 3] = a / n;
    }
  }
  final sx = (x * w).floor(), sy = (y * h).floor();
  if (sx < 0 || sy < 0 || sx >= w || sy >= h || cells[(sy * w + sx) * 4 + 3] < 90) return null;

  // Цвет под пальцем — среднее соседних клеток: одна соринка ничего не решает.
  final seed = [0.0, 0.0, 0.0];
  var n = 0;
  for (var cy = math.max(0, sy - 1); cy <= math.min(h - 1, sy + 1); cy++) {
    for (var cx = math.max(0, sx - 1); cx <= math.min(w - 1, sx + 1); cx++) {
      final i = (cy * w + cx) * 4;
      if (cells[i + 3] < 90) continue;
      for (var c = 0; c < 3; c++) {
        seed[c] += cells[i + c];
      }
      n++;
    }
  }
  for (var c = 0; c < 3; c++) {
    seed[c] /= n;
  }
  final far = 10 + 110 * reach * reach + 30 * reach;
  bool alike(int cell) {
    final i = cell * 4;
    if (cells[i + 3] < 90) return false;
    // Тень и блик меняют яркость сильнее, чем цвет.
    final l = (cells[i] - seed[0]) * .7;
    final u = (cells[i + 1] - seed[1]) * 1.4, v = (cells[i + 2] - seed[2]) * 1.4;
    return l * l + u * u + v * v < far * far;
  }

  final on = Uint8List(w * h);
  final start = sy * w + sx;
  final queue = <int>[start];
  on[start] = 1;
  while (queue.isNotEmpty) {
    final c = queue.removeLast();
    final cx = c % w, cy = c ~/ w;
    for (final (nx, ny) in [(cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)]) {
      if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
      final next = ny * w + nx;
      if (on[next] != 0 || !alike(next)) continue;
      on[next] = 1;
      queue.add(next);
    }
  }
  // На клетку шире: у края детали цвет смешан с соседним.
  final wide = Uint8List.fromList(on);
  for (var c = 0; c < on.length; c++) {
    if (on[c] == 0) continue;
    final cx = c % w, cy = c ~/ w;
    if (cx > 0) wide[c - 1] = 1;
    if (cx < w - 1) wide[c + 1] = 1;
    if (cy > 0) wide[c - w] = 1;
    if (cy < h - 1) wide[c + w] = 1;
  }

  final loops = [for (final l in _loops(wide, w, h)) (l, _area(l).abs())]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  final biggest = loops.first.$2;
  final lines = <List<int>>[];
  for (final (loop, area) in loops.take(_loopsMax)) {
    if (area < math.max(3, biggest * .002) && lines.isNotEmpty) break;
    lines.add([
      for (final (px, py) in _simpler(loop)) ...[
        (px * step / p.width * GlowMark.unit).round(),
        (py * step / p.height * GlowMark.unit).round(),
      ],
    ]);
  }
  return GlowMark(pen: GlowPen.area, lines: lines);
}

typedef _Dot = (int, int);

/// Замкнутые края закрашенных клеток.
List<List<_Dot>> _loops(Uint8List on, int w, int h) {
  bool at(int x, int y) => x >= 0 && y >= 0 && x < w && y < h && on[y * w + x] != 0;
  // Стороны клеток, за которыми пусто; клетка всегда справа по ходу.
  final next = <int, List<int>>{};
  int key(int x, int y) => y * (w + 1) + x;
  void side(int ax, int ay, int bx, int by) => (next[key(ax, ay)] ??= []).add(key(bx, by));
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (!at(x, y)) continue;
      if (!at(x, y - 1)) side(x, y, x + 1, y);
      if (!at(x + 1, y)) side(x + 1, y, x + 1, y + 1);
      if (!at(x, y + 1)) side(x + 1, y + 1, x, y + 1);
      if (!at(x - 1, y)) side(x, y + 1, x, y);
    }
  }
  final out = <List<_Dot>>[];
  for (final from in next.keys.toList()) {
    while (next[from]!.isNotEmpty) {
      final loop = <_Dot>[];
      var k = from;
      do {
        loop.add((k % (w + 1), k ~/ (w + 1)));
        k = next[k]!.removeLast();
      } while (k != from);
      out.add(loop);
    }
  }
  return out;
}

double _area(List<_Dot> loop) {
  var sum = 0;
  for (var i = 0; i < loop.length; i++) {
    final (ax, ay) = loop[i];
    final (bx, by) = loop[(i + 1) % loop.length];
    sum += ax * by - bx * ay;
  }
  return sum / 2;
}

/// Край без ступенек и лишних точек.
List<_Dot> _simpler(List<_Dot> loop) {
  if (loop.length < 8) return loop;
  final half = loop.length ~/ 2;
  return [
    ...thinLine(loop.sublist(0, half + 1), 1)..removeLast(),
    ...thinLine([...loop.sublist(half), loop.first], 1)..removeLast(),
  ];
}

/// Ломаная с меньшим числом точек: уходит от прежней не дальше [off].
List<(int, int)> thinLine(List<(int, int)> line, double off) {
  if (line.length < 3) return [...line];
  final keep = Uint8List(line.length);
  keep[0] = keep[line.length - 1] = 1;
  final parts = [(0, line.length - 1)];
  while (parts.isNotEmpty) {
    final (a, b) = parts.removeLast();
    final (ax, ay) = line[a];
    final (bx, by) = line[b];
    final dx = bx - ax, dy = by - ay;
    final long = math.sqrt(dx * dx + dy * dy);
    var worst = off, at = -1;
    for (var i = a + 1; i < b; i++) {
      final px = line[i].$1 - ax, py = line[i].$2 - ay;
      final d = long == 0 ? math.sqrt(px * px + py * py) : (px * dy - py * dx).abs() / long;
      if (d > worst) {
        worst = d;
        at = i;
      }
    }
    if (at < 0) continue;
    keep[at] = 1;
    parts
      ..add((a, at))
      ..add((at, b));
  }
  return [
    for (var i = 0; i < line.length; i++)
      if (keep[i] != 0) line[i],
  ];
}
