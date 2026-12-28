import 'dart:async';

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'picture_out.dart';

abstract final class ShareIcons {
  static const picture = 'M4 5h16v14H4zM4 16l5-5 4 4 3-3 4 4';
  static const share = 'M12 15V3M7 8l5-5 5 5M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-7';
}

/// Открыть экран поверх всего приложения: проявляется и чуть поднимается.
Future<void> showOver(BuildContext context, Widget screen) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => screen,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .03),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );

/// Экран готовой картинки: сама картинка, под ней (на компьютере справа) выбор вида,
/// «Сохранить» и «Поделиться».
class PicturePage extends StatefulWidget {
  const PicturePage({
    super.key,
    required this.title,
    required this.fileName,
    required this.size,
    required this.picture,
    this.controls = const [],
  });

  final String title;

  /// Имя файла без расширения.
  final String fileName;

  /// Размер [picture]; на экране она вписывается в свободное место.
  final Size size;
  final Widget picture;
  final List<Widget> controls;

  @override
  State<PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends State<PicturePage> {
  final _key = GlobalKey();
  final _shareKey = GlobalKey();
  bool _busy = false;

  /// Что вышло: видно поверх картинки, а не внизу, где оно закрыло бы кнопки.
  String? _said;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  Future<void> _out(Future<String?> Function(Uint8List png) send) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? said;
    try {
      said = await send(await PictureOut.capture(_key));
    } catch (error) {
      debugPrint('Картинка не ушла: $error');
      said = 'Не получилось. Попробуйте ещё раз';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _said = said;
    });
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _said = null);
    });
  }

  void _save() => unawaited(_out((png) => PictureOut.instance.save(png, widget.fileName)));

  void _share() => unawaited(
    _out((png) async {
      final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
      final origin = box == null ? Rect.zero : box.localToGlobal(Offset.zero) & box.size;
      await PictureOut.instance.share(png, widget.fileName, origin);
      return null;
    }),
  );

  Widget _picture({required double radius}) => FittedBox(
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(color: Graphite.glassShadow, blurRadius: 40, offset: const Offset(0, 18)),
        ],
      ),
      // Скругление только на экране: в файл картинка уходит с прямыми углами.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: RepaintBoundary(
          key: _key,
          child: SizedBox.fromSize(size: widget.size, child: widget.picture),
        ),
      ),
    ),
  );

  Widget get _shareButton =>
      AccentButton(key: _shareKey, label: 'Поделиться', onPressed: _busy ? null : _share);

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + TabPage.windowBar + 12;
    final close = GlassIconButton(
      icon: Icons24.close,
      label: 'Закрыть',
      onPressed: () => Navigator.of(context).maybePop(),
    );
    return Scaffold(
      backgroundColor: Graphite.background,
      body: LayoutBuilder(
        builder: (context, box) {
          final preview = Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned.fill(
                child: Semantics(image: true, label: widget.title, child: _picture(radius: 18)),
              ),
              if (_said case final said?)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Semantics(
                    liveRegion: true,
                    child: Glass(
                      radius: 20,
                      fill: Graphite.sheetFill,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                      child: Text(
                        said,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
            ],
          );
          if (box.maxWidth >= 820) {
            return Row(
              children: [
                Expanded(
                  child: ColoredBox(
                    color: Graphite.glassFill,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(40, top + 16, 40, 40),
                      child: preview,
                    ),
                  ),
                ),
                SizedBox(
                  width: 372,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(28, top + 4, 28, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.title,
                                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                              ),
                            ),
                            close,
                          ],
                        ),
                        const SizedBox(height: 22),
                        Expanded(
                          child: SingleChildScrollView(
                            clipBehavior: Clip.none,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 22,
                              children: widget.controls,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _shareButton,
                        const SizedBox(height: 10),
                        QuietButton(label: 'Сохранить картинку', onPressed: _busy ? null : _save),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(20, top, 20, media.padding.bottom + 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  spacing: 10,
                  children: [
                    close,
                    Expanded(
                      child: Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(child: preview),
                const SizedBox(height: 18),
                for (final control in widget.controls) ...[control, const SizedBox(height: 12)],
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: QuietButton(label: 'Сохранить', onPressed: _busy ? null : _save),
                    ),
                    Expanded(child: _shareButton),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
