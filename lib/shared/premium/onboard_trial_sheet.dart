import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/events/event_bus.dart';
import '../../core/monetization/premium_service.dart';
import '../../l10n/l10n.dart';
import 'paywall_page.dart';

/// 新手免費試用面板（0.8.0，[OnboardTrialOffer]）。首頁在上層頁面關掉、回到首頁時呼叫：
/// 第一次抽牌後才會真的顯示，而且一生只一次；會員、遠端開關關閉、不能購買時不顯示。
/// 等返回動畫結束、確認首頁仍在最上層（沒有疊在插頁、解讀或其他對話框上）才顯示。
Future<void> maybeShowOnboardTrial(BuildContext context) async {
  final s = AppServices.of(context);
  final offer = s.onboardTrial;
  if (!offer.pending || s.isPremium || !s.limits.onboardTrial || !s.premium.canPurchase) return;
  await Future<void>.delayed(const Duration(milliseconds: 450)); // 返回動畫結束後再出現
  // 上面又開了別的頁面：下次回到首頁再說
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
  // 試用天數由商店決定（不符資格的使用者沒有試用）；讀不到就用中性的「升級會員」。
  List<SubscriptionPlan> plans;
  try {
    plans = await s.premium.plans().timeout(const Duration(seconds: 4));
  } catch (_) {
    plans = const [];
  }
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
  if (!await offer.take(premium: s.isPremium, enabled: s.limits.onboardTrial)) return;
  if (!context.mounted) return;
  final yearly = plans.where((p) => p.period == PlanPeriod.yearly).firstOrNull;
  final trialDays = (yearly?.hasTrial ?? false) ? yearly!.trialDays : null;
  s.events.emit(OnboardTrialShown(trial: trialDays != null));
  final go = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true, // 手機橫放時面板矮，內容改可捲動
    builder: (_) => OnboardTrialSheet(trialDays: trialDays),
  );
  if (!context.mounted) return;
  if (go ?? false) {
    s.events.emit(const OnboardTrialTapped());
    await openPaywall(context, source: 'onboard_trial');
  } else {
    s.events.emit(const OnboardTrialDismissed());
  }
}

/// 面板內容：標題（有試用寫「免費試用 N 天」，否則「升級會員」）、三項會員福利、
/// 主要按鈕（回傳 true，呼叫端開訂閱頁）與「先不要」。
class OnboardTrialSheet extends StatelessWidget {
  const OnboardTrialSheet({super.key, this.trialDays});

  /// 商店給的試用天數；null＝沒有試用。
  final int? trialDays;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l = context.l10n;
    final days = trialDays;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.card_giftcard, color: TarotColors.rice, size: 32),
            const SizedBox(height: 8),
            Text(days != null ? l.onboardTrialTitle(days) : l.onboardUpgradeTitle,
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700), textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Text(l.onboardTrialBody, style: t.bodyMedium?.copyWith(color: TarotColors.textSub), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            for (final b in [l.premiumBenefitCross, l.premiumBenefitCourses, l.premiumBenefitNoAds])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Icon(Icons.check, size: 18, color: TarotColors.earth),
                  const SizedBox(width: 12),
                  Expanded(child: Text(b, style: t.bodyLarge)),
                ]),
              ),
            if (days != null) ...[
              const SizedBox(height: 4),
              Text(l.premiumTrialNote, style: t.bodySmall?.copyWith(color: TarotColors.textSub), textAlign: TextAlign.center),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(days != null ? l.premiumStartTrial : l.onboardSeePlans),
            ),
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.notNow)),
          ],
        ),
      ),
    );
  }
}
