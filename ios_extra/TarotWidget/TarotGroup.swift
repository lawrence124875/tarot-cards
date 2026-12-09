import Foundation

/// App 與小工具共用的 App Group 名稱（做法同奇門羅盤）。
/// 側載工具（Impactor 等）用免費 Apple ID 簽章時會把 group.com.lclab.tarot 改成 group.com.lclab.tarot.<TeamID>，
/// 所以從自己的 embedded.mobileprovision 讀實際名稱；讀不到才用原名。
enum TarotGroup {
  static let base = "group.com.lclab.tarot"

  /// 簽章（embedded.mobileprovision）裡的全部 App Group；nil＝讀不到簽章。
  static let raw: [String]? = {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<?xml"),
          let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex),
          let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
          let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
          let ent = plist["Entitlements"] as? [String: Any]
    else { return nil }
    return ent["com.apple.security.application-groups"] as? [String] ?? []
  }()

  /// 自己簽章裡所有 group.com.lclab.tarot 開頭的 App Group（側載工具可能加帳號代碼，也可能 App 與小工具各有一個）。
  static let all: [String] = {
    let mine = (raw ?? []).filter { $0 == base || $0.hasPrefix(base + ".") }.sorted { $0.count < $1.count }
    return mine.isEmpty ? [base] : mine
  }()

  /// App 端：預設寫入的那個（小工具專用的除外、最短的）。
  static let id: String = all.first { !$0.hasPrefix(base + ".TarotWidget") } ?? all[0]

  /// 小工具端：實際有資料的那個（App 會寫進自己簽章裡的每一個）。
  static var readId: String {
    all.first { UserDefaults(suiteName: $0)?.string(forKey: "daily_title") != nil } ?? id
  }

  static func file(_ name: String, group: String = id) -> URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent(name + ".png")
  }
}
