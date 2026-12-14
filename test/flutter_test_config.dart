import 'dart:async';

import 'package:lumen/library/bookcase.dart';
import 'package:lumen/shelves/hang_art.dart';

/// Большинство тестов открывают книгу из сетки обложек, поэтому библиотека в тестах
/// по умолчанию — «Обложки». Тесты шкафа ставят [LibraryView.bookcase] сами.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LibraryView.initial = LibraryView.covers;
  // Гирлянды мерцают, снег падает без конца — в тестах неподвижно.
  HangArt.animate = false;
  await testMain();
}
