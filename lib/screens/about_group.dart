import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_links.dart';
import 'tab_page.dart';

/// «О приложении» внизу профиля: поддержка, документы, лицензии, версия.
class AboutGroup extends StatelessWidget {
  const AboutGroup({super.key});

  @override
  Widget build(BuildContext context) => SettingsGroup(
    title: 'О приложении',
    rows: [
      SettingsRow(
        label: 'Помощь и сообщить о проблеме',
        value: '',
        onTap: () => openAppLink(AppLinks.support),
      ),
      SettingsRow(
        label: 'Политика конфиденциальности',
        value: '',
        onTap: () => openAppLink(AppLinks.privacy),
      ),
      SettingsRow(
        label: 'Условия использования',
        value: '',
        onTap: () => openAppLink(AppLinks.terms),
      ),
      SettingsRow(
        label: 'Лицензии',
        value: '',
        onTap: () => showLicensePage(
          context: context,
          applicationName: 'Lumen',
          applicationVersion: appVersion,
        ),
      ),
      const SettingsRow(label: 'Версия', value: appVersion, last: true),
    ],
  );
}

/// Лицензии шрифтов (OFL) и музыки: пакеты Flutter добавляет сам, файлы из `assets` — нет.
void registerAssetLicenses() => LicenseRegistry.addLicense(() async* {
  for (final (font, file) in const [
    ('Wix Madefor Display', 'OFL-WixMadeforDisplay.txt'),
    ('Geologica', 'OFL-Geologica.txt'),
    ('Literata', 'OFL-Literata.txt'),
    ('PT Serif', 'OFL-PTSerif.txt'),
  ]) {
    yield LicenseEntryWithLineBreaks([font], await rootBundle.loadString('assets/fonts/$file'));
  }
  yield LicenseEntryWithLineBreaks([
    'Фоновая музыка',
  ], await rootBundle.loadString('assets/music/LICENSES.txt'));
  yield LicenseEntryWithLineBreaks([
    'U²-Net (удаление фона)',
  ], await rootBundle.loadString('assets/models/LICENSE.txt'));
});
