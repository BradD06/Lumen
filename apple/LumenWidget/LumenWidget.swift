import SwiftUI
import WidgetKit

@main
struct LumenWidgets: WidgetBundle {
  var body: some Widget { LumenWidget() }
}

/// «Продолжить слушать»: книга, сколько осталось и кнопка.
struct LumenWidget: Widget {
  private var families: [WidgetFamily] {
    #if os(iOS)
      [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular]
    #else
      [.systemSmall, .systemMedium]
    #endif
  }

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: ListenStore.kind, provider: ListenProvider()) { entry in
      ListenView(entry: entry)
    }
    .configurationDisplayName("Продолжить слушать")
    .description("Книга, на которой вы остановились, и кнопка «слушать».")
    .supportedFamilies(families)
    .contentMarginsDisabled()
  }
}

struct ListenEntry: TimelineEntry {
  let date: Date
  var now: ListenNow
  var cover: Picture?
  var back: Picture?
}

struct ListenProvider: TimelineProvider {
  /// На паузе система со временем закрывает приложение: после этого кнопка должна открывать его,
  /// а не слать нажатие в пустоту.
  private let pauseLives: TimeInterval = 15 * 60

  private var sample: ListenEntry {
    ListenEntry(
      date: .now,
      now: ListenNow(
        kind: "book", title: "Ваша книга", line: "Глава 5", left: "Осталось 44 мин",
        short: "44 мин", done: 0.6))
  }

  func placeholder(in context: Context) -> ListenEntry { sample }

  func getSnapshot(in context: Context, completion: @escaping (ListenEntry) -> Void) {
    let entry = current()
    completion(context.isPreview && !entry.now.hasBook ? sample : entry)
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<ListenEntry>) -> Void) {
    var entry = current()
    var entries = [entry]
    if entry.now.live && !entry.now.playing {
      let until = Date(timeIntervalSince1970: entry.now.saved ?? 0)
        .addingTimeInterval(pauseLives)
      entry.now.live = false
      entries =
        until > .now
        ? entries + [
          ListenEntry(date: until, now: entry.now, cover: entry.cover, back: entry.back)
        ] : [entry]
    }
    // Дальше обновляет само приложение.
    completion(Timeline(entries: entries, policy: .never))
  }

  private func current() -> ListenEntry {
    ListenEntry(
      date: .now, now: ListenStore.read(), cover: Picture.load("cover"),
      back: Picture.load("back"))
  }
}

#if os(iOS)
  typealias Picture = UIImage
  extension Image {
    init(picture: Picture) { self.init(uiImage: picture) }
  }
#else
  typealias Picture = NSImage
  extension Image {
    init(picture: Picture) { self.init(nsImage: picture) }
  }
#endif

extension Picture {
  static func load(_ name: String) -> Picture? {
    ListenStore.picture(name).flatMap { Picture(contentsOfFile: $0.path) }
  }
}
