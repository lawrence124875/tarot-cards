import 'package:flutter/foundation.dart';

import 'json_file.dart';

/// 使用者設定：牌面組、是否使用逆位、今日一張的每日提醒、外觀（跟隨系統／淺色／深色）。存在 settings.json。
class AppSettings extends ChangeNotifier {
  AppSettings({KeyValueFile? store}) : _store = store ?? FileKeyValue('settings.json');

  final KeyValueFile _store;
  bool _loaded = false;

  String deckId = 'rws1909';
  bool reversals = true;
  /// 每日提醒預設開啟、每天 08:00（Lawrence 2026-11-09）。第一次抽牌時請求通知權限，拒絕就顯示關閉。
  bool dailyReminder = true;
  int dailyHour = 8;
  int dailyMinute = 0;

  /// 新月／滿月當天提醒、每月 1 日回顧上個月的提醒（0.9.0，預設開啟；不在啟動時請求權限）。
  bool moonReminder = true;
  bool monthReviewReminder = true;

  /// 外觀：'system' 跟隨系統、'light' 淺色、'dark' 深色。
  String themeMode = 'system';
  static const themeModes = ['system', 'light', 'dark'];

  Future<void> load() async {
    if (_loaded) return;
    final j = await _store.read();
    deckId = j['deck'] as String? ?? deckId;
    reversals = j['reversals'] as bool? ?? reversals;
    dailyReminder = j['dailyReminder'] as bool? ?? dailyReminder;
    dailyHour = (j['dailyHour'] as int? ?? dailyHour).clamp(0, 23);
    dailyMinute = (j['dailyMinute'] as int? ?? dailyMinute).clamp(0, 59);
    moonReminder = j['moonReminder'] as bool? ?? moonReminder;
    monthReviewReminder = j['monthReviewReminder'] as bool? ?? monthReviewReminder;
    final m = j['themeMode'] as String?;
    if (themeModes.contains(m)) themeMode = m!;
    _loaded = true;
    notifyListeners();
  }

  Future<void> update({String? deckId, bool? reversals, bool? dailyReminder, int? dailyHour, int? dailyMinute, String? themeMode, bool? moonReminder, bool? monthReviewReminder}) async {
    this.moonReminder = moonReminder ?? this.moonReminder;
    this.monthReviewReminder = monthReviewReminder ?? this.monthReviewReminder;
    this.deckId = deckId ?? this.deckId;
    this.reversals = reversals ?? this.reversals;
    this.dailyReminder = dailyReminder ?? this.dailyReminder;
    this.dailyHour = dailyHour ?? this.dailyHour;
    this.dailyMinute = dailyMinute ?? this.dailyMinute;
    this.themeMode = themeMode ?? this.themeMode;
    notifyListeners();
    await _store.write({
      'deck': this.deckId,
      'reversals': this.reversals,
      'dailyReminder': this.dailyReminder,
      'dailyHour': this.dailyHour,
      'dailyMinute': this.dailyMinute,
      'themeMode': this.themeMode,
      'moonReminder': this.moonReminder,
      'monthReviewReminder': this.monthReviewReminder,
    });
  }
}
