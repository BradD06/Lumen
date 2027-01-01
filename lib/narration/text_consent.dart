import 'package:material_ui/material_ui.dart';

import '../app_links.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';

/// Перед первой озвучкой: текст книги уходит серверу голоса. App Store (5.1.2) и Google Play
/// требуют сказать об этом прямо и получить согласие. `true` — можно, `false` — читать
/// системным голосом, `null` — окно закрыли, ничего не меняется.
Future<bool?> showTextConsent(BuildContext context) => showGlassDialog<bool>(
  context,
  builder: (context) {
    final text = TextStyle(fontSize: 15, height: 1.4, color: Graphite.textMuted);
    // Кнопки видны всегда, прокручивается только текст (крупный шрифт, маленький экран).
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Text(
                    'Голос Lumen — это нейросеть',
                    style: TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Чтобы прочитать книгу вслух, приложение отправляет её текст, название и '
                    'автора на сервер голоса Lumen. Там нейросеть превращает текст в звук, и он '
                    'возвращается на ваше устройство. По тексту же один раз подбирается музыка '
                    'к сценам.',
                    style: text,
                  ),
                  Text(
                    'Рекламы нет, книги никому не продаются и не показываются другим людям.',
                    style: text,
                  ),
                  Text(
                    'Системный голос читает прямо на устройстве, текст никуда не уходит. Голос '
                    'можно поменять в любой момент.',
                    style: text,
                  ),
                ],
              ),
            ),
          ),
          AccentButton(label: 'Согласен, слушать', onPressed: () => Navigator.pop(context, true)),
          QuietButton(
            label: 'Читать системным голосом',
            onPressed: () => Navigator.pop(context, false),
          ),
          TextButton(
            onPressed: () => openAppLink(AppLinks.privacy),
            style: TextButton.styleFrom(foregroundColor: Graphite.textMuted),
            child: const Text('Политика конфиденциальности'),
          ),
        ],
      ),
    );
  },
);
