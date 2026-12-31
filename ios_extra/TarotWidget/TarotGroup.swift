import Foundation
import Security
import UIKit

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

/// 沒有 App Group 時的備援（做法同奇門羅盤 qimen-compass #125）：免費 Apple ID＋Sideloadly 不給 App Group，
/// App 把小工具資料打包放進同一開發者帳號共用的鑰匙圈，小工具從那裡讀。有 App Group 的安裝方式照舊。
enum TarotShared {
  private static let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.lclab.tarot.widget",
    kSecAttrAccount as String: "data",
  ]

  /// 簽章裡的 Entitlements（App Store 版沒有 embedded.mobileprovision）。
  static let profile: [String: Any] = {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<?xml"),
          let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex),
          let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
          let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
    else { return [:] }
    return plist["Entitlements"] as? [String: Any] ?? [:]
  }()

  /// 這次安裝真的能用的 App Group；nil＝沒有（containerURL 拿不到）。
  static let granted: String? = TarotGroup.all.first {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
  }

  /// App 端：把這次要給小工具的資料（文字、數字、牌圖）寫進鑰匙圈。牌圖轉 JPEG 縮小體積。
  /// 回傳寫入結果（給自用版設定頁的診斷）。
  @discardableResult
  static func publish(_ values: [String: Any]) -> String {
    var merged = load() ?? [:]
    for (k, v) in values {
      if v is NSNull { merged.removeValue(forKey: k); continue }
      if let d = v as? Data {
        if let img = UIImage(data: d), let jpg = img.jpegData(compressionQuality: 0.85) { merged[k] = jpg }
        else { merged.removeValue(forKey: k) }
        continue
      }
      merged[k] = v
    }
    guard let plist = try? PropertyListSerialization.data(fromPropertyList: merged, format: .binary, options: 0),
          let packed = try? (plist as NSData).compressed(using: .zlib) as Data
    else { return "kc pack fail" }
    SecItemDelete(query as CFDictionary)
    var item = query
    item[kSecValueData as String] = packed
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock  // 鎖定時小工具也要能讀
    var groups: [String] = []
    for g in profile["keychain-access-groups"] as? [String] ?? [] {
      // 免費帳號常是 TEAMID.*：換成具體名稱才能寫入
      groups.append(g.hasSuffix(".*") ? String(g.dropLast()) + "com.lclab.tarot.shared" : g)
    }
    var saved: [String] = []
    for g in groups {
      item[kSecAttrAccessGroup as String] = g
      if SecItemAdd(item as CFDictionary, nil) == errSecSuccess { saved.append(g) }
    }
    if saved.isEmpty {
      item[kSecAttrAccessGroup as String] = nil
      let st = SecItemAdd(item as CFDictionary, nil)
      return "kc default \(st) \(packed.count)B"
    }
    return "kc \(saved.joined(separator: ",")) \(packed.count)B"
  }

  /// nil＝鑰匙圈也沒有共用到。
  static func load() -> [String: Any]? {
    var q = query
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let packed = out as? Data,
          let plist = try? (packed as NSData).decompressed(using: .zlib) as Data
    else { return nil }
    return try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
  }
}
