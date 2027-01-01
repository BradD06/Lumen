import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account_controller.dart';
import '../account/subscription_sheet.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../profile/avatar.dart';
import '../profile/avatar_sheet.dart';
import '../reader/narration_controls.dart' show NarrationView;
import '../reading/reader_controls.dart' show Segments;
import '../recap/calendar_screen.dart';
import '../recap/recap_screen.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../sync/sync_controller.dart';
import '../sync/sync_scope.dart';
import '../sync/sync_sheet.dart';
import '../theme/app_style.dart';
import '../theme/graphite.dart';
import 'about_group.dart';
import 'goal_card.dart';
import 'server_card.dart';
import 'tab_page.dart';

/// Профиль в стиле Apple Music (Брэд, 02.12.2026): плитки с числами сверху,
/// ниже группы строк со стрелкой «›».
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Library? _library;
  Stream<List<Book>>? _books;

  /// Открыта карточка своего сервера голоса.
  bool _server = false;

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
    final account = AccountScope.of(context);
    // Свой сервер нужен немногим: без него карточка спрятана за строкой внизу «Озвучки».
    final server = account == null || _server || n.savedServers.isNotEmpty;
    return TabPage(
      title: _ProfileHeader.untitled,
      showTitle: false,
      children: [
        PageColumns(
          parts: [
            [
              const _ProfileHeader(),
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
              GoalCard(store: _library!.store),
              SettingsGroup(
                rows: [
                  SettingsRow(
                    label: 'Календарь чтения',
                    value: 'дни и минуты',
                    onTap: () => showCalendar(context),
                  ),
                  SettingsRow(
                    label: 'Итоги',
                    value: 'месяц и год',
                    onTap: () => showRecap(context),
                    last: true,
                  ),
                ],
              ),
            ],
            [
              const _StyleGroup(),
              // Сервер голоса только здесь, не во вкладке «Голоса» (Брэд, 21.12.2026).
              if (account != null) AccountGroup(controller: account),
              if (server) ServerCard(narration: n),
            ],
            [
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
                    value: n.mix.musicOn ? n.track?.title ?? 'По сценам' : 'выкл',
                    onTap: () => n.setMusic(!n.mix.musicOn),
                    last: server,
                  ),
                  if (!server)
                    SettingsRow(
                      label: 'Свой сервер голоса',
                      value: 'нет',
                      onTap: () => setState(() => _server = true),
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
              const AboutGroup(),
            ],
          ],
        ),
      ],
    );
  }
}

/// «Стиль приложения» (Брэд, 23.12.2026): светлый, тёмный или как в системе.
class _StyleGroup extends StatelessWidget {
  const _StyleGroup();

  @override
  Widget build(BuildContext context) {
    final scope = StyleScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            'Стиль приложения',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: .4,
              color: Graphite.textMuted,
            ),
          ),
        ),
        Segments<AppStyle>(
          big: true,
          values: [for (final s in AppStyle.values) (s, s.title)],
          value: scope.style,
          onChanged: (s) => scope.style = s,
        ),
      ],
    );
  }
}

/// Верх профиля (Брэд, 21.12.2026): большое фото с кнопкой-камерой, имя и облако.
/// Нажатие на фото — «Фото профиля».
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  static const untitled = 'Профиль и настройки';
  static const _camera = 'M4 8h4l1.5-2h5L16 8h4v11H4zM12 16a3 3 0 1 0 0-6 3 3 0 0 0 0 6';

  static String _cloud(SyncController sync) {
    if (!sync.signedIn) {
      return sync.phase == SyncPhase.failed ? 'Нужно войти ещё раз' : 'Вход не выполнен';
    }
    final state = switch (sync.phase) {
      SyncPhase.syncing => 'синхронизирую…',
      SyncPhase.offline => 'нет связи',
      SyncPhase.failed => 'ошибка синхронизации',
      _ => 'синхронизация включена',
    };
    return '${sync.provider?.title ?? ''} · $state';
  }

  @override
  Widget build(BuildContext context) {
    final avatar = AvatarScope.of(context);
    final sync = SyncScope.of(context);
    final photo = avatar.photo;
    final user = avatar.user;
    return Column(
      children: [
        Tooltip(
          message: 'Изменить фото',
          excludeFromSemantics: true,
          child: Semantics(
            button: true,
            label: 'Изменить фото',
            child: FocusRing(
              radius: 52,
              onActivate: () => showAvatarSheet(context),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showAvatarSheet(context),
                child: ExcludeSemantics(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AvatarCircle(
                        size: 104,
                        photo: photo == null ? null : MemoryImage(photo),
                        letter: avatar.letter,
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Graphite.accent,
                            border: Border.all(
                              color: Graphite.background,
                              width: 3,
                              strokeAlign: BorderSide.strokeAlignOutside,
                            ),
                          ),
                          child: LineIcon(_camera, size: 18, color: Graphite.onAccent),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          user?.name ?? user?.email ?? untitled,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, height: 1.2, fontWeight: FontWeight.w700),
        ),
        if (sync != null) ...[
          const SizedBox(height: 2),
          Text(_cloud(sync), style: TextStyle(fontSize: 14, color: Graphite.textMuted)),
        ],
      ],
    );
  }
}
