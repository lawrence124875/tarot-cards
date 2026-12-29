import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/journal/journal_stats.dart';
import '../../core/tarot/tarot_card.dart';
import '../../l10n/l10n.dart';

/// 日記統計的內容（張數、大牌與各花色長條、逆位、出現兩次以上的牌）；日記統計與每月回顧共用。
class JournalStatsBody extends StatelessWidget {
  const JournalStatsBody({super.key, required this.stats});

  final JournalStats stats;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (stats.total == 0)
            Text(l.journalStatsEmpty)
          else ...[
            Text(l.journalStatsCards(stats.total)),
            const SizedBox(height: 12),
            for (final row in [
              (l.arcanaMajor, stats.majors),
              for (final s in Suit.values) ('${l.suitName(s)}（${l.elementLabel(s.element)}）', stats.suits[s]!),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  SizedBox(width: 120, child: Text(row.$1, style: t.bodySmall)),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: row.$2 / stats.total,
                        minHeight: 8,
                        color: TarotColors.rice,
                        backgroundColor: TarotColors.mountain.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                  SizedBox(width: 36, child: Text('${row.$2}', textAlign: TextAlign.end, style: t.bodySmall)),
                ]),
              ),
            const SizedBox(height: 8),
            Text(l.journalStatsReversed(stats.reversed, stats.total), style: t.bodySmall),
            if (stats.top.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(l.journalStatsTop, style: t.titleSmall),
              const SizedBox(height: 6),
              for (final c in stats.top) Text('${l.cardName(c.cardId)}　${l.journalStatsTimes(c.count)}'),
            ],
          ],
    ]);
  }
}
