import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_cards/app/feature_registry.dart';
import 'package:tarot_cards/core/events/event_bus.dart';
import 'package:tarot_cards/core/telemetry/analytics.dart';
import 'package:tarot_cards/core/telemetry/analytics_listener.dart';
import 'package:tarot_cards/core/telemetry/remote_flags.dart';
import 'package:tarot_cards/core/telemetry/usage_sharing.dart';

class _Recorder implements Analytics {
  final logged = <(String, Map<String, Object>)>[];

  @override
  Future<void> log(String name, [Map<String, Object> params = const {}]) async => logged.add((name, params));
}

class _Off implements RemoteFlags {
  _Off(this.off);
  final Set<String> off;

  @override
  bool featureEnabled(String featureId) => !off.contains(featureId);

  @override
  int intValue(String key, int fallback) => fallback;
}

class _Other extends AppEvent {
  const _Other();
}

void main() {
  final events = <AppEvent>[
    const ReadingShown(methodId: 'ritual', spreadId: 'three', keyCard: 40, reversed: 1),
    const JournalSaved(hasReminder: true),
    const BreathStarted(cardId: 19, minutes: 3, silent: false, binaural: true),
    const BreathCompleted(cardId: 19, minutes: 3),
    const PaywallShown(source: 'cast_limit'),
    const RewardedAdShown(source: 'cast', earned: true),
    const Subscribed(period: 'yearly'),
    const FirstDraw(spreadId: 'one'),
    const HitFreeLimit(type: 'lesson'),
    const RewardedAdFailed(source: 'cast'),
    const InterstitialShown(),
    const InterstitialFailed(),
    const TrialStarted(period: 'yearly'),
    const Subscribed(period: 'restore'),
    const CrossShown(relation: 'divergent', full: false),
    const CrossVerified(result: 'partial'),
  ];

  test('統計事件一律 tr_ 開頭、名稱合規、參數只有字串或數字', () {
    final valid = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}$');
    for (final e in events) {
      final d = AnalyticsListener.describe(e)!;
      expect(d.$1, startsWith('tr_'));
      expect(valid.hasMatch(d.$1), isTrue, reason: d.$1);
      expect(d.$2.length, lessThanOrEqualTo(25));
      for (final entry in d.$2.entries) {
        expect(valid.hasMatch(entry.key), isTrue, reason: entry.key);
        expect(entry.value is String || entry.value is num, isTrue, reason: entry.key);
      }
    }
  });

  test('交叉解讀事件只送選項值（不含問題與牌面）', () {
    final v = AnalyticsListener.describe(const CrossVerified(result: 'yes'))!;
    expect(v.$1, 'tr_cross_verify');
    expect(v.$2, {'result': 'yes'});
    expect(AnalyticsListener.describe(const CrossShown(relation: 'consensus', full: true))!.$2.keys.toSet(), {'relation', 'full'});
  });

  test('認不得的事件不送', () {
    expect(AnalyticsListener.describe(const _Other()), isNull);
  });

  test('事件匯流排的事件會轉送到統計', () async {
    final bus = EventBus();
    final rec = _Recorder();
    final listener = AnalyticsListener(bus, rec);
    events.forEach(bus.emit);
    await Future<void>.delayed(Duration.zero);
    expect(rec.logged.map((e) => e.$1), [
      'tr_reading_shown',
      'tr_journal_saved',
      'tr_breath_started',
      'tr_breath_completed',
      'tr_paywall_view',
      'tr_rewarded_ad_shown',
      'tr_purchase',
      'tr_first_draw',
      'tr_hit_free_limit',
      'tr_rewarded_ad_failed',
      'tr_interstitial_shown',
      'tr_interstitial_failed',
      'tr_trial_start',
      'tr_restore',
      'tr_cross_shown',
      'tr_cross_verify',
    ]);
    expect(rec.logged.first.$2, {'method': 'ritual', 'spread': 'three', 'card': 40, 'reversed': 1});
    expect(rec.logged[1].$2, {'has_reminder': 1});
    expect(rec.logged[2].$2, {'card': 19, 'minutes': 3, 'silent': 0, 'binaural': 1});
    expect(rec.logged[3].$2, {'card': 19, 'minutes': 3});
    expect(rec.logged[4].$2, {'source': 'cast_limit'});
    expect(rec.logged[5].$2, {'source': 'cast', 'earned': 1});
    expect(rec.logged[6].$2, {'period': 'yearly'});
    expect(rec.logged[8].$2, {'type': 'lesson'});
    await listener.dispose();
  });

  test('遠端開關：參數名稱 tr_feature_<id>，預設全開，關掉的功能不出現在入口', () {
    expect(featureFlagKey('journal'), 'tr_feature_journal');
    final ids = registeredFeatures.map((f) => f.id).toList();
    expect(activeFeatures(const DefaultRemoteFlags()).map((f) => f.id), ids);
    expect(ids, ['daily', 'draw', 'learn', 'lenormand', 'runes', 'numerology', 'cross_hub', 'cross', 'triple', 'journal', 'breath', 'seasonal']);
    expect(activeFeatures(_Off({'journal'})).map((f) => f.id), isNot(contains('journal')));
    expect(activeFeatures(_Off({'journal'})).length, ids.length - 1);
    // 首頁「交叉解讀」入口：雙、三系統都關掉才隱藏
    expect(activeFeatures(_Off({'cross'})).map((f) => f.id), contains('cross_hub'));
    expect(activeFeatures(_Off({'cross', 'triple'})).map((f) => f.id), isNot(contains('cross_hub')));
    // Remote Config 參數名稱限制：字母或底線開頭，最多 256 字
    for (final id in ids) {
      expect(RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch(featureFlagKey(id)), isTrue, reason: id);
    }
  });

  test('使用統計開關：存檔並通知 Firebase，同值不重複通知', () async {
    final store = MemoryUsageSharingStore();
    final applied = <bool>[];
    final u = UsageSharing(initial: initialSharing(saved: await store.load(), optIn: false), store: store, apply: (v) async => applied.add(v));
    expect(u.enabled.value, isTrue);
    await u.set(false);
    await u.set(false);
    expect(store.value, isFalse);
    expect(applied, [false]);
    await u.set(true);
    expect(applied, [false, true]);
  });

  test('使用統計地區：歐洲經濟區、英國、瑞士要先同意，其他地區不用', () {
    for (final c in ['DE', 'FR', 'IT', 'PL', 'NL', 'SE', 'IE', 'GB', 'CH', 'NO', 'IS', 'LI', 'RE']) {
      expect(requiresOptIn([Locale('xx', c)]), isTrue, reason: c);
    }
    for (final c in ['TW', 'US', 'JP', 'BR', 'TR', 'CA', 'MX', 'SA', 'ID']) {
      expect(requiresOptIn([Locale('xx', c)]), isFalse, reason: c);
    }
    // 語言和地區不同時以地區為準
    expect(requiresOptIn(const [Locale('en', 'DE')]), isTrue);
    expect(requiresOptIn(const [Locale('de', 'US')]), isFalse);
    expect(requiresOptIn(const [Locale('fr', 'ca')]), isFalse);
    // 第一個語系沒國家時看下一個有國家的
    expect(requiresOptIn(const [Locale('en'), Locale('zh', 'TW')]), isFalse);
    expect(requiresOptIn(const [Locale('en'), Locale('de', 'AT')]), isTrue);
    // 都沒國家：只有歐洲本地語言才算
    expect(requiresOptIn(const [Locale('de')]), isTrue);
    expect(requiresOptIn(const [Locale('fr')]), isFalse);
    expect(requiresOptIn(const [Locale('en')]), isFalse);
    expect(requiresOptIn(const []), isFalse);
  });

  test('使用統計預設：選過就尊重，沒選過時歐洲不統計、其他地區統計', () async {
    expect(initialSharing(saved: null, optIn: true), isFalse);
    expect(initialSharing(saved: null, optIn: false), isTrue);
    expect(initialSharing(saved: true, optIn: true), isTrue); // 歐洲使用者自己打開過
    expect(initialSharing(saved: false, optIn: false), isFalse); // 其他地區自己關掉過
    final store = MemoryUsageSharingStore();
    final eu = UsageSharing(initial: initialSharing(saved: await store.load(), optIn: true), store: store);
    expect(eu.enabled.value, isFalse);
    await eu.set(true);
    expect(initialSharing(saved: await store.load(), optIn: true), isTrue);
  });
}
