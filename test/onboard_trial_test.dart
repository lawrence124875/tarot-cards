import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_cards/core/events/event_bus.dart';
import 'package:tarot_cards/core/monetization/free_limits.dart';
import 'package:tarot_cards/core/monetization/onboard_trial.dart';
import 'package:tarot_cards/core/settings/json_file.dart';
import 'package:tarot_cards/core/telemetry/analytics_listener.dart';

/// 新手免費試用面板（0.8.0）：第一次抽牌後回到首頁才顯示，一生只一次。
void main() {
  Future<void> tick() => Future<void>.delayed(Duration.zero);

  test('沒抽過牌不顯示；第一次抽牌後顯示一次，重開 App 也不再出現', () async {
    final bus = EventBus();
    final store = MemoryKeyValue();
    final offer = OnboardTrialOffer(events: bus, store: store);
    expect(await offer.take(premium: false, enabled: true), isFalse); // 還沒抽牌
    bus.emit(const FirstDraw(spreadId: 'one'));
    await tick();
    expect(offer.pending, isTrue);
    expect(await offer.take(premium: false, enabled: true), isTrue);
    expect(await offer.shown(), isTrue);
    expect(offer.pending, isFalse);
    expect(await offer.take(premium: false, enabled: true), isFalse); // 再回首頁不再出現

    // 重開 App：就算又收到 FirstDraw（例如資料被清過），已顯示過就不再出現
    final again = OnboardTrialOffer(events: bus, store: store);
    bus.emit(const FirstDraw(spreadId: 'three'));
    await tick();
    expect(again.pending, isTrue);
    expect(await again.take(premium: false, enabled: true), isFalse);
    offer.dispose();
    again.dispose();
  });

  test('連續兩次回到首頁只會有一次回傳 true', () async {
    final bus = EventBus();
    final offer = OnboardTrialOffer(events: bus, store: MemoryKeyValue());
    bus.emit(const FirstDraw(spreadId: 'one'));
    await tick();
    final r = await Future.wait([
      offer.take(premium: false, enabled: true),
      offer.take(premium: false, enabled: true),
    ]);
    expect(r.where((x) => x), hasLength(1));
  });

  test('會員、遠端開關關閉時不顯示，也不記為已顯示', () async {
    final bus = EventBus();
    final store = MemoryKeyValue();
    final offer = OnboardTrialOffer(events: bus, store: store);
    bus.emit(const FirstDraw(spreadId: 'one'));
    await tick();
    expect(await offer.take(premium: true, enabled: true), isFalse);
    expect(await offer.shown(), isFalse);

    bus.emit(const FirstDraw(spreadId: 'one'));
    await tick();
    expect(await offer.take(premium: false, enabled: false), isFalse);
    expect(await offer.shown(), isFalse);
  });

  test('due：四個條件都要成立', () {
    expect(OnboardTrialOffer.due(pending: true, shown: false, premium: false, enabled: true), isTrue);
    expect(OnboardTrialOffer.due(pending: false, shown: false, premium: false, enabled: true), isFalse);
    expect(OnboardTrialOffer.due(pending: true, shown: true, premium: false, enabled: true), isFalse);
    expect(OnboardTrialOffer.due(pending: true, shown: false, premium: true, enabled: true), isFalse);
    expect(OnboardTrialOffer.due(pending: true, shown: false, premium: false, enabled: false), isFalse);
  });

  test('遠端開關 tr_onboard_trial：預設 1（開），0＝關，不合理的值退回預設', () {
    expect(FreeLimits.remoteDefaults['tr_onboard_trial'], 1);
    expect(const FreeLimits().onboardTrial, isTrue);
    expect(FreeLimits.from((k, d) => d).onboardTrial, isTrue);
    expect(FreeLimits.from((k, d) => k == 'tr_onboard_trial' ? 0 : d).onboardTrial, isFalse);
    expect(FreeLimits.from((k, d) => k == 'tr_onboard_trial' ? 5 : d).onboardTrial, isTrue);
  });

  test('統計事件：tr_onboard_trial_shown／tap／dismiss', () {
    final shown = AnalyticsListener.describe(const OnboardTrialShown(trial: true))!;
    expect(shown.$1, 'tr_onboard_trial_shown');
    expect(shown.$2, {'trial': 1});
    expect(AnalyticsListener.describe(const OnboardTrialTapped())!.$1, 'tr_onboard_trial_tap');
    expect(AnalyticsListener.describe(const OnboardTrialDismissed())!.$1, 'tr_onboard_trial_dismiss');
  });
}
