import 'package:material_ui/material_ui.dart';

import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'cloud_account.dart';
import 'sync_controller.dart';
import 'sync_scope.dart';

/// Подпись строки «Синхронизация» в профиле.
String syncSummary(SyncController sync) {
  if (!sync.signedIn) return sync.phase == SyncPhase.failed ? 'войдите снова' : 'выкл';
  return switch (sync.phase) {
    SyncPhase.syncing => 'синхронизирую…',
    SyncPhase.offline => 'нет связи',
    SyncPhase.failed => 'ошибка',
    _ => sync.provider?.title ?? 'вкл',
  };
}

/// Когда последний раз синхронизировали, по-человечески.
String lastSyncLabel(DateTime? last, DateTime now) {
  if (last == null) return 'Ещё не синхронизировали';
  final ago = now.difference(last);
  if (ago.inMinutes < 1) return 'Синхронизировано только что';
  if (ago.inHours < 1) return 'Синхронизировано ${ago.inMinutes} мин назад';
  if (ago.inDays < 1) return 'Синхронизировано ${ago.inHours} ч назад';
  return 'Синхронизировано ${last.day.toString().padLeft(2, '0')}.'
      '${last.month.toString().padLeft(2, '0')}';
}

/// Окно «Синхронизация»: вход через Google (Apple ID — позже) и что сейчас с ней.
Future<void> showSyncSheet(BuildContext context) => showGlassDialog<void>(
  context,
  maxHeight: 620,
  builder: (_) => SyncScope(controller: SyncScope.of(context), child: const SyncPanel()),
);

class SyncPanel extends StatefulWidget {
  const SyncPanel({super.key});

  @override
  State<SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends State<SyncPanel> {
  bool _busy = false;
  String? _message;

  Future<void> _signIn(SyncController sync, CloudProvider provider) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final error = await sync.signIn(provider);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = error;
    });
  }

  Future<void> _deleteCloud(SyncController sync) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить данные из облака?'),
        content: const Text(
          'Скрытая папка Lumen в вашем облаке станет пустой, и это устройство выйдет из '
          'аккаунта. Книги и полки на этом устройстве останутся. На других устройствах '
          'выйдите из синхронизации раньше, иначе они запишут свои данные снова.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Graphite.danger),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final error = await sync.deleteCloud();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = error ?? 'Данные Lumen удалены из облака';
    });
  }

  @override
  Widget build(BuildContext context) {
    final sync = SyncScope.of(context);
    if (sync == null) return const SizedBox.shrink();
    final user = sync.user;
    const muted = TextStyle(fontSize: 14, height: 1.35, color: Graphite.textMuted);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          const Text('Синхронизация', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const Text(
            'Место в книге и в прослушивании, библиотека вместе с файлами книг, полки '
            'с украшениями, минуты чтения и настройки — одинаковые на всех устройствах. '
            'Всё хранится в вашем облаке, в скрытой папке Lumen. Озвучка не копируется: '
            'её проще получить с сервера заново.',
            style: muted,
          ),
          if (user != null) ...[
            Glass(
              radius: 16,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  spacing: 12,
                  children: [
                    _Badge(provider: sync.provider ?? CloudProvider.google),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            user.name ?? user.email ?? sync.provider?.title ?? '',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            [
                              if (user.name != null && user.email != null) user.email!,
                              sync.provider?.storage ?? '',
                            ].join(' · '),
                            style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Text(
              sync.phase == SyncPhase.syncing
                  ? 'Синхронизирую…'
                  : sync.error ?? lastSyncLabel(sync.lastSync, DateTime.now()),
              style: muted.copyWith(
                color: sync.error != null && sync.phase != SyncPhase.syncing
                    ? Graphite.text
                    : Graphite.textMuted,
              ),
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: AccentButton(
                    label: 'Синхронизировать',
                    onPressed: sync.phase == SyncPhase.syncing ? null : sync.syncNow,
                  ),
                ),
                Expanded(
                  child: QuietButton(label: 'Выйти', onPressed: sync.signOut),
                ),
              ],
            ),
            TextButton(
              onPressed: _busy ? null : () => _deleteCloud(sync),
              style: TextButton.styleFrom(foregroundColor: Graphite.danger),
              child: Text(_busy ? 'Удаляю…' : 'Удалить данные из облака'),
            ),
          ] else ...[
            if (sync.error != null) Text(sync.error!, style: muted.copyWith(color: Graphite.text)),
            for (final provider in CloudProvider.values)
              // Облако, которого в этой версии нет, не показываем: App Store не пропускает «скоро».
              if (provider != CloudProvider.apple || sync.accountFor(provider).available)
                _SignInButton(
                  account: sync.accountFor(provider),
                  busy: _busy,
                  onPressed: () => _signIn(sync, provider),
                ),
          ],
          if (_message != null) Text(_message!, style: muted.copyWith(color: Graphite.text)),
        ],
      ),
    );
  }
}

class _SignInButton extends StatelessWidget {
  const _SignInButton({required this.account, required this.busy, required this.onPressed});

  final CloudAccount account;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final google = account.provider == CloudProvider.google;
    final label = google ? 'Войти через Google' : 'Войти с Apple ID';
    final enabled = account.available && !busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        google
            ? AccentButton(label: label, onPressed: enabled ? onPressed : null)
            : QuietButton(label: label, onPressed: enabled ? onPressed : null),
        if (account.unavailableReason case final reason?)
          Text(
            reason,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Graphite.textFaint),
          ),
      ],
    );
  }
}

/// Кружок с буквой облака: G или .
class _Badge extends StatelessWidget {
  const _Badge({required this.provider});

  final CloudProvider provider;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: Graphite.accent, shape: BoxShape.circle),
    child: provider == CloudProvider.google
        ? const Text(
            'G',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Graphite.onAccent),
          )
        : const Icon(Icons.cloud_outlined, size: 20, color: Graphite.onAccent),
  );
}
