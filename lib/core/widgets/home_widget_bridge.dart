import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 桌面小工具（今日一張、今日流日）與原生端的通道（scripts/android_widgets/TarotWidgets.kt）。
/// iOS 與測試環境沒有這個通道：所有呼叫安靜略過。
class HomeWidgetBridge {
  HomeWidgetBridge._();

  static const _channel = MethodChannel('com.lclab.tarot/widgets');
  static final _taps = StreamController<String>.broadcast();

  /// App 已開著時點小工具：帶來的 payload（daily、numerology），交給各功能的 openPayload。
  static Stream<String> get taps => _taps.stream;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static void init() {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      final p = call.arguments;
      if (call.method == 'open' && p is String) _taps.add(p);
    });
  }

  /// 從小工具冷啟動 App 時的 payload（只拿一次）。
  static Future<String?> takeLaunchPayload() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<String>('takeLaunchPayload');
    } catch (_) {
      return null;
    }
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
