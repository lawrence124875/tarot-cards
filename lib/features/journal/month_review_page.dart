import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/journal/journal_entry.dart';
import '../../core/journal/journal_stats.dart';
import '../../l10n/l10n.dart';
import '../../shared/premium/paywall_page.dart';
import '../../shared/widgets/adaptive_layout.dart';
import 'journal_stats_view.dart';

/// 每月回顧的反思問題（ARB monthReviewQ1–Q8），依月份輪替（同一個月固定同一題）。
String monthReviewQuestion(AppLocalizations l, DateTime month) {
  final qs = [
    l.monthReviewQ1,
    l.monthReviewQ2,
    l.monthReviewQ3,
    l.monthReviewQ4,
    l.monthReviewQ5,
    l.monthReviewQ6,
    l.monthReviewQ7,
    l.monthReviewQ8,
  ];
  return qs[(month.year * 12 + month.month) % qs.length];
}

/// 每月回顧（0.9.0）：一個月的抽牌次數、張數、大牌與花色分布、常出現的牌，加一題反思問題。
/// 只是自己紀錄的整理，不是預測。免費版只看得到日記可見範圍（近 N 天）內的紀錄；整個月都在範圍外時顯示付費牆入口。
class MonthReviewPage extends StatefulWidget {
  const MonthReviewPage({super.key, this.month});

  /// 要看的月份；省略＝這個月（1 日到 3 日時預設上個月）。
  final DateTime? month;

  @override
  State<MonthReviewPage> createState() => _MonthReviewPageState();
}

class _MonthReviewPageState extends State<MonthReviewPage> {
  late final Services _s = AppServices.of(context);
  late DateTime _month = widget.month ?? _defaultMonth(DateTime.now());
  List<JournalEntry> _entries = const [];
  bool _loaded = false;

  static DateTime _defaultMonth(DateTime now) =>
      now.day <= 3 ? DateTime(now.year, now.month - 1) : DateTime(now.year, now.month);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final all = await _s.journal?.all() ?? const <JournalEntry>[];
    if (!mounted) return;
    setState(() {
      _entries = all;
      _loaded = true;
    });
  }

  void _shift(int months) => setState(() => _month = DateTime(_month.year, _month.month + months));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final ml = MaterialLocalizations.of(context);
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    final cutoff = _s.journalCutoff(now);
    final monthEnd = DateTime(_month.year, _month.month + 1);
    final locked = cutoff != null && !monthEnd.isAfter(cutoff);
    final inMonth = [
      for (final e in _entries)
        if (e.createdAt.year == _month.year &&
            e.createdAt.month == _month.month &&
            (cutoff == null || !e.createdAt.isBefore(cutoff)))
          e,
    ];
    final stats = JournalStats.from(inMonth);
    return Scaffold(
      appBar: AppBar(title: Text(l.monthReviewTitle)),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: readablePadding(context, top: 8, bottom: 40),
              children: [
                Row(children: [
                  IconButton(
                    tooltip: ml.previousMonthTooltip,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _shift(-1),
                  ),
                  Expanded(child: Text(ml.formatMonthYear(_month), textAlign: TextAlign.center, style: t.titleLarge)),
                  IconButton(
                    tooltip: ml.nextMonthTooltip,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: isCurrent ? null : () => _shift(1),
                  ),
                ]),
                const SizedBox(height: 12),
                if (locked)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        Icon(Icons.lock_clock_outlined, color: TarotColors.rice),
                        const SizedBox(height: 8),
                        Text(l.monthReviewLocked(_s.limits.journalDays), textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () async {
                            if (await openPaywall(context, source: 'month_review') && mounted) setState(() {});
                          },
                          child: Text(l.monthReviewUnlock),
                        ),
                      ]),
                    ),
                  )
                else if (inMonth.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l.monthReviewEmpty, textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: TarotColors.textSub)),
                  )
                else ...[
                  Text(l.monthReviewCount(inMonth.length), style: t.titleMedium),
                  const SizedBox(height: 12),
                  JournalStatsBody(stats: stats),
                ],
                if (!locked) ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: TarotColors.dawn.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(children: [
                      Text(l.monthReviewQuestion, style: t.bodySmall),
                      const SizedBox(height: 6),
                      Text(monthReviewQuestion(l, _month), textAlign: TextAlign.center, style: t.bodyLarge),
                    ]),
                  ),
                ],
                const SizedBox(height: 16),
                Text(l.journalStatsNote, style: t.bodySmall?.copyWith(color: TarotColors.textSub)),
              ],
            ),
    );
  }
}
