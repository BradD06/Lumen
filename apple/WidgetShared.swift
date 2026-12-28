import AppIntents
import Foundation
import WidgetKit

/// Общее для приложения и виджета «Продолжить слушать» на iPhone и Mac: что показать, где это
/// лежит и кнопка «слушать / пауза». Слова и картинки готовит приложение (lib/widget/).
struct ListenNow: Codable {
  var kind = "empty"
  var title = ""
  var line = ""
  var left = ""
  var short = ""
  var done = 0.0
  var playing = false
  var live = false
  /// Акцент обложки для тёмного и светлого стиля, ARGB.
  var dark: UInt32 = 0xFFB4_DDE8
  var light: UInt32 = 0xFF1F_5264

  /// Когда это записано, секунды с 1970 года.
  var saved: Double? = nil

  var hasBook: Bool { kind != "empty" }
  var finished: Bool { kind == "done" }
}

/// Папка, которую видят и приложение, и виджет. Книг, ключей и входа в ней нет.
enum ListenStore {
  static let kind = "LumenWidget"

  /// Имя папки задаёт сборка (LUMEN_GROUP). На Mac без постоянной подписи общей папки нет:
  /// система спрашивала бы доступ при каждом запуске.
  private static var folder: URL? {
    guard let group = Bundle.main.object(forInfoDictionaryKey: "LumenGroup") as? String,
      !group.isEmpty, !group.hasPrefix("local.")
    else { return nil }
    return FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: group)?
      .appendingPathComponent("widget", isDirectory: true)
  }

  static func picture(_ name: String) -> URL? { folder?.appendingPathComponent("\(name).png") }

  static func read() -> ListenNow {
    guard let file = folder?.appendingPathComponent("state.json"),
      let data = try? Data(contentsOf: file),
      let state = try? JSONDecoder().decode(ListenNow.self, from: data)
    else { return ListenNow() }
    return state
  }

  static func write(_ state: ListenNow, cover: Data? = nil, back: Data? = nil) {
    guard let folder else { return }
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      if let cover, let file = picture("cover") { try cover.write(to: file, options: .atomic) }
      if let back, let file = picture("back") { try back.write(to: file, options: .atomic) }
      var state = state
      state.saved = Date().timeIntervalSince1970
      try JSONEncoder().encode(state)
        .write(to: folder.appendingPathComponent("state.json"), options: .atomic)
      WidgetCenter.shared.reloadTimelines(ofKind: kind)
    } catch {
      NSLog("Виджет не записан: \(error)")
    }
  }

  /// Приложение закрыто: кнопка виджета теперь открывает его.
  static func asleep() {
    var state = read()
    guard state.live else { return }
    state.live = false
    state.playing = false
    write(state)
  }
}

/// Нажатие, которое нужно отдать приложению. Пусто, пока его экран не открыт.
enum ListenTap {
  @MainActor static var send: ((String) -> Bool)?
}

/// «Слушать» и «Пауза» на виджете, пока книга открыта в приложении. Действие звуковое, поэтому
/// система выполняет его внутри приложения и не открывает экран.
@available(iOS 17.0, macOS 14.0, *)
struct ToggleListening: AudioPlaybackIntent {
  static let title: LocalizedStringResource = "Слушать или пауза"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    if await MainActor.run(body: { ListenTap.send?("toggle") ?? false }) {
      // Приложение запишет новое состояние; после ответа система перерисует виджет.
      try? await Task.sleep(nanoseconds: 700_000_000)
    } else {
      ListenStore.asleep()
    }
    return .result()
  }
}
