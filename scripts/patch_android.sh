#!/usr/bin/env bash
# CI 產生 android/ 後套用 App 設定：桌面名稱、套件名稱、不鎖方向、無邊框畫面、桌面圖示、上傳金鑰簽署。
# 上傳金鑰的四個 Secrets 尚未設定時，改用除錯金鑰簽署（只能自己側載測試）。
set -euo pipefail

MANIFEST="android/app/src/main/AndroidManifest.xml"
# 桌面名稱：中文系統顯示「光穗塔羅」，其他語言顯示「AuraSpica Tarot」
sed -i 's/android:label="[^"]*"/android:label="@string\/app_name"/' "$MANIFEST"
RES="android/app/src/main/res"
for d in values values-zh; do
  mkdir -p "$RES/$d"
  [ "$d" = values ] && name="AuraSpica Tarot" || name="光穗塔羅"
  printf '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <string name="app_name">%s</string>\n</resources>\n' "$name" > "$RES/$d/strings.xml"
done

# 套件名稱（Google Play 身分，上傳後永遠不能改）：com.lclab.tarot
# 只改 applicationId；namespace 維持 flutter create 產生的值，MainActivity 不必搬移
GRADLE="android/app/build.gradle.kts"

# 新版 flutter create 範本啟用 AGP 9 的 android.newDsl，部分外掛尚不相容（2026-10-12 建置失敗），先關閉
grep -q '^android.newDsl' android/gradle.properties 2>/dev/null || echo 'android.newDsl=false' >> android/gradle.properties
sed -i 's/applicationId = "[^"]*"/applicationId = "com.lclab.tarot"/' "$GRADLE"
grep -q 'applicationId = "com.lclab.tarot"' "$GRADLE" && echo "套件名稱：com.lclab.tarot"
# 不鎖方向、不限制調整大小（2026-10-07）：Android 16 起大螢幕（平板、摺疊機）會忽略這些限制，
# Play Console 要求移除；橫放與寬螢幕由 App 版面處理（lib/shared/widgets/adaptive_layout.dart）。
# 0.2.0+42 以前這裡會加 screenOrientation="portrait"；保險起見，flutter create 範本若帶了也一併移除。
sed -i -E 's/[[:space:]]*android:(screenOrientation|resizeableActivity)="[^"]*"//g' "$MANIFEST"
if grep -qE 'android:(screenOrientation|resizeableActivity)=' "$MANIFEST"; then
  echo "::error::AndroidManifest 仍有方向或大小調整限制"; exit 1
fi
echo "未鎖方向、可調整大小"

# 日記回顧與今日一張提醒（flutter_local_notifications）：
# 1) 通知與開機權限；2) 兩個 receiver——少了它們排程會「成功」但時間到永遠不會跳出，
#    BootReceiver 讓重開機或更新後自動重新排程（智慧聽覺巡航 2026-09-27 的教訓）；
# 3) core library desugaring。
python3 - "$MANIFEST" "$GRADLE" << 'PYEOF'
import re, sys
manifest, gradle = sys.argv[1], sys.argv[2]
m = open(manifest, encoding="utf-8").read()
if "ScheduledNotificationReceiver" not in m:
    perms = ('    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n'
             '    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>\n')
    m = m.replace("<application", perms + "    <application", 1)
    receivers = '''        <receiver android:exported="false"
            android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false"
            android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
    </application>'''
    m = m.replace("</application>", receivers, 1)
    open(manifest, "w", encoding="utf-8").write(m)
g = open(gradle, encoding="utf-8").read()
if "isCoreLibraryDesugaringEnabled" not in g:
    g = re.sub(r'(compileOptions\s*\{)', r'\1\n        isCoreLibraryDesugaringEnabled = true', g, count=1)
if "coreLibraryDesugaring(" not in g:
    g = g.rstrip() + '\n\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
open(gradle, "w", encoding="utf-8").write(g)
PYEOF
if grep -q ScheduledNotificationBootReceiver "$MANIFEST" && grep -q isCoreLibraryDesugaringEnabled "$GRADLE"; then
  echo "已設定通知 receiver 與 desugaring"
else
  echo "::error::通知 receiver 或 desugaring 設定失敗（flutter create 範本可能改了）"; exit 1
fi

# 日記提醒在 release 版失敗的修正（0.1.0+9）：flutter_local_notifications 用 Gson 的 TypeToken
# 把已排程通知序列化保存；R8 壓縮若砍掉泛型資訊，zonedSchedule 會拋例外，
# 結果是「已記在日記，但提醒沒有設定成功」。智慧聽覺巡航也加了同樣的規則。
PROGUARD="android/app/proguard-rules.pro"
touch "$PROGUARD"
if ! grep -q "flutterlocalnotifications" "$PROGUARD"; then
  cat >> "$PROGUARD" << 'RULES'
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-dontwarn com.google.gson.**
RULES
fi
# Play「可能不會向所有使用者顯示無邊框畫面」：Play 靜態檢查找 EdgeToEdge.enable 的呼叫，
# R8 若把 enableEdgeToEdge() 內聯進 MainActivity.onCreate，Play 就找不到，即使實際已啟用。
if ! grep -q "androidx.activity.EdgeToEdge" "$PROGUARD"; then
  cat >> "$PROGUARD" << 'RULES'
