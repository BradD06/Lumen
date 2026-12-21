import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/library_scope.dart';
import '../narration/narration_scope.dart';
import '../reader/narration_controls.dart' show NarrationView;
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../sync/sync_scope.dart';
import '../sync/sync_sheet.dart';
import 'library_screen.dart' show shelfTitlesChanges, shelfTitlesOn;
import 'server_card.dart';
import 'tab_page.dart';

/// Профиль в стиле Apple Music (Брэд, 02.12.2026): плитки с числами сверху,
/// ниже группы строк со стрелкой «›».
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static const version = '0.1.0';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Library? _library;
  Stream<List<Book>>? _books;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final library = LibraryScope.of(context);
    if (library != _library) {
      _library = library;
      _books = library.store.watchBooks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    void voices() => TabSwitcher.of(context)(AppTab.voices);
    final sync = SyncScope.of(context);
    return TabPage(
      title: 'Профиль и настройки',
      children: [
        StreamBuilder<List<Book>>(
          stream: _books,
          builder: (context, snapshot) => Row(
            spacing: 10,
            children: [
              Expanded(
                child: StatTile(value: '${snapshot.data?.length ?? 0}', label: 'книг'),
              ),
              Expanded(
                flex: 2,
                child: StatTile(value: n.voiceName, label: 'голос диктора'),
              ),
            ],
          ),
        ),
        // Сервер голоса только здесь, не во вкладке «Голоса» (Брэд, 21.12.2026).
        ServerCard(narration: n),
        SettingsGroup(
          title: 'Озвучка',
          rows: [
            SettingsRow(label: 'Голос диктора', value: n.voiceName, onTap: voices),
            // Скорость по кругу, как кнопка скорости в плеере.
            SettingsRow(
              label: 'Скорость',
              value: NarrationView.speedLabel(n.speed),
              onTap: () {
                const all = NarrationView.speeds;
                final i = all.indexWhere((s) => s > n.speed + .001);
                n.setSpeed(i < 0 ? all.first : all[i]);
              },
            ),
            SettingsRow(
              label: 'Музыка под голосом',
              value: n.mix.musicOn ? n.track.title : 'выкл',
              onTap: () => n.setMusic(!n.mix.musicOn),
              last: true,
            ),
          ],
        ),
        if (sync != null)
          SettingsGroup(
            title: 'Устройства',
            rows: [
              SettingsRow(
                label: 'Синхронизация',
                value: syncSummary(sync),
                onTap: () => showSyncSheet(context),
                last: true,
              ),
            ],
          ),
        SettingsGroup(
          title: 'Приложение',
          rows: [
            // Без названий полки на главной идут сплошь, полку открывает долгое нажатие.
            SettingsRow(
              label: 'Названия полок на главной',
              value: shelfTitlesOn(n.prefs) ? 'вкл' : 'выкл',
              onTap: () {
                n.prefs.setString('library.shelfTitles', shelfTitlesOn(n.prefs) ? 'off' : 'on');
                shelfTitlesChanges.value++;
                setState(() {});
              },
            ),
            const SettingsRow(label: 'О приложении', value: SettingsScreen.version, last: true),
          ],
        ),
      ],
    );
  }
}
