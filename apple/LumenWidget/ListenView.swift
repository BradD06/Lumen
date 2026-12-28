import SwiftUI
import WidgetKit

struct ListenView: View {
  let entry: ListenEntry
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var scheme

  private var now: ListenNow { entry.now }
  private var look: Look { Look(dark: scheme == .dark, now: now) }

  var body: some View {
    content
      .containerBackground(for: .widget) { back }
      .widgetURL(link)
  }

  @ViewBuilder private var content: some View {
    switch family {
    #if os(iOS)
      case .accessoryRectangular: LockLine(now: now)
      case .accessoryCircular: LockRing(now: now)
    #endif
    default:
      if !now.hasBook {
        EmptyShelf(look: look)
      } else if family == .systemSmall {
        SmallBook(entry: entry, look: look)
      } else {
        WideBook(entry: entry, look: look)
      }
    }
  }

  /// Нажатие мимо кнопки. На маленьком виджете и экране блокировки ссылка одна на весь виджет,
  /// поэтому там она сразу слушает, если приложение закрыто.
  private var link: URL {
    if !now.hasBook { return .lumen("add") }
    if now.finished { return .lumen("next") }
    return .lumen(family == .systemMedium || now.live ? "open" : "toggle")
  }

  @ViewBuilder private var back: some View {
    if now.hasBook {
      ZStack {
        look.base
        if let picture = entry.back {
          Color.clear.overlay { Image(picture: picture).resizable().scaledToFill() }.clipped()
        }
        look.shade
      }
    } else {
      look.base
    }
  }
}

extension URL {
  static func lumen(_ command: String) -> URL { URL(string: "lumen://\(command)")! }
}

extension Color {
  init(argb: UInt32) {
    self.init(
      .sRGB, red: Double(argb >> 16 & 255) / 255, green: Double(argb >> 8 & 255) / 255,
      blue: Double(argb & 255) / 255, opacity: Double(argb >> 24) / 255)
  }
}

/// Цвета тёмного и светлого стиля (те же в android/app/src/main/res/values*/colors.xml).
struct Look {
  let dark: Bool
  let now: ListenNow

  var base: Color { Color(argb: dark ? 0xFF34_3B43 : 0xFFF3_F6F7) }
  var shade: Color { Color(argb: dark ? 0x9E18_1A1E : 0xCCEC_F1F3) }
  var text: Color { Color(argb: dark ? 0xFFF4_F6F7 : 0xFF14_181C) }
  var muted: Color { Color(argb: dark ? 0xFFD3_D9DD : 0xFF43_4C54) }
  var accent: Color { Color(argb: dark ? now.dark : now.light) }
  var onAccent: Color { Color(argb: dark ? 0xFF10_181B : 0xFFFF_FFFF) }
  var quiet: Color { Color(argb: dark ? 0x29FF_FFFF : 0x1F14_1E28) }
}

private struct WideBook: View {
  let entry: ListenEntry
  let look: Look

  var body: some View {
    GeometryReader { box in
      let height = box.size.height - 42
      HStack(alignment: .bottom, spacing: 16) {
        Cover(entry: entry, look: look, height: height)
        VStack(alignment: .leading, spacing: 0) {
          Text(entry.now.title)
            .font(.system(size: 18, weight: .heavy))
            .foregroundStyle(look.text)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
          Spacer(minLength: 4)
          HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
              Text(entry.now.line)
              Text(entry.now.left)
            }
            .font(.system(size: 13))
            .foregroundStyle(look.muted)
            .lineLimit(1)
            Spacer(minLength: 0)
            ListenButton(now: entry.now, look: look, size: 50, links: true)
          }
        }
        .frame(height: height)
      }
      .padding([.horizontal, .bottom], 16)
      .frame(width: box.size.width, height: box.size.height, alignment: .bottomLeading)
    }
  }
}

private struct SmallBook: View {
  let entry: ListenEntry
  let look: Look

  var body: some View {
    GeometryReader { box in
      let height = box.size.width * 0.75
      HStack(alignment: .bottom, spacing: 6) {
        Cover(entry: entry, look: look, height: height)
        VStack(alignment: .trailing, spacing: 0) {
          Text(entry.now.short)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(look.text)
            .multilineTextAlignment(.trailing)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
          Spacer(minLength: 4)
          ListenButton(now: entry.now, look: look, size: 42, links: false)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .frame(height: height)
      }
      .padding([.horizontal, .bottom], 14)
      .frame(width: box.size.width, height: box.size.height, alignment: .bottomLeading)
    }
  }
}

private struct EmptyShelf: View {
  let look: Look

