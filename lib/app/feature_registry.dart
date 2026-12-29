import '../features/breath/breath_feature.dart';
import '../features/cross/cross_feature.dart';
import '../features/cross/cross_hub_feature.dart';
import '../features/cross/triple_feature.dart';
import '../features/daily/daily_feature.dart';
import '../features/draw/draw_feature.dart';
import '../features/journal/journal_feature.dart';
import '../features/learn/learn_feature.dart';
import '../features/lenormand/lenormand_feature.dart';
import '../features/numerology/numerology_feature.dart';
import '../features/runes/rune_feature.dart';
import '../features/seasonal/seasonal_feature.dart';
import '../core/telemetry/remote_flags.dart';
import 'app_feature.dart';

export 'app_feature.dart';

/// 功能註冊表：增減功能＝增減這裡的一行（日後可再以 Remote Config 遠端開關）。
final List<AppFeature> registeredFeatures = [
  dailyFeature,
  drawFeature,
  learnFeature,
  lenormandFeature,
  runeFeature,
  numerologyFeature,
  crossHubFeature,
  crossFeature,
  tripleFeature,
  journalFeature,
  breathFeature,
  seasonalFeature,
];

/// 目前開放的功能：註冊表中、且遠端開關（`tr_feature_<id>`，§18）沒有關掉的。
/// 首頁與解讀頁的入口都由這裡決定；通知開啟（payload）仍走完整的註冊表。
/// 「交叉解讀」入口：雙、三系統都關掉時一起隱藏。
Iterable<AppFeature> activeFeatures(RemoteFlags flags) => registeredFeatures.where((f) =>
    flags.featureEnabled(f.id) &&
    (f.id != crossHubFeature.id || flags.featureEnabled(crossFeature.id) || flags.featureEnabled(tripleFeature.id)));
