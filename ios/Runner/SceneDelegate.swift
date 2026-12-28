import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// Приложение запустили нажатием на виджет.
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    connectionOptions.urlContexts.forEach { WidgetLink.open($0.url) }
  }

  /// Приложение уже работало. Остальные ссылки (вход через Google) идут дальше, плагинам.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    URLContexts.forEach { WidgetLink.open($0.url) }
  }
}
