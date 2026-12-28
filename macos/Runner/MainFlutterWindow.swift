import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // Приложение тянется под заголовок, три кнопки окна лежат в его полосе.
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.styleMask.insert(.fullSizeContentView)
    self.appearance = NSAppearance(named: .darkAqua)
    self.minSize = NSSize(width: 420, height: 560)

    RegisterGeneratedPlugins(registry: flutterViewController)
    WidgetLink.attach(flutterViewController.engine.binaryMessenger)
    FlutterMethodChannel(
      name: "lumen/icon", binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setMethodCallHandler { [weak self] call, result in
      guard call.method == "set" else { return result(FlutterMethodNotImplemented) }
      let light = (call.arguments as? Bool) == true
      // Кнопки окна и системные меню — в цветах стиля; `nil` возвращает основную иконку в доке.
      self?.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
      NSApp.applicationIconImage = light ? NSImage(named: "DockIconLight") : nil
      result(true)
    }

    super.awakeFromNib()
  }
}
