#!/usr/bin/env bash
# 桌面小工具（0.7.0）：今日一張、今日流日。由 patch_android.sh 在 MainActivity 設定好之後呼叫。
# 原生程式與版面放在 scripts/android_widgets/；小工具清單上的名稱取自 lib/l10n/*.arb（featureDaily、featureNumerology），不另外翻譯。
set -euo pipefail

SRC="scripts/android_widgets"
MANIFEST="android/app/src/main/AndroidManifest.xml"
RES="android/app/src/main/res"
MAIN_ACTIVITY=$(find android/app/src/main -name "MainActivity.kt" | head -n 1)
PKG=$(sed -n 's/^package \(.*\)$/\1/p' "$MAIN_ACTIVITY" | head -n 1)
[ -n "$PKG" ] || { echo "::error::讀不到 MainActivity 的 package"; exit 1; }

sed "s/__PACKAGE__/$PKG/" "$SRC/TarotWidgets.kt" > "$(dirname "$MAIN_ACTIVITY")/TarotWidgets.kt"
cp -r "$SRC/res/." "$RES/"

python3 - "$MANIFEST" "$MAIN_ACTIVITY" "$RES" << 'PYEOF'
import json, os, sys
manifest, activity, res = sys.argv[1:4]

m = open(manifest, encoding="utf-8").read()
if "DailyCardWidget" not in m:
    block = ""
    for cls, info, label in (("DailyCardWidget", "daily", "tarot_widget_daily"),
                             ("NumdayWidget", "numday", "tarot_widget_numday")):
        block += f'''        <receiver android:name=".{cls}" android:exported="false" android:label="@string/{label}">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/tarot_widget_{info}_info" />
        </receiver>
'''
    i = m.rfind("</application>")
    m = m[:i] + block + "    " + m[i:].lstrip()
    open(manifest, "w", encoding="utf-8").write(m)

k = open(activity, encoding="utf-8").read()
if "com.lclab.tarot/widgets" not in k:
    anchor = "super.configureFlutterEngine(flutterEngine)\n"
    if anchor not in k or "override fun configureFlutterEngine" not in k:
        raise SystemExit("MainActivity 格式不符，無法加入小工具通道")
    channel = anchor + '''        widgetPayload = intent?.getStringExtra(TarotWidgets.EXTRA_PAYLOAD)
        intent?.removeExtra(TarotWidgets.EXTRA_PAYLOAD)
        val wc = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.lclab.tarot/widgets")
        widgetChannel = wc
        wc.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    TarotWidgets.save(applicationContext, call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                    result.success(null)
                }
                "takeLaunchPayload" -> {
                    val p = widgetPayload
                    widgetPayload = null
                    result.success(p)
                }
                else -> result.notImplemented()
            }
        }
'''
    k = k.replace(anchor, channel, 1)
    fields = '''    private var widgetChannel: MethodChannel? = null
    private var widgetPayload: String? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val p = intent.getStringExtra(TarotWidgets.EXTRA_PAYLOAD) ?: return
        intent.removeExtra(TarotWidgets.EXTRA_PAYLOAD)
        val ch = widgetChannel
        if (ch == null) widgetPayload = p else ch.invokeMethod("open", p)
    }

    override fun configureFlutterEngine'''
    k = k.replace("    override fun configureFlutterEngine", fields, 1)
    open(activity, "w", encoding="utf-8").write(k)

# 小工具清單名稱：arb → Android 資源資料夾
folders = {"en": ["values"], "zh": ["values-zh"], "zh_Hans": ["values-b+zh+Hans", "values-zh-rCN", "values-zh-rSG"],
           "id": ["values-in"], "pt": ["values-pt"]}
def esc(s):
    s = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return s.replace("\\", "\\\\").replace("'", "\\'").replace('"', '\\"')
n = 0
for f in sorted(os.listdir("lib/l10n")):
    if not (f.startswith("app_") and f.endswith(".arb")):
        continue
    lang = f[4:-4]
    a = json.load(open(os.path.join("lib/l10n", f), encoding="utf-8"))
    if not a.get("featureDaily") or not a.get("featureNumerology"):
        continue
    xml = ('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
           f'    <string name="tarot_widget_daily">{esc(a["featureDaily"])}</string>\n'
           f'    <string name="tarot_widget_numday">{esc(a["featureNumerology"])}</string>\n</resources>\n')
    for d in folders.get(lang, [f"values-{lang}"]):
        os.makedirs(os.path.join(res, d), exist_ok=True)
        open(os.path.join(res, d, "tarot_widget_strings.xml"), "w", encoding="utf-8").write(xml)
        n += 1
if not os.path.exists(os.path.join(res, "values", "tarot_widget_strings.xml")):
    raise SystemExit("缺少英文小工具名稱（app_en.arb）")
print(f"小工具名稱：{n} 個語言資料夾")
PYEOF

grep -q 'com.lclab.tarot/widgets' "$MAIN_ACTIVITY" && grep -q 'NumdayWidget' "$MANIFEST" \
  && echo "已加入桌面小工具（今日一張、今日流日）" || { echo "::error::桌面小工具設定失敗"; exit 1; }
