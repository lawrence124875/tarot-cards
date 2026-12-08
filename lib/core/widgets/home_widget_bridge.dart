import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

/// 桌面小工具（今日一張、今日流日）與原生端的通道 com.lclab.tarot/widgets：
/// Android 見 scripts/android_widgets/TarotWidgets.kt，iOS 見 ios_extra/（WidgetKit，做法同奇門羅盤）。
/// iOS 點小工具開 App 的網址（tarot://daily、tarot://numerology）由 home_widget 接收。
/// 其他平台與測試環境安靜略過。
class HomeWidgetBridge {
  HomeWidgetBridge._();

  static const _channel = MethodChannel('com.lclab.tarot/widgets');
  static final _taps = StreamController<String>.broadcast();

  /// App 已開著時點小工具：帶來的 payload（daily、numerology），交給各功能的 openPayload。
  static Stream<String> get taps => _taps.stream;

  static bool get _android => !kIsWeb && Platform.isAndroid;
  static bool get _ios => !kIsWeb && Platform.isIOS;
  static bool get supported => _android || _ios;

  /// iOS 小工具讀不到 Flutter 資產：牌圖位元組要一起送過去。
  static bool get wantsImages => _ios;

  static Future<void>? _group;

  /// iOS：App Group 名稱由側載工具決定（加帳號代碼），向原生端問實際名稱再交給 home_widget。
  static Future<void> _ensureGroup() => _group ??= () async {
        String? id;
        try {
          id = await _channel.invokeMethod<String>('groupId');
        } catch (_) {}
        await HomeWidget.setAppGroupId(id ?? 'group.com.lclab.tarot');
      }();

  static String? _payload(Uri? u) {
    final h = u?.host ?? '';
    return h.isEmpty ? null : h;
  }

  static void init() {
    if (_android) {
      _channel.setMethodCallHandler((call) async {
        final p = call.arguments;
        if (call.method == 'open' && p is String) _taps.add(p);
      });
    } else if (_ios) {
      _ensureGroup().then((_) {
        HomeWidget.widgetClicked.listen((u) {
          final p = _payload(u);
          if (p != null) _taps.add(p);
        }, onError: (_) {});
      }, onError: (_) {});
    }
  }

  /// 從小工具冷啟動 App 時的 payload（只拿一次）。
  static Future<String?> takeLaunchPayload() async {
    try {
      if (_android) return await _channel.invokeMethod<String>('takeLaunchPayload');
      if (_ios) {
        await _ensureGroup();
        return _payload(await HomeWidget.initiallyLaunchedFromHomeWidget());
      }
    } catch (_) {}
    return null;
  }

  static Future<void> update(Map<String, Object?> data) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('update', data);
    } catch (e) {
      debugPrint('小工具更新失敗（$e）');
    }
  }
}
