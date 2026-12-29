import 'dart:async';
import 'dart:io';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../screens/tab_page.dart';
import 'widgets.dart';

/// Есть ли сканер на этом устройстве: на Windows камеру не читаем, там номер вводят.
bool get canScanIsbn => Platform.isIOS || Platform.isAndroid || Platform.isMacOS;

/// Навести камеру на штрихкод книги; `null` — закрыли без номера.
Future<Isbn?> scanIsbn(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<Isbn>(fullscreenDialog: true, builder: (_) => const _ScannerPage()));

class _ScannerPage extends StatefulWidget {
  const _ScannerPage();

  @override
  State<_ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<_ScannerPage> with WidgetsBindingObserver {
  final _camera = MobileScannerController(autoStart: false, formats: const [BarcodeFormat.ean13]);
  StreamSubscription<BarcodeCapture>? _codes;
  var _done = false;

  /// Прочитан штрихкод, но это не книга.
  var _foreign = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _codes = _camera.barcodes.listen(_onCodes, onError: (_) {});
    unawaited(_camera.start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Окно с вопросом о камере тоже меняет состояние: до разрешения не трогаем.
    if (!_camera.value.hasCameraPermission) return;
    if (state == AppLifecycleState.resumed) {
      if (!_camera.value.isStarting) unawaited(_camera.start());
    } else if (state == AppLifecycleState.inactive) {
      unawaited(_camera.stop());
    }
  }

  void _onCodes(BarcodeCapture capture) {
    if (_done || !mounted) return;
    for (final code in capture.barcodes) {
      final isbn = Isbn.tryParse(code.rawValue ?? '');
      if (isbn != null) {
        _done = true;
        Navigator.of(context).pop(isbn);
        return;
      }
    }
    if (capture.barcodes.isNotEmpty && !_foreign) setState(() => _foreign = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_codes?.cancel());
    unawaited(_camera.dispose());
    super.dispose();
  }

  static String _problem(MobileScannerException e) => switch (e.errorCode) {
    MobileScannerErrorCode.permissionDenied =>
      'Нет доступа к камере. Разрешите его для Lumen в настройках устройства '
          'или введите номер вручную.',
    MobileScannerErrorCode.unsupported =>
      'На этом устройстве нет подходящей камеры. Введите номер вручную.',
    _ => 'Камера не включилась. Закройте это окно и попробуйте ещё раз или введите номер вручную.',
  };

  // Поверх камеры всегда светлый текст на тёмном, в обоих стилях.
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _camera,
            placeholderBuilder: (_) => const ColoredBox(color: Colors.black),
            errorBuilder: (_, e) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _problem(e),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, height: 1.45, color: Colors.white),
                ),
              ),
            ),
            overlayBuilder: (_, _) => Center(
              child: Container(
                width: 290,
                height: 170,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            top: media.padding.top + TabPage.windowBar + 12,
            child: GlassIconButton(
              icon: Icons24.close,
              label: 'Закрыть',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: media.padding.bottom + 32,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xB3000000),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  _foreign
                      ? 'Это не книжный штрихкод. Нужен тот, что начинается на 978 или 979.'
                      : 'Наведите камеру на штрихкод на обложке книги',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, height: 1.35, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
