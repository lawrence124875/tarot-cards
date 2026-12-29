import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/moon/moon_phase.dart';
import '../../core/tarot/spread.dart';
import '../../l10n/l10n.dart';
import '../../reading/year_header.dart';
import '../draw/spread_picker_page.dart';

/// 新年牌陣的季節：12/15–1/31 首頁顯示入口。
bool isYearSeason(DateTime d) => (d.month == 12 && d.day >= 15) || d.month == 1;

/// 首頁季節橫幅（0.9.0）：新月、滿月前後一天顯示月相牌陣；否則在新年季節顯示新年牌陣；其他時間不顯示。
class SeasonBanner extends StatelessWidget {
  const SeasonBanner({super.key, this.now});

  /// 測試用：固定今天。
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final today = now ?? DateTime.now();
    final moon = MoonPhases.near(today);
    final (IconData icon, String title, String body, Spread spread) = switch (moon?.phase) {
      MoonPhase.newMoon => (Icons.brightness_3_outlined, l.moonNewBanner, l.moonNewBody, Spreads.newMoon),
      MoonPhase.fullMoon => (Icons.brightness_1_outlined, l.moonFullBanner, l.moonFullBody, Spreads.fullMoon),
      null => (Icons.auto_awesome_outlined, l.seasonYearTitle, l.seasonYearBody(yearSpreadTarget(today)), Spreads.year),
    };
    if (moon == null && !isYearSeason(today)) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openSpread(context, spread),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(icon, color: TarotColors.earth),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: t.bodySmall?.copyWith(color: TarotColors.textSub)),
              ]),
            ),
            Icon(Icons.chevron_right, color: TarotColors.textSub),
          ]),
        ),
      ),
    );
  }
}
