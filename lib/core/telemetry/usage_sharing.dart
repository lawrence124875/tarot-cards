import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 歐洲經濟區（歐盟 27 國＋冰島、列支敦斯登、挪威，含法國海外省）、英國、瑞士：
/// 使用統計須先取得同意，預設關閉，使用者自己在設定打開才蒐集。
const optInRegions = {
  'AT', 'BE', 'BG', 'HR', 'CY', 'CZ', 'DK', 'EE', 'FI', 'FR', 'DE', 'GR', 'HU', 'IE', 'IT', 'LV', 'LT', 'LU', //
  'MT', 'NL', 'PL', 'PT', 'RO', 'SK', 'SI', 'ES', 'SE', //
  'GF', 'GP', 'MQ', 'RE', 'YT', 'MF', 'AX', //
  'IS', 'LI', 'NO', 'GB', 'CH',
};

/// 只在上述地區使用的語言：裝置語系沒帶國家時，用來推斷是否在歐洲（英、法、西、葡等全球語言不算）。
const _optInLanguages = {
  'de', 'it', 'pl', 'nl', 'sv', 'da', 'fi', 'el', 'cs', 'sk', 'hu', 'ro', 'bg', 'hr', 'sl', 'et', 'lv', 'lt', //
  'ga', 'mt', 'is', 'nb', 'nn', 'no', 'lb', 'rm',
};

/// 依裝置語系（地區設定）判斷是否須先同意才統計。先看有帶國家的語系；都沒帶國家才看第一個語言。
bool requiresOptIn(List<Locale> locales) {
  for (final l in locales) {
    final c = l.countryCode;
    if (c != null && c.isNotEmpty) return optInRegions.contains(c.toUpperCase());
  }
  return locales.isNotEmpty && _optInLanguages.contains(locales.first.languageCode.toLowerCase());
}

/// 啟動時的開關值：使用者選過就照他的選擇；從沒選過，歐洲（[requiresOptIn]）視為未同意，其他地區預設分享。
bool initialSharing({required bool? saved, required bool optIn}) => saved ?? !optIn;

/// 「分享匿名使用統計與當機報告」開關（HANDOFF §18.4）。歐洲以外預設開、歐洲預設關（見 [initialSharing]）；
/// 關掉後 Analytics 與 Crashlytics 都停止蒐集。
/// 實際開關 Firebase 由 [apply] 處理（main.dart 傳入 FirebaseTelemetry.setSharing），本類別不碰 Firebase。
class UsageSharing {
  UsageSharing({required bool initial, required UsageSharingStore store, this.apply})
      : _store = store,
        enabled = ValueNotifier(initial);

  final ValueNotifier<bool> enabled;
  final UsageSharingStore _store;
  final Future<void> Function(bool enabled)? apply;

  Future<void> set(bool value) async {
    if (enabled.value == value) return;
    enabled.value = value;
    await _store.save(value);
    await apply?.call(value);
  }
}

abstract class UsageSharingStore {
  /// 使用者選過的值；沒選過＝null（由 [initialSharing] 依地區決定預設）。
  Future<bool?> load();
  Future<void> save(bool enabled);
}

class MemoryUsageSharingStore implements UsageSharingStore {
  MemoryUsageSharingStore([this.value]);

  bool? value;

  @override
  Future<bool?> load() async => value;

  @override
  Future<void> save(bool enabled) async => value = enabled;
}

/// 存在 App 文件資料夾的 `usage_sharing.json`。
class FileUsageSharingStore implements UsageSharingStore {
  Future<File> _file() async => File('${(await getApplicationDocumentsDirectory()).path}/usage_sharing.json');

  @override
  Future<bool?> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return null;
      final v = (jsonDecode(await f.readAsString()) as Map)['enabled'];
      return v is bool ? v : null;
    } catch (_) {
      return null; // 讀不到＝當作沒選過
    }
  }

  @override
  Future<void> save(bool enabled) async {
    try {
      await (await _file()).writeAsString(jsonEncode({'enabled': enabled}));
    } catch (_) {
      // 寫不進去：本次仍生效，下次啟動回到地區預設
    }
  }
}
