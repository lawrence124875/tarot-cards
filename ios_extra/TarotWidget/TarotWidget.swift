import SwiftUI
import WidgetKit

// 光穗塔羅 iOS 桌面小工具（對應 Android scripts/android_widgets/TarotWidgets.kt）。
// App 開啟時把內容寫進 App Group（lib/app/home_widget_sync.dart）；這裡依日期決定顯示，
// 午夜換日由 timeline 處理，不需 App 在背景執行。
// - 今日一張：今天抽過顯示牌圖、牌名、肯定語；否則顯示牌背與「翻開今天的牌」。
// - 今日流日：App 預先算 45 天（每行「日期<TAB>數字<TAB>主題」）；沒有生日顯示「輸入生日」。

private let gold = Color(red: 0xE2 / 255, green: 0xAE / 255, blue: 0x5C / 255)
private let ink = Color(red: 0xF2 / 255, green: 0xE8 / 255, blue: 0xD8 / 255)
private let muted = Color(red: 0xD9 / 255, green: 0xCD / 255, blue: 0xBA / 255)
private let bg = Color(red: 0x1F / 255, green: 0x23 / 255, blue: 0x38 / 255)
private let backColor = Color(red: 0x4A / 255, green: 0x3E / 255, blue: 0x73 / 255)

private func dayKey(_ d: Date) -> String {
  let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
  return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
}

private func midnight(after d: Date, plus days: Int = 1) -> Date {
  let start = Calendar.current.startOfDay(for: d)
  return (Calendar.current.date(byAdding: .day, value: days, to: start) ?? start.addingTimeInterval(Double(days) * 86400))
    .addingTimeInterval(5)
}

private var store: UserDefaults? { UserDefaults(suiteName: TarotGroup.readId) }

private func text(_ key: String, _ fallback: String = "") -> String {
  let s = store?.string(forKey: key) ?? ""
  return s.isEmpty ? fallback : s
}

private func image(_ name: String) -> UIImage? {
  // App 用 home_widget 存成二進位 PNG（舊版存檔案，一併相容）
  if let d = store?.data(forKey: name), let img = UIImage(data: d) { return img }
  guard let url = TarotGroup.file(name, group: TarotGroup.readId) else { return nil }
  return UIImage(contentsOfFile: url.path)
}

/// 讀不到 App 寫入的資料時顯示（方便側載測試時找原因）：小工具看得到的群組。
struct Diagnose: View {
  private var info: String {
    var groups = "(no provision)"
    if let raw = TarotGroup.raw { groups = raw.isEmpty ? "(no groups)" : raw.joined(separator: ", ") }
    let app: String = UserDefaults(suiteName: TarotGroup.base)?.string(forKey: "app_groups") ?? "-"
    return "⚠︎ " + groups + " | app: " + app
  }

  var body: some View {
    if store?.string(forKey: "daily_title") == nil {
      Text(info).font(.system(size: 8)).foregroundColor(muted).lineLimit(3)
    }
  }
}

// MARK: 今日一張

struct DailyEntry: TimelineEntry {
  let date: Date
  let drawn: Bool
}

struct DailyProvider: TimelineProvider {
  func make(_ t: Date) -> DailyEntry {
    DailyEntry(date: t, drawn: text("daily_day") == dayKey(t))
  }

  func placeholder(in context: Context) -> DailyEntry { make(Date()) }

  func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) { completion(make(Date())) }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
    let now = Date()
    let next = midnight(after: now)
    completion(Timeline(entries: [make(now), make(next)], policy: .after(next)))
  }
}

struct CardImage: View {
  let img: UIImage?
  let reversed: Bool

  var body: some View {
    if let img = img {
      Image(uiImage: img).resizable().aspectRatio(contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .rotationEffect(.degrees(reversed ? 180 : 0))
    } else {
      RoundedRectangle(cornerRadius: 6).fill(backColor).aspectRatio(0.6, contentMode: .fit)
        .overlay(Image(systemName: "sparkles").foregroundColor(gold))
    }
  }
}

struct DailyView: View {
  @Environment(\.widgetFamily) var family
  let e: DailyEntry

  var body: some View {
    let small = family == .systemSmall
    HStack(spacing: 10) {
      CardImage(img: e.drawn ? image("daily_art_img") : image("daily_back_img"),
                reversed: e.drawn && store?.bool(forKey: "daily_reversed") == true)
      VStack(alignment: .leading, spacing: 3) {
        Text(text("daily_title", "Tarot")).font(.caption2).foregroundColor(gold).lineLimit(1)
        Text(e.drawn ? text("daily_name") : text("daily_prompt"))
          .font(.system(size: small ? 13 : 16, weight: .bold)).foregroundColor(ink).lineLimit(small ? 4 : 2)
        if e.drawn && !small && !text("daily_hint").isEmpty {
          Text(text("daily_hint")).font(.caption).foregroundColor(muted).lineLimit(4)
        }
        Diagnose()
      }
      Spacer(minLength: 0)
    }
    .widgetURL(URL(string: "tarot://daily?homeWidget"))
    .containerBackground(for: .widget) { bg }
  }
}

struct DailyWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "TarotDaily", provider: DailyProvider()) { DailyView(e: $0) }
      .configurationDisplayName(text("daily_title", "Card of the Day"))
      .description(text("daily_prompt", ""))
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: 今日流日

struct NumEntry: TimelineEntry {
  let date: Date
  let num: String?
  let theme: String
}

struct NumProvider: TimelineProvider {
  func make(_ t: Date) -> NumEntry {
    let key = dayKey(t)
    for line in text("num_days").split(separator: "\n") {
      let p = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
      if p.count >= 2 && p[0] == key { return NumEntry(date: t, num: p[1], theme: p.count > 2 ? p[2] : "") }
    }
    return NumEntry(date: t, num: nil, theme: "")
  }

  func placeholder(in context: Context) -> NumEntry { make(Date()) }

  func getSnapshot(in context: Context, completion: @escaping (NumEntry) -> Void) { completion(make(Date())) }

  func getTimeline(in context: Context, completion: @escaping (Timeline<NumEntry>) -> Void) {
    let now = Date()
    var entries = [make(now)]
    for i in 1...7 { entries.append(make(midnight(after: now, plus: i))) }
    completion(Timeline(entries: entries, policy: .after(midnight(after: now, plus: 7))))
  }
}

struct NumView: View {
  let e: NumEntry

  var body: some View {
    HStack(spacing: 12) {
      if let n = e.num {
        Text(n).font(.system(size: 40, weight: .bold)).foregroundColor(gold).minimumScaleFactor(0.6)
      }
      VStack(alignment: .leading, spacing: 3) {
        Text(e.num == nil ? text("num_title", "Numerology") : text("num_label", "Personal day"))
          .font(.caption2).foregroundColor(gold).lineLimit(1)
        Text(e.num == nil ? text("num_prompt") : e.theme)
          .font(.system(size: 14)).foregroundColor(ink).lineLimit(4)
        Diagnose()
      }
      Spacer(minLength: 0)
    }
    .widgetURL(URL(string: "tarot://numerology?homeWidget"))
    .containerBackground(for: .widget) { bg }
  }
}

struct NumdayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "TarotNumday", provider: NumProvider()) { NumView(e: $0) }
      .configurationDisplayName(text("num_title", "Numerology"))
      .description(text("num_label", ""))
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}

@main
struct TarotWidgets: WidgetBundle {
  var body: some Widget {
    DailyWidget()
    NumdayWidget()
  }
}
