import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Куда уходит готовая картинка: «Сохранить» и «Поделиться». Тесты подставляют свой.
class PictureOut {
  const PictureOut();

  static PictureOut instance = const PictureOut();

  static bool get _phone =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  /// PNG того, что стоит под [key] (`RepaintBoundary`), втрое крупнее: 1080 точек в ширину.
  static Future<Uint8List> capture(GlobalKey key) async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  /// На телефоне — в «Фото», на компьютере — файл там, где выберут. Текст для сообщения;
  /// `null` — передумали.
  Future<String?> save(Uint8List png, String name) async {
    if (_phone) {
      try {
        await Gal.putImageBytes(png, name: name);
        return 'Картинка сохранена в «Фото»';
      } on GalException catch (error) {
        return error.type == GalExceptionType.permissionDenied
            ? 'Нет доступа к «Фото»: разрешите его для Lumen в настройках телефона'
            : 'Не получилось сохранить картинку';
      }
    }
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Сохранить картинку',
      fileName: '$name.png',
      mimeType: 'image/png',
      bytes: png,
    );
    return saved == null ? null : 'Картинка сохранена';
  }

  /// Системное окно «Поделиться»; [origin] — кнопка, у которой оно открывается на iPad и Mac.
  Future<void> share(Uint8List png, String name, Rect origin) async {
    final folder = await getTemporaryDirectory();
    final file = File('${folder.path}${Platform.pathSeparator}$name.png');
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        sharePositionOrigin: origin,
      ),
    );
  }
}
