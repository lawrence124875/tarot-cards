import Foundation

/// App 與小工具共用的 App Group 名稱（做法同奇門羅盤）。
/// 側載工具（Impactor 等）用免費 Apple ID 簽章時會把 group.com.lclab.tarot 改成 group.com.lclab.tarot.<TeamID>，
/// 所以從自己的 embedded.mobileprovision 讀實際名稱；讀不到才用原名。
enum TarotGroup {
  static let base = "group.com.lclab.tarot"

  static let id: String = {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<?xml"),
          let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex),
          let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
          let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
          let ent = plist["Entitlements"] as? [String: Any],
          let groups = ent["com.apple.security.application-groups"] as? [String]
    else { return base }
    // 小工具另有 group.com.lclab.tarot.TarotWidget.<TeamID>；App 與小工具共有的是最短那個
    let mine = groups.filter { $0 == base || $0.hasPrefix(base + ".") }
      .filter { !$0.hasPrefix(base + ".TarotWidget") }
    return mine.min(by: { $0.count < $1.count }) ?? base
  }()

  static func file(_ name: String) -> URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)?.appendingPathComponent(name + ".png")
  }
}
