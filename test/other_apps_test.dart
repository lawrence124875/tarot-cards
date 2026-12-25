import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_cards/features/settings/other_apps.dart';
import 'package:tarot_cards/l10n/l10n.dart';

import 'helpers.dart';

/// 設定頁「LC Lab 其他 App」：三列、Play 連結、11 語都有名稱與說明、圖示缺檔不壞。
void main() {
  test('連結為 Play 商店頁、不帶追蹤參數', () {
    expect(otherApps.map((a) => a.url), [
      'https://play.google.com/store/apps/details?id=com.lclab.qiangua',
      'https://play.google.com/store/apps/details?id=com.lclab.qimen',
      'https://play.google.com/store/apps/details?id=tw.bcc.englishapp',
      'https://play.google.com/store/apps/details?id=com.lclab.qimen',
    ]);
  });

  test('11 語都有名稱與說明', () {
    for (final lang in AppLanguages.all) {
      final l = lookupAppLocalizations(lang.locale);
      expect(l.otherAppsTitle, isNotEmpty);
      for (final a in otherApps) {
        expect(a.name(l), isNotEmpty);
        expect(a.desc(l), isNotEmpty);
      }
    }
  });

  // 奇門羅盤預設隱藏（Remote Config tr_other_app_com_lclab_qimen 未設），所以仍是兩列
  testWidgets('顯示兩列（含阿拉伯文由右至左）', (tester) async {
    for (final locale in [AppLanguages.zhHant.locale, AppLanguages.ar.locale]) {
      await tester.pumpWidget(testApp(testServices(), const Scaffold(body: OtherAppsSection()), locale: locale));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    }
  });
}
