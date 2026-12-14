import 'dart:async';

import '../events/event_bus.dart';
import '../settings/json_file.dart';

/// 新手免費試用提示（0.8.0）：第一次抽牌（[FirstDraw]）後、使用者從解讀回到首頁時，
/// 對非會員顯示一次「免費試用 N 天」面板，一生只出現一次。
///
/// - 抽牌當下只記「待顯示」（記憶體）；真正顯示由首頁在解讀頁關掉、回到首頁時呼叫 [take]，
///   所以不會疊在插頁廣告或解讀上。
/// - 「已顯示」存在 onboard_trial.json（只有旗標與時間，不含任何內容），之後不再出現。
/// - 遠端開關 `tr_onboard_trial`（1＝開、0＝關，見 FreeLimits）。
class OnboardTrialOffer {
  OnboardTrialOffer({required EventBus events, KeyValueFile? store, DateTime Function()? clock})
      : _store = store ?? MemoryKeyValue(),
        _clock = clock ?? DateTime.now {
    _sub = events.on<FirstDraw>().listen((_) => _pending = true);
  }

  final KeyValueFile _store;
  final DateTime Function() _clock;
  late final StreamSubscription<FirstDraw> _sub;
  bool _pending = false;

  /// 這次開啟 App 第一次抽過牌、還沒輪到顯示。
  bool get pending => _pending;

  /// 純函式，可測試：現在是否該顯示。
  static bool due({required bool pending, required bool shown, required bool premium, required bool enabled}) =>
      pending && !shown && !premium && enabled;

  /// 是否已經顯示過（存檔）。
  Future<bool> shown() async => (await _store.read())['shown'] == true;

  /// 首頁回到最上層時呼叫：該顯示就記為已顯示並回傳 true（呼叫端接著顯示面板）。
  /// 先同步清掉待顯示旗標，連續呼叫也只會有一次回傳 true。
  Future<bool> take({required bool premium, required bool enabled}) async {
    if (!_pending) return false;
    _pending = false;
    final data = await _store.read();
    if (!due(pending: true, shown: data['shown'] == true, premium: premium, enabled: enabled)) return false;
    await _store.write({...data, 'shown': true, 'at': _clock().millisecondsSinceEpoch});
    return true;
  }

  void dispose() => _sub.cancel();
}
