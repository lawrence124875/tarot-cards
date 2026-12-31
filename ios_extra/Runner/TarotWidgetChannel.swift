import Flutter
import UIKit
import WidgetKit

/// 桌面小工具資料通道（與 Android 同名 com.lclab.tarot/widgets，Dart 端 lib/core/widgets/home_widget_bridge.dart）：
/// 文字存進 App Group 的 UserDefaults，牌圖（位元組）縮小後存成 App Group 裡的 PNG，然後重畫小工具。
enum TarotWidgetChannel {
  static func register(_ registrar: FlutterPluginRegistrar?) {
    guard let registrar = registrar else { return }
    let ch = FlutterMethodChannel(name: "com.lclab.tarot/widgets", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      switch call.method {
      case "groupId":
        result(TarotGroup.id)
      case "groups":
        result(TarotGroup.all)
      case "publish":
        // 沒有 App Group（免費 Apple ID＋Sideloadly）時，資料經鑰匙圈轉交小工具；有的話不用做
        guard TarotShared.granted == nil else { result("group \(TarotShared.granted!)"); return }
        var values: [String: Any] = [:]
        for (k, v) in call.arguments as? [String: Any] ?? [:] {
          values[k] = (v as? FlutterStandardTypedData)?.data ?? v
        }
        result(TarotShared.publish(values))
      case "update":
        // 寫進簽章裡每一個 App Group：側載工具給 App 與小工具的群組名稱不一定相同
        if let args = call.arguments as? [String: Any] {
          for g in TarotGroup.all {
            guard let d = UserDefaults(suiteName: g) else { continue }
            for (k, v) in args {
              if let b = v as? FlutterStandardTypedData {
                saveImage(b.data, name: k, group: g)
              } else if v is NSNull {
                d.removeObject(forKey: k)
              } else {
                d.set(v, forKey: k)
              }
            }
            d.set(TarotGroup.all.joined(separator: ","), forKey: "app_groups")
          }
          WidgetCenter.shared.reloadAllTimelines()
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func saveImage(_ data: Data, name: String, group: String) {
    guard let url = TarotGroup.file(name, group: group) else { return }
    guard let img = UIImage(data: data), img.size.height > 0 else {
      try? FileManager.default.removeItem(at: url)
      return
    }
    let scale = min(1, 330 / img.size.height)
    let size = CGSize(width: (img.size.width * scale).rounded(), height: (img.size.height * scale).rounded())
    let fmt = UIGraphicsImageRendererFormat()
    fmt.scale = 1
    let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
      img.draw(in: CGRect(origin: .zero, size: size))
    }
    try? out.pngData()?.write(to: url, options: .atomic)
  }
}