-keep class androidx.activity.EdgeToEdge { *; }
-keepclassmembers class **.MainActivity { void onCreate(android.os.Bundle); }
RULES
fi
python3 - "$GRADLE" << 'PYEOF'
import re, sys
path = sys.argv[1]
g = open(path, encoding="utf-8").read()
if "proguard-rules.pro" not in g:
    ins = '\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")'
    g = re.sub(r'(release\s*\{)', lambda mt: mt.group(1) + ins, g, count=1)
    open(path, "w", encoding="utf-8").write(g)
PYEOF
grep -q "proguard-rules.pro" "$GRADLE" && echo "已套用 ProGuard 規則（通知排程）" || { echo "::error::ProGuard 規則未套用"; exit 1; }

# 呼吸音景背景播放與通知／鎖定畫面控制（audio_service，見 lib/core/audio/breath_audio_handler.dart）：
# 1) 前景服務權限；2) AudioService 與 MediaButtonReceiver；3) MainActivity 改繼承 AudioServiceFragmentActivity（是 ComponentActivity，可用 enableEdgeToEdge）；
# 4) launchMode=singleTask——AudioServiceFragmentActivity 共用同一個 FlutterEngine，點通知若另建第二個
#    MainActivity，舊的被銷毀時會把引擎拆走，畫面卡住（智慧聽覺巡航 2026-09-29 的教訓）。
python3 - "$MANIFEST" << 'PYEOF'
import re, sys
path = sys.argv[1]
m = open(path, encoding="utf-8").read()
if "com.ryanheise.audioservice.AudioService" not in m:
    # 不加 SCHEDULE_EXACT_ALARM：提醒改用不精確排程（Play 限制精確鬧鐘，2026-11-02 Lawrence 決定）
    perms = ('    <uses-permission android:name="android.permission.WAKE_LOCK"/>\n'
             '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\n'
             '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>\n')
    m = m.replace("    <application", perms + "    <application", 1)
    block = '''        <service android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService" />
            </intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON" />
            </intent-filter>
        </receiver>
    </application>'''
    m = m.replace("    </application>", block, 1)
tag = re.search(r'<activity\b[^>]*android:name="\.MainActivity"[^>]*>', m, re.S)
if not tag:
    raise SystemExit("找不到 MainActivity 的 <activity> 標籤")
t = tag.group(0)
if 'android:launchMode=' in t:
    nt = re.sub(r'android:launchMode="[^"]*"', 'android:launchMode="singleTask"', t)
else:
    nt = t.replace('android:name=".MainActivity"', 'android:name=".MainActivity"\n            android:launchMode="singleTask"', 1)
m = m.replace(t, nt, 1)
open(path, "w", encoding="utf-8").write(m)
PYEOF
MAIN_ACTIVITY=$(find android/app/src/main -name "MainActivity.kt" | head -n 1)
sed -i 's/import io.flutter.embedding.android.FlutterActivity/import com.ryanheise.audioservice.AudioServiceFragmentActivity/; s/class MainActivity *: *FlutterActivity()/class MainActivity : AudioServiceFragmentActivity()/' "$MAIN_ACTIVITY"
if grep -q AudioServiceFragmentActivity "$MAIN_ACTIVITY" && grep -q 'com.ryanheise.audioservice.AudioService"' "$MANIFEST" && grep -q 'launchMode="singleTask"' "$MANIFEST"; then
  echo "已設定背景播放（AudioService、AudioServiceFragmentActivity、singleTask）"
else
  echo "::error::背景播放設定失敗（flutter create 範本可能改了）"; exit 1
fi

# 無邊框畫面（Play Console「可能不會向所有使用者顯示無邊框畫面」）：Android 15 起 targetSdk 35 預設無邊框，
# 舊版 Android 也要啟用；Play 檢查的是 androidx.activity 的 enableEdgeToEdge()，所以 MainActivity 繼承
# AudioServiceFragmentActivity（ComponentActivity），在 super.onCreate 之前呼叫（第一個畫面就無邊框）。
# 系統列透明與圖示顏色仍由 Dart 端設定（lib/main.dart、theme.dart 的 tarotSystemBars），會覆蓋這裡的預設遮罩。
python3 - "$MAIN_ACTIVITY" "$GRADLE" << 'PYEOF'
import re, sys
activity, gradle = sys.argv[1], sys.argv[2]
k = open(activity, encoding="utf-8").read()
if "enableEdgeToEdge" not in k:
    k = k.replace("import com.ryanheise.audioservice.AudioServiceFragmentActivity",
                  "import android.os.Bundle\nimport androidx.activity.enableEdgeToEdge\nimport com.ryanheise.audioservice.AudioServiceFragmentActivity", 1)
    body = """class MainActivity : AudioServiceFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
    }
}
"""
    k, n = re.subn(r"class MainActivity : AudioServiceFragmentActivity\(\)\s*(\{\s*\})?\s*$", body, k)
    if n != 1:
        raise SystemExit("MainActivity 格式不符，無法加入無邊框設定")
    open(activity, "w", encoding="utf-8").write(k)
