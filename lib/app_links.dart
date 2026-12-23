import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Версия приложения; совпадает с `version` в pubspec.yaml (проверяет test/release_test.dart).
const appVersion = '1.0.0';

/// Страницы, на которые ссылаются приложение и магазины. Контакты лежат на странице поддержки:
/// их можно поменять без новой версии приложения.
abstract final class AppLinks {
  static const _docs = 'https://github.com/BradD06/Lumen/blob/main/docs';

  static const privacy = '$_docs/PRIVACY.md';
  static const terms = '$_docs/TERMS.md';
  static const support = '$_docs/SUPPORT.md';
}

Future<void> openAppLink(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (error) {
    debugPrint('Ссылка не открылась: $error');
  }
}