  var body: some View {
    VStack(alignment: .leading) {
      Text("Добавьте книгу, и она будет ждать здесь")
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(look.text)
        .minimumScaleFactor(0.8)
      Spacer(minLength: 4)
      Image(systemName: "plus")
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(look.text)
        .frame(width: 42, height: 42)
        .background(look.quiet, in: Circle())
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel("Добавить книгу")
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

/// Обложка с закладкой: чем правее, тем дальше место; у дочитанной золотая с галочкой.
private struct Cover: View {
  let entry: ListenEntry
  let look: Look
  let height: CGFloat

  var body: some View {
    let width = height / 1.5
    let finished = entry.now.done >= 1
    let tab = width * (finished ? 0.24 : 0.19)
    let tall = min(tab * 0.82, 14)
    picture
      .frame(width: width, height: height)
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      .background(alignment: .topLeading) {
        if entry.now.done > 0 {
          RoundedRectangle(cornerRadius: tab * 0.22)
            .fill(finished ? Color(argb: 0xFFF0_C35A) : Color(argb: entry.now.dark))
            .frame(width: tab, height: tall + 8)
            .overlay(alignment: .top) {
              if finished {
                Image(systemName: "checkmark")
                  .font(.system(size: tall * 0.62, weight: .heavy))
                  .foregroundStyle(Color(argb: 0xFF2A_1E05))
                  .frame(height: tall)
              }
            }
            .offset(x: 8 + (width - tab - 16) * min(entry.now.done, 1), y: -tall)
        }
      }
      .accessibilityHidden(true)
  }

  @ViewBuilder private var picture: some View {
    if let cover = entry.cover {
      if #available(iOS 18.0, macOS 15.0, *) {
        // На экране «в один цвет» обложка остаётся собой.
        Image(picture: cover).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
      } else {
        Image(picture: cover).resizable().scaledToFill()
      }
    } else {
      Color(argb: 0xFF5B_7EB0)
    }
  }
}

private struct ListenButton: View {
  let now: ListenNow
  let look: Look
  let size: CGFloat
  /// На широком виджете у кнопки может быть своя ссылка, на маленьком — нет.
  let links: Bool

  var body: some View {
    if now.finished {
      if links { Link(destination: .lumen("next")) { circle } } else { circle }
    } else if now.live {
      Button(intent: ToggleListening()) { circle }.buttonStyle(.plain)
    } else if links {
      Link(destination: .lumen("toggle")) { circle }
    } else {
      circle
    }
  }

  private var circle: some View {
    Image(systemName: now.symbol)
      .font(.system(size: size * 0.4, weight: .bold))
      .foregroundStyle(now.finished ? look.text : look.onAccent)
      .frame(width: size, height: size)
      .background(now.finished ? look.quiet : look.accent, in: Circle())
      .accessibilityLabel(now.action)
  }
}

extension ListenNow {
  var symbol: String {
    finished ? "chevron.right" : playing ? "pause.fill" : "play.fill"
  }

  var action: String {
    finished ? "Что послушать дальше" : playing ? "Пауза" : "Слушать «\(title)»"
  }
}

#if os(iOS)
  /// Экран блокировки: название и сколько осталось.
  private struct LockLine: View {
    let now: ListenNow

    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        Text(now.hasBook ? now.title : "Добавьте книгу")
          .font(.headline)
          .lineLimit(2)
          .widgetAccentable()
        if now.hasBook {
          Text(now.finished ? "Дочитана" : now.left)
            .font(.subheadline)
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  /// Экран блокировки: кнопка в кольце пройденного.
  private struct LockRing: View {
    let now: ListenNow

    var body: some View {
      if now.live && !now.finished {
        Button(intent: ToggleListening()) { ring }.buttonStyle(.plain)
      } else {
        ring
      }
    }

    private var ring: some View {
      ZStack {
        AccessoryWidgetBackground().clipShape(Circle())
        Circle().stroke(.primary.opacity(0.3), lineWidth: 5).padding(3)
        Circle()
          .trim(from: 0, to: min(now.done, 1))
          .stroke(.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
          .rotationEffect(.degrees(-90))
          .padding(3)
          .widgetAccentable()
        Image(systemName: now.hasBook ? now.symbol : "plus")
          .font(.system(size: 20, weight: .bold))
      }
      .accessibilityElement()
      .accessibilityLabel(now.hasBook ? now.action : "Добавить книгу")
      .accessibilityValue("Пройдено \(Int((now.done * 100).rounded())) %")
    }
  }
#endif
