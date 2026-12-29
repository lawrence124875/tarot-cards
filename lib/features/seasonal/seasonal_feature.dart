import 'package:flutter/material.dart';

import '../../app/app_feature.dart';
import '../../app/season_reminder_sync.dart';
import '../../core/tarot/spread.dart';
import '../draw/draw_page.dart';
import '../journal/month_review_page.dart';

/// 季節功能（0.9.0）：新月／滿月牌陣、每月回顧的通知開啟。入口在首頁季節橫幅與牌陣列表，不另佔首頁位置。
final seasonalFeature = AppFeature(
  id: 'seasonal',
  label: (l) => l.monthReviewTitle,
  placement: FeaturePlacement.none,
  openPayload: (nav, payload) {
    if (payload == MoonReminders.payloadNew || payload == MoonReminders.payloadFull) {
      final spread = payload == MoonReminders.payloadNew ? Spreads.newMoon : Spreads.fullMoon;
      nav.push(MaterialPageRoute<void>(builder: (_) => DrawPage(spread: spread)));
      return true;
    }
    final month = MonthReviewReminder.monthFrom(payload);
    if (month == null) return false;
    nav.push(MaterialPageRoute<void>(builder: (_) => MonthReviewPage(month: month)));
    return true;
  },
);