g = open(gradle, encoding="utf-8").read()
if "androidx.activity:activity" not in g:
    g = g.rstrip() + '\n\ndependencies {\n    implementation("androidx.activity:activity-ktx:1.9.3")\n}\n'
    open(gradle, "w", encoding="utf-8").write(g)
PYEOF
# 通知權限被拒、系統不再跳詢問時，帶使用者去本 App 的系統通知設定（lib/core/reminders/local_notification_reminders.dart）。
python3 - "$MAIN_ACTIVITY" << 'PYEOF'
import sys
activity = sys.argv[1]
k = open(activity, encoding="utf-8").read()
if "com.lclab.tarot/settings" not in k:
    k = k.replace("import android.os.Bundle",
                  "import android.content.Intent\nimport android.net.Uri\nimport android.os.Build\nimport android.os.Bundle\nimport android.provider.Settings\nimport io.flutter.embedding.engine.FlutterEngine\nimport io.flutter.plugin.common.MethodChannel", 1)
    method = """
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.lclab.tarot/settings").setMethodCallHandler { call, result ->
            if (call.method != "openNotificationSettings") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
            val intent = if (Build.VERSION.SDK_INT >= 26)
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            else details
            try {
                startActivity(intent)
            } catch (e: Exception) {
                try { startActivity(details) } catch (_: Exception) {}
            }
            result.success(null)
        }
    }
}
"""
    i = k.rstrip().rfind("}")
    if "import io.flutter.plugin.common.MethodChannel" not in k or i < 0:
        raise SystemExit("MainActivity 格式不符，無法加入通知設定通道")
    k = k[:i].rstrip() + "\n" + method
    open(activity, "w", encoding="utf-8").write(k)
PYEOF
grep -q 'com.lclab.tarot/settings' "$MAIN_ACTIVITY" || { echo "::error::MainActivity 未加入通知設定通道"; exit 1; }

if grep -q 'enableEdgeToEdge()' "$MAIN_ACTIVITY"; then
  echo "已啟用無邊框畫面（MainActivity enableEdgeToEdge）"
else
  echo "::error::無邊框設定失敗"; exit 1
fi

# 桌面小工具（今日一張、今日流日；MainActivity 通道設定好之後）
bash scripts/patch_widgets.sh

# 桌面圖示：覆蓋 flutter create 的預設圖示，含 Android 8+ 自適應圖示
cp -r branding/android/res/. android/app/src/main/res/
echo "已套用桌面圖示"

GRADLE_KTS="android/app/build.gradle.kts"

if [ -z "${ANDROID_KEYSTORE_BASE64:-}" ]; then
  echo "::warning::尚未設定上傳金鑰 Secrets，本次以除錯金鑰簽署（每次建置簽章不同，安裝新版前須先移除舊版）"
  echo "SIGNING=除錯金鑰" >> "$GITHUB_ENV"
  exit 0
fi

echo "$ANDROID_KEYSTORE_BASE64" | base64 -d > android/app/upload-key.jks
cat > android/key.properties << PROPS
storePassword=$ANDROID_KEYSTORE_PASSWORD
keyPassword=$ANDROID_KEY_PASSWORD
keyAlias=$ANDROID_KEY_ALIAS
storeFile=upload-key.jks
PROPS

python3 - "$GRADLE_KTS" << 'PYEOF'
import re, sys
path = sys.argv[1]
s = open(path, encoding="utf-8").read()
if "tarot_release_signing" not in s:
    s = "import java.util.Properties\nimport java.io.FileInputStream\n\n" + s
    s = s.replace("android {", '''// tarot_release_signing
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {''', 1)
    s = s.replace("    buildTypes {", '''    signingConfigs {
        create("release") {
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
        }
    }

    buildTypes {''', 1)
    new = re.sub(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
                 'signingConfig = signingConfigs.getByName("release")', s)
    if new == s:
        new = re.sub(r'(release\s*\{)', r'\1\n            signingConfig = signingConfigs.getByName("release")', s, count=1)
    s = new
open(path, "w", encoding="utf-8").write(s)
PYEOF

echo "SIGNING=上傳金鑰" >> "$GITHUB_ENV"
echo "已設定上傳金鑰簽署"
