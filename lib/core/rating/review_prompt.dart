import 'dart:async';

import '../events/event_bus.dart';
import '../monetization/cast_quota.dart';

/// 評分請求的實作（Play In-App Review）。測試與非 Play 版用 [NoReviewRequester]。
abstract class ReviewRequester {
  /// 請求顯示評分視窗；回傳是否真的送出請求（Google 不告訴我們使用者有沒有評）。
  Future<bool> request();
}

class NoReviewRequester implements ReviewRequester {
  const NoReviewRequester();

  @override
  Future<bool> request() async => false;
}

/// App 內評分邀請（2026-12）：事件匯流排的旁觀者。
/// - 只數「正向操作」（[isPositive]），首次使用不打斷：要累積 [minPositive] 次、分布在 [minDays] 個不同天。
/// - 每次請求後間隔 [cooldownDays] 天，並重新累積正向操作。
/// - 看到解讀時延後 [readingDelay] 再請求，讓使用者先讀完。
/// 存在 review_prompt.json：只有次數、日期與時間，不含任何內容。
class ReviewPrompt {
  ReviewPrompt({
    required EventBus events,
    this.requester = const NoReviewRequester(),
    QuotaStorage? storage,
    DateTime Function()? clock,
    this.readingDelay = const Duration(seconds: 12),
  })  : _storage = storage ?? MemoryQuotaStorage(),
        _clock = clock ?? DateTime.now {
    _sub = events.on<AppEvent>().where(isPositive).listen(_onPositive);
  }

  static const minPositive = 4;
  static const minDays = 2;
  static const cooldownDays = 120;
  static const _maxDays = 30;

  final ReviewRequester requester;
  final QuotaStorage _storage;
  final DateTime Function() _clock;
  final Duration readingDelay;
  late final StreamSubscription<AppEvent> _sub;
  Future<void> _queue = Future.value();

  /// 哪些事件算正向操作（看到解讀、交叉頁、流日 × 今日一牌，存日記、做完呼吸練習）。
  static bool isPositive(AppEvent e) => switch (e) {
        ReadingShown _ || CrossShown _ || TripleShown _ || NumdayShown _ || JournalSaved _ || BreathCompleted _ => true,
        _ => false,
      };

  /// 純函式，可測試：是否該請求評分。
  static bool due({required int positives, required int usedDays, required int? daysSinceLast}) =>
      positives >= minPositive && usedDays >= minDays && (daysSinceLast == null || daysSinceLast >= cooldownDays);

  static String _day(DateTime t) => '${t.year}-${t.month}-${t.day}';

  void _onPositive(AppEvent e) => _queue = _queue.then((_) => _record(e)).catchError((Object _) {});

  Future<void> _record(AppEvent e) async {
    final data = await _storage.read();
    final now = _clock();
    final days = ((data['days'] as List?) ?? const []).cast<String>().toList();
    if (!days.contains(_day(now))) days.add(_day(now));
    final positives = ((data['positives'] as num?) ?? 0).toInt() + 1;
    final last = (data['last'] as num?)?.toInt();
    final daysSinceLast = last == null ? null : now.difference(DateTime.fromMillisecondsSinceEpoch(last)).inDays;
    final trimmed = days.length > _maxDays ? days.sublist(days.length - _maxDays) : days;
    if (!due(positives: positives, usedDays: trimmed.length, daysSinceLast: daysSinceLast)) {
      await _storage.write({...data, 'positives': positives, 'days': trimmed});
      return;
    }
    // 先記下已請求（含重設次數與天數），請求失敗也不會連續打擾
    await _storage.write({'positives': 0, 'days': <String>[], 'last': now.millisecondsSinceEpoch});
    if ((e is ReadingShown || e is CrossShown || e is TripleShown) && readingDelay > Duration.zero) await Future<void>.delayed(readingDelay);
    await requester.request();
  }

  /// 等目前排隊的紀錄寫完（測試用）。
  Future<void> flush() => _queue;

  void dispose() => _sub.cancel();
}
