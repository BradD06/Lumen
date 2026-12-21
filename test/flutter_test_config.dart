import 'dart:async';

import 'package:lumen/shelves/hang_art.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Гирлянды мерцают, снег падает без конца — в тестах неподвижно.
  HangArt.animate = false;
  await testMain();
}
