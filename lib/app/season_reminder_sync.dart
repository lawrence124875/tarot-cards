import '../core/moon/moon_phase.dart';
import '../l10n/l10n.dart';
import 'services.dart';

/// 新月／滿月提醒（0.9.0）：接下來 12 次（約半年）的新月、滿月當天晚上 8 點；每次開 App 往後補排。
/// 時間已過的那次不排。關閉時全部取消。不在啟動時請求通知權限（[askPermission] 預設 false）。
class MoonReminders {
  MoonReminders._();

  static const baseId = 7800000;
  static const count = 12;
  static const hour = 20;
  static const payloadNew = 'moon:newmoon';
  static const payloadFull = 'moon:fullmoon';

  static Future<void> sync(Services s, {DateTime? now, bool askPermission = false}) async {
    final n = now ?? DateTime.now();
    for (var i = 0; i < count; i++) {
      await s.reminders.cancel(baseId + i);
    }
    if (!s.settings.moonReminder) return;
    final l = L10n.current;
    var i = 0;
    for (final e in MoonPhases.upcoming(n.subtract(const Duration(days: 1)), count: count + 2)) {
      if (i >= count) break;
      final d = e.localDay;
      final at = DateTime(d.year, d.month, d.day, hour);
      if (!at.isAfter(n)) continue;
      final isNew = e.phase == MoonPhase.newMoon;
      final ok = await s.reminders.schedule(
        id: baseId + i,
        at: at,
        title: isNew ? l.moonNotifyNewTitle : l.moonNotifyFullTitle,
        body: isNew ? l.moonNotifyNewBody : l.moonNotifyFullBody,
        payload: isNew ? payloadNew : payloadFull,
        askPermission: askPermission && i == 0,
      );
      if (!ok) return;
      i++;
    }
  }
}

/// 每月回顧提醒（0.9.0）：下個月 1 日上午 10 點，提醒回顧這個月；這個月日記裡有紀錄才排。
class MonthReviewReminder {
  MonthReviewReminder._();

  static const id = 7810000;
  static const hour = 10;
  static const prefix = 'month_review:';

  /// payload 帶要回顧的月份（yyyy-mm）。
  static String payloadFor(DateTime month) => '$prefix${month.year}-${month.month.toString().padLeft(2, '0')}';

  static DateTime? monthFrom(String payload) {
    if (!payload.startsWith(prefix)) return null;
    final p = payload.substring(prefix.length).split('-');
    if (p.length != 2) return null;
    final y = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return y == null || m == null || m < 1 || m > 12 ? null : DateTime(y, m);
  }

  static Future<void> sync(Services s, {DateTime? now}) async {
    final n = now ?? DateTime.now();
    await s.reminders.cancel(id);
    final journal = s.journal;
    if (!s.settings.monthReviewReminder || journal == null) return;
    final entries = await journal.all();
    final has = entries.any((e) => e.createdAt.year == n.year && e.createdAt.month == n.month);
    if (!has) return;
    final l = L10n.current;
    await s.reminders.schedule(
      id: id,
      at: DateTime(n.year, n.month + 1, 1, hour),
      title: l.monthReviewNotifyTitle,
      body: l.monthReviewNotifyBody,
      payload: payloadFor(DateTime(n.year, n.month)),
      askPermission: false,
    );
  }
}

/// 啟動、存日記、改設定時呼叫：兩種季節提醒一起重排（不請求權限，不拋例外）。
Future<void> syncSeasonReminders(Services s, {bool askPermission = false}) async {
  try {
    await MoonReminders.sync(s, askPermission: askPermission);
    await MonthReviewReminder.sync(s);
  } catch (_) {}
}
