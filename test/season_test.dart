import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_cards/app/season_reminder_sync.dart';
import 'package:tarot_cards/core/moon/moon_phase.dart';
import 'package:tarot_cards/core/numerology/birth_card.dart';
import 'package:tarot_cards/features/seasonal/season_banner.dart';
import 'package:tarot_cards/reading/year_header.dart';

void main() {
  group('月相（0.9.0）', () {
    test('2027 年 1 月：1/7 新月、1/22 滿月（UTC，誤差數分鐘）', () {
      final e = MoonPhases.upcoming(DateTime.utc(2027, 1, 1), count: 2);
      expect(e[0].phase, MoonPhase.newMoon);
      expect(e[0].at.difference(DateTime.utc(2027, 1, 7, 20, 24)).inMinutes.abs(), lessThan(30));
      expect(e[1].phase, MoonPhase.fullMoon);
      expect(e[1].at.difference(DateTime.utc(2027, 1, 22, 12, 17)).inMinutes.abs(), lessThan(30));
    });

    test('2026-12-24 滿月附近，前後一天才算', () {
      expect(MoonPhases.near(DateTime(2026, 12, 24))?.phase, MoonPhase.fullMoon);
      expect(MoonPhases.near(DateTime(2026, 12, 15)), isNull);
    });

    test('依時間排序、新月滿月交替', () {
      final e = MoonPhases.upcoming(DateTime.utc(2026, 6, 1), count: 12);
      for (var i = 1; i < e.length; i++) {
        expect(e[i].at.isAfter(e[i - 1].at), isTrue);
        expect(e[i].phase, isNot(e[i - 1].phase));
        final days = e[i].at.difference(e[i - 1].at).inHours / 24;
        expect(days, inInclusiveRange(13.5, 16.0));
      }
    });
  });

  group('生日牌（Greer）', () {
    test('1985-03-21：3＋21＋1985＝2009 → 11 → 正義、命運之輪…', () {
      expect(BirthCards.birth(DateTime(1985, 3, 21)), [11, 2]);
    });
    test('19 → 10 → 1 三張；22 → 愚者＋皇帝；個位數一張', () {
      expect(BirthCards.fromSum(19), [19, 10, 1]);
      expect(BirthCards.fromSum(22), [0, 4]);
      expect(BirthCards.fromSum(1993), [0, 4]);
      expect(BirthCards.fromSum(7), [7]);
    });
    test('年度牌用指定年份', () {
      expect(BirthCards.year(DateTime(1990, 5, 9), 2027), BirthCards.fromSum(5 + 9 + 2027));
    });
  });

  test('新年季節與目標年份', () {
    expect(isYearSeason(DateTime(2026, 12, 14)), isFalse);
    expect(isYearSeason(DateTime(2026, 12, 15)), isTrue);
    expect(isYearSeason(DateTime(2027, 1, 31)), isTrue);
    expect(isYearSeason(DateTime(2027, 2, 1)), isFalse);
    expect(yearSpreadTarget(DateTime(2026, 12, 29)), 2027);
    expect(yearSpreadTarget(DateTime(2027, 1, 5)), 2027);
  });

  test('每月回顧通知 payload', () {
    final p = MonthReviewReminder.payloadFor(DateTime(2027, 1));
    expect(p, 'month_review:2027-01');
    expect(MonthReviewReminder.monthFrom(p), DateTime(2027, 1));
    expect(MonthReviewReminder.monthFrom('daily'), isNull);
  });
}
