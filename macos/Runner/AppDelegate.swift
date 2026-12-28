import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// Нажали на виджет.
  override func application(_ application: NSApplication, open urls: [URL]) {
    super.application(application, open: urls)
    urls.forEach(WidgetLink.open)
  }
}
