import Foundation

#if os(iOS)
  import Flutter
  import UIKit
#else
  import Cocoa
  import FlutterMacOS
#endif

/// Канал между виджетом и приложением (lib/widget/widget_bridge.dart).
@MainActor
enum WidgetLink {
  private static var channel: FlutterMethodChannel?
  private static var listening = false
  private static var pending: String?
  private static var closing: NSObjectProtocol?

  static func attach(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "lumen/widget", binaryMessenger: messenger)
    self.channel = channel
    listening = false
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "ready":
        listening = true
        result(pending)
        pending = nil
      case "show":
        show(call.arguments as? [String: Any] ?? [:])
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    ListenTap.send = send
    #if os(iOS)
      let name = UIApplication.willTerminateNotification
    #else
      let name = NSApplication.willTerminateNotification
    #endif
    if closing == nil {
      closing = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
        _ in ListenStore.asleep()
      }
    }
  }

  /// Виджет открыл приложение ссылкой lumen://toggle, lumen://open, lumen://next, lumen://add.
  static func open(_ url: URL) {
    guard url.scheme == "lumen", let command = url.host else { return }
    if !send(command) { pending = command }
  }

  private static func send(_ command: String) -> Bool {
    guard let channel, listening else { return false }
    channel.invokeMethod("command", arguments: command)
    return true
  }

  private static func show(_ arguments: [String: Any]) {
    guard let text = arguments["state"] as? String,
      let state = try? JSONDecoder().decode(ListenNow.self, from: Data(text.utf8))
    else { return }
    ListenStore.write(
      state,
      cover: (arguments["cover"] as? FlutterStandardTypedData)?.data,
      back: (arguments["back"] as? FlutterStandardTypedData)?.data)
  }
}
