import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show ValueNotifier;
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

  static const _base = 'group.com.lclab.tarot';
  static List<String>? _groups;

  /// iOS 小工具診斷（只在自用全解鎖版的設定頁顯示）：簽章讀到的群組、寫入結果。
  static final diagnostic = ValueNotifier<String>('');
  static String _prov = '';

  /// iOS：App Group 名稱由側載工具決定（Impactor 會加帳號代碼），直接從 App 自己的
  /// embedded.mobileprovision 讀出簽章裡所有 group.com.lclab.tarot 開頭的群組；讀不到用原名。
  static List<String> _appGroups() => _groups ??= () {
        try {
          final f = File('${File(Platform.resolvedExecutable).parent.path}/embedded.mobileprovision');
          if (!f.existsSync()) {
            _prov = 'no provision';
            return [_base];
          }
          final text = latin1.decode(f.readAsBytesSync());
          final m = RegExp(r'<key>com\.apple\.security\.application-groups</key>\s*<array>(.*?)</array>', dotAll: true)
              .firstMatch(text);
          final all = [
            for (final g in RegExp(r'<string>([^<]+)</string>').allMatches(m?.group(1) ?? ''))
              if (g.group(1)! == _base || g.group(1)!.startsWith('$_base.')) g.group(1)!,
          ]..sort((a, b) => a.length.compareTo(b.length));
          _prov = 'raw: ${m?.group(1)?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? 'none'}';
          if (all.isNotEmpty) return all;
        } catch (e) {
          _prov = 'err $e';
        }
        return [_base];
      }();

  static Future<void>? _group;

  /// 點小工具的網址由 home_widget 接收：先設定群組（App 用的那個：不是小工具專用的、最短的）。
  static Future<void> _ensureGroup() => _group ??= () async {
        final all = _appGroups();
        await HomeWidget.setAppGroupId(all.firstWhere((g) => !g.startsWith('$_base.TarotWidget'), orElse: () => all.first));
      }();

  /// iOS 小工具讀不到 Flutter 資產：牌圖縮到 330 高的 PNG，用 home_widget 存成二進位資料。
  static Future<Uint8List?> _png(Uint8List bytes) async {
    if (bytes.isEmpty) return null;
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetHeight: 330);
      final img = (await codec.getNextFrame()).image;
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      return d?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// iOS：寫進簽章裡每一個群組（App 與小工具的群組名稱不一定相同；小工具會找有資料的那個），再重畫小工具。
  static Future<void> _iosUpdate(Map<String, Object?> data) async {
    final out = <String, Object?>{};
    for (final e in data.entries) {
      final v = e.value;
      out[e.key] = v is Uint8List ? await _png(v) : v;
    }
    // 簽章裡的群組＋原名都寫（小工具讀得到哪個就用哪個）
    final groups = {..._appGroups(), _base}.toList();
    final report = <String>[];
    for (final g in groups) {
      var ok = 0;
      String? err;
      try {
        await HomeWidget.setAppGroupId(g);
        await HomeWidget.saveWidgetData<String>('app_groups', '${groups.join(',')} | $_prov');
        for (final e in out.entries) {
          try {
            await HomeWidget.saveWidgetData<Object>(e.key, e.value);
            ok++;
          } catch (x) {
            err ??= '${e.key}: $x';
          }
        }
      } catch (x) {
        err ??= '$x';
      }
      report.add('$g ok=$ok/${out.length}${err == null ? '' : ' err=$err'}');
    }
    // 側載沒給 App Group（免費 Apple ID＋Sideloadly）時，原生端把資料經鑰匙圈轉交小工具
    try {
      report.add('${await _channel.invokeMethod<String>('publish', out)}');
    } catch (x) {
      report.add('publish err=$x');
    }
    diagnostic.value = '${report.join('\n')}\n$_prov';
    _group = null;
    await _ensureGroup();
    for (final kind in ['TarotDaily', 'TarotNumday']) {
      try {
        await HomeWidget.updateWidget(iOSName: kind);
      } catch (_) {}
    }
  }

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
      if (_ios) return await _iosUpdate(data);
      await _channel.invokeMethod<void>('update', data);
    } catch (e) {
      debugPrint('小工具更新失敗（$e）');
    }
  }
}
