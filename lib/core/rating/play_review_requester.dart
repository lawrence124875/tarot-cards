import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';

import 'review_prompt.dart';

/// Google Play In-App Review。**唯一 import in_app_review 的檔案**。
/// 只在 Android 正式版請求（iOS、除錯版、私人版 FORCE_PREMIUM 不請求）；Google 自己控制顯示頻率，請求不一定會跳出。
class PlayReviewRequester implements ReviewRequester {
  const PlayReviewRequester();

  static const _personal = bool.fromEnvironment('FORCE_PREMIUM');

  @override
  Future<bool> request() async {
    if (defaultTargetPlatform != TargetPlatform.android || kDebugMode || _personal) return false;
    try {
      final r = InAppReview.instance;
      if (!await r.isAvailable()) return false;
      await r.requestReview();
      return true;
    } catch (e) {
      debugPrint('評分請求失敗：$e'); // 側載、沒有 Play 時會失敗，不影響使用
      return false;
    }
  }
}
