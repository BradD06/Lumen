import 'dart:async';

import 'package:lumen/library/bookcase.dart';

/// Большинство тестов открывают книгу из сетки обложек, поэтому библиотека в тестах
/// по умолчанию — «Обложки». Тесты шкафа ставят [LibraryView.bookcase] сами.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LibraryView.initial = LibraryView.covers;
  await testMain();
}
