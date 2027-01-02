import 'package:flutter/widgets.dart';

/// Приближение картинки в окне: масштаб и сдвиг поверх «картинка целиком». Меняют его щипок,
/// тачпад и колесо мыши.
final class ZoomPan {
  static const most = 8.0;

  var zoom = 1.0;
  var pan = Offset.zero;
  var _pinched = 1.0;

  /// Приблизить в [by] раз так, чтобы точка [at] окна [box] осталась под пальцами.
  void zoomAt(Size box, Offset at, double by, [Offset move = Offset.zero]) {
    final next = (zoom * by).clamp(1.0, most);
    final k = next / zoom;
    final centre = box.center(Offset.zero);
    pan = next == 1 ? Offset.zero : (at - centre) - (at - centre - pan) * k + move;
    // Картинку нельзя увести из окна.
    final w = box.width * next / 2, h = box.height * next / 2;
    pan = Offset(pan.dx.clamp(-w, w), pan.dy.clamp(-h, h));
    zoom = next;
  }

  void reset() {
    zoom = 1;
    pan = Offset.zero;
  }

  /// Тачпад присылает общий масштаб с начала жеста: вернёт, во сколько раз он вырос
  /// с прошлого раза.
  void startPinch() => _pinched = 1;

  double pinch(double total) {
    final by = total / _pinched;
    _pinched = total;
    return by;
  }
}
