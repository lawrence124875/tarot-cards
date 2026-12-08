import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_cards/app/home_widget_sync.dart';
import 'package:tarot_cards/core/daily/daily_card.dart';
import 'package:tarot_cards/core/numerology/numerology.dart';
import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('桌面小工具：未抽、已抽、流日 45 天', () async {
    final s = testServices();
    final now = DateTime(2026, 12, 8, 9);
    var d = await homeWidgetData(s, now: now);
    expect(d['daily_day'], '', reason: '未抽：原生端顯示牌背');
    expect(d['daily_prompt'], isNotEmpty);
    expect(d['num_days'], '', reason: '沒有生日');
    expect(d['num_prompt'], isNotEmpty);

    final c = await s.daily.drawToday(now, Random(1));
    await s.birthdays.save(DateTime(1990, 5, 23));
    d = await homeWidgetData(s, now: now);
    expect(d['daily_day'], DailyCardStore.dayKey(now));
    expect(d['daily_name'], isNotEmpty);
    expect(d['daily_reversed'], c.reversed);
    final rows = (d['num_days'] as String).split('\n');
    expect(rows, hasLength(homeWidgetNumdays));
    final first = rows.first.split('\t');
    expect(first[0], '2026-12-8');
    expect(first[1], '${Numerology.personalDay(DateTime(1990, 5, 23), now)}');
    expect(rows.last.split('\t')[0], DailyCardStore.dayKey(DateTime(2026, 12, 8 + homeWidgetNumdays - 1)));
  });
}
