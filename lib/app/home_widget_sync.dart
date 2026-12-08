import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/daily/daily_card.dart';
import '../core/numerology/numerology.dart';
import '../core/widgets/home_widget_bridge.dart';
import '../features/numerology/numerology_feature.dart';
import '../l10n/l10n.dart';
import 'feature_registry.dart';
import 'services.dart';

/// 流日先算好幾天（小工具自己依日期挑當天那一行；App 每次開啟往後補）。
const homeWidgetNumdays = 45;

/// 桌面小工具要顯示的內容（0.7.0，Lawrence 2026-12-08）：
/// - 今日一張：未抽顯示牌背與「翻開今天的牌」；已抽顯示牌圖、牌名與肯定語；隔天原生端自動換回牌背。
/// - 今日流日：有生日顯示流日數字與當天主題；沒有生日顯示「輸入生日」。點了開靈數頁。
/// 文字都用現有介面翻譯與內容，不另外翻譯。
Future<Map<String, Object?>> homeWidgetData(Services s, {DateTime? now}) async {
  final n = now ?? DateTime.now();
  final l = L10n.current;
  final deck = s.deck.value;
  final data = <String, Object?>{
    'daily_title': l.featureDaily,
    'daily_prompt': l.dailyFlip,
    'daily_back': deck?.backAsset ?? '',
    'daily_day': '',
    'num_title': l.featureNumerology,
    'num_label': l.numPersonalDay,
    'num_prompt': l.numEnterBirthday,
    'num_days': '',
  };
  final c = await s.daily.today(n);
  if (c != null) {
    final content = await s.content.card(c.cardId);
    data['daily_day'] = DailyCardStore.dayKey(n);
    data['daily_name'] = l.drawnName(c);
    data['daily_hint'] = content?.affirmation ?? '';
    data['daily_art'] = deck?.artPath(c.cardId) ?? '';
    data['daily_reversed'] = c.reversed;
  }
  // iOS 小工具讀不到 Flutter 資產：送牌圖位元組（原生端縮小存進 App Group；空的表示刪掉）
  if (HomeWidgetBridge.wantsImages) {
    final back = deck?.backAsset;
    if (back != _sentBack) {
      data['daily_back_img'] = await _assetBytes(back);
      _sentBack = back;
    }
    data['daily_art_img'] = c == null ? Uint8List(0) : (await s.decks.cardArtBytes(deck, c.cardId) ?? Uint8List(0));
  }
  final numOn = activeFeatures(s.flags).any((f) => f.id == numerologyFeature.id);
  final birth = numOn ? await s.birthdays.load() : null;
  if (birth != null) {
    final texts = await s.numerology.texts();
    final rows = <String>[];
    for (var i = 0; i < homeWidgetNumdays; i++) {
      final at = DateTime(n.year, n.month, n.day + i);
      final day = Numerology.personalDay(birth, at);
      final theme = (texts.numbers[day]?.dayTheme ?? '').replaceAll(RegExp(r'[\t\n]'), ' ');
      rows.add('${DailyCardStore.dayKey(at)}\t$day\t$theme');
    }
    data['num_days'] = rows.join('\n');
  }
  return data;
}

String? _sentBack;

Future<Uint8List> _assetBytes(String? path) async {
  if (path == null) return Uint8List(0);
  try {
    final d = await rootBundle.load(path);
    return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
  } catch (_) {
    return Uint8List(0);
  }
}

/// 把最新內容送給桌面小工具（只在 Android；失敗不影響 App）。
Future<void> syncHomeWidgets(Services s, {DateTime? now}) async {
  if (!HomeWidgetBridge.supported) return;
  try {
    await HomeWidgetBridge.update(await homeWidgetData(s, now: now));
  } catch (e) {
    debugPrint('小工具內容準備失敗（$e）');
  }
}
