import 'package:material_ui/material_ui.dart';

import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'full_player.dart' show BookPanel;

/// Почему голос молчит, целиком, без многоточия (Брэд, 02.01.2027).
class VoiceProblemText extends StatelessWidget {
  const VoiceProblemText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 13, height: 1.35, color: Shade.of(context).textMuted));
}

/// Карточка над плеером открытой книги: что случилось с голосом и чего ждать.
class VoiceProblemCard extends StatelessWidget {
  const VoiceProblemCard({super.key, required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = Shade.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(BookPanel.margin, 0, BookPanel.margin, 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: BookPanel.maxWidth),
        child: Glass(
          radius: 24,
          blur: 44,
          fill: c.panelFill,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.text),
                ),
                VoiceProblemText(text),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
