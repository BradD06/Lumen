import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Уведомление «книга готова» видно и когда приложение открыто.
    UNUserNotificationCenter.current().delegate = self
    keepPhrasesOutOfBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Озвученные фразы (до 2 ГБ) сервер сделает заново: в копию iCloud им нельзя (правила
  /// хранения данных App Store). Книги, полки и места остаются в копии.
  private func keepPhrasesOutOfBackup() {
    guard
      let support = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
      ).first
    else { return }
    var phrases = support.appendingPathComponent("phrases", isDirectory: true)
    try? FileManager.default.createDirectory(at: phrases, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? phrases.setResourceValues(values)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    iconChannel(engineBridge.applicationRegistrar.messenger())
  }

  /// Иконка в цветах стиля приложения (lib/theme/app_icon.dart). iPhone сам сообщает о смене,
  /// поэтому ставим её, только если она другая.
  private func iconChannel(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "lumen/icon", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "set" else { return result(FlutterMethodNotImplemented) }
        let name = (call.arguments as? Bool) == true ? "AppIconLight" : nil
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != name else { return result(false) }
        app.setAlternateIconName(name) { error in result(error == nil) }
      }
  }
}
