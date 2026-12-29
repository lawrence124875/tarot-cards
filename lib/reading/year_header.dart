import 'package:flutter/material.dart';

import '../app/services.dart';
import '../app/theme.dart';
import '../core/numerology/birth_card.dart';
import '../core/numerology/numerology.dart';
import '../l10n/l10n.dart';

/// 新年牌陣抽的是哪一年：12 月抽的是明年，其他月份是今年。
int yearSpreadTarget(DateTime now) => now.month == 12 ? now.year + 1 : now.year;

/// 新年牌陣解讀頁頂端（0.9.0）：有生日時顯示那一年的個人流年數與年度牌；沒有生日時提示可輸入。
/// 生日只在本機計算。
class YearHeader extends StatelessWidget {
  const YearHeader({super.key, this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final year = yearSpreadTarget(now ?? DateTime.now());
    return ValueListenableBuilder<DateTime?>(
      valueListenable: s.birthdays.birthday,
      builder: (context, birth, _) {
        final lines = <String>[];
        if (birth == null) {
          lines.add(l.yearNoBirthday);
        } else {
          final py = Numerology.personalYear(birth, DateTime(year, 1, 1));
          lines.add(l.yearPersonal(year, py));
          lines.add(l.yearCardLine([for (final c in BirthCards.year(birth, year)) l.cardName(c)].join(' · ')));
        }
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: TarotColors.dawn.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(children: [
            for (final x in lines) Text(x, textAlign: TextAlign.center, style: t.bodyMedium),
          ]),
        );
      },
    );
  }
}
