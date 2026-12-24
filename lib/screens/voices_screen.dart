import 'package:material_ui/material_ui.dart';

import '../account/account_controller.dart';
import '../narration/narration_scope.dart';
import '../narration/voice_preview.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'tab_page.dart';
import 'voice_gallery.dart';

/// «Голоса»: цветные карточки и список голосов сервера (`VoiceGallery`), «Создать голос».
/// Сервер голоса подключается только в «Профиле и настройках» (Брэд, 21.12.2026); без
/// сервера здесь одна строка со ссылкой туда.
class VoicesScreen extends StatefulWidget {
  const VoicesScreen({super.key});

  @override
  State<VoicesScreen> createState() => _VoicesScreenState();
}

class _VoicesScreenState extends State<VoicesScreen> {
  VoicePreview? _preview;

  @override
  void dispose() {
    _preview?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final preview = _preview ??= VoicePreview(n);
    return TabPage(
      title: 'Голоса',
      maxWidth: 640,
      children: [
        if (n.serverLink == null)
          // Голос Lumen подключается сам, ему нужен только интернет.
          AccountScope.of(context) == null
              ? const _NoServer()
              : Text(
                  'Жду голоса Lumen: они появятся сами, нужен только интернет. «Слушать» тоже '
                  'дождётся.',
                  style: TextStyle(fontSize: 14, height: 1.4, color: Graphite.textMuted),
                ),
        VoiceGallery(narration: n, preview: preview),
      ],
    );
  }
}

class _NoServer extends StatelessWidget {
  const _NoServer();

  @override
  Widget build(BuildContext context) => Glass(
    radius: 22,
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(
          'Голоса Lumen приходят с сервера голоса. Подключите его в настройках, а пока книги '
          'читает системный голос устройства.',
          style: TextStyle(fontSize: 14, height: 1.4, color: Graphite.textMuted),
        ),
        QuietButton(
          label: 'Открыть настройки',
          onPressed: () => TabSwitcher.of(context)(AppTab.profile),
        ),
      ],
    ),
  );
}
