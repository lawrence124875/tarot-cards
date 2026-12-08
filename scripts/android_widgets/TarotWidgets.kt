package __PACKAGE__

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar

/**
 * 桌面小工具（0.7.0）：今日一張、今日流日。
 * 內容由 Flutter 端（lib/app/home_widget_sync.dart）透過 MethodChannel com.lclab.tarot/widgets 寫入；
 * 這裡只依日期決定顯示（隔天自動換回牌背），每天午夜後用不精確鬧鐘重畫一次（不需要任何權限）。
 */
object TarotWidgets {
    const val PREFS = "tarot_widgets"
    const val EXTRA_PAYLOAD = "tarot_widget_payload"
    const val ACTION_MIDNIGHT = "com.lclab.tarot.WIDGET_MIDNIGHT"

    fun prefs(c: Context): SharedPreferences = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun dayKey(c: Calendar = Calendar.getInstance()) =
        "${c.get(Calendar.YEAR)}-${c.get(Calendar.MONTH) + 1}-${c.get(Calendar.DAY_OF_MONTH)}"

    fun save(context: Context, data: Map<*, *>) {
        val e = prefs(context).edit().clear()
        for ((k, v) in data) {
            val key = k as? String ?: continue
            when (v) {
                is Boolean -> e.putBoolean(key, v)
                is String -> e.putString(key, v)
                is Number -> e.putString(key, v.toString())
            }
        }
        e.apply()
        refreshAll(context)
    }

    fun refreshAll(context: Context) {
        val m = AppWidgetManager.getInstance(context)
        DailyCardWidget.render(context, m, m.getAppWidgetIds(ComponentName(context, DailyCardWidget::class.java)))
        NumdayWidget.render(context, m, m.getAppWidgetIds(ComponentName(context, NumdayWidget::class.java)))
    }

    fun openApp(context: Context, payload: String, code: Int): PendingIntent {
        val i = Intent(context, MainActivity::class.java)
            .setAction("com.lclab.tarot.WIDGET_$payload")
            .putExtra(EXTRA_PAYLOAD, payload)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(context, code, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** 下一個午夜過後幾秒重畫（不精確即可：使用者看到時已換日）。 */
    fun scheduleMidnight(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val c = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_MONTH, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 5); set(Calendar.MILLISECOND, 0)
        }
        val i = Intent(context, DailyCardWidget::class.java).setAction(ACTION_MIDNIGHT)
        val pi = PendingIntent.getBroadcast(context, 7701, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        try { am.set(AlarmManager.RTC, c.timeInMillis, pi) } catch (_: Exception) {}
    }

    /** 讀 Flutter 資產（flutter_assets/...）縮到約 360px 高；逆位轉 180 度。 */
    fun asset(context: Context, path: String?, reversed: Boolean = false): Bitmap? {
        if (path.isNullOrEmpty()) return null
        val full = "flutter_assets/$path"
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            context.assets.open(full).use { BitmapFactory.decodeStream(it, null, bounds) }
            var sample = 1
            while (bounds.outHeight / (sample * 2) >= 360) sample *= 2
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            val bmp = context.assets.open(full).use { BitmapFactory.decodeStream(it, null, opts) } ?: return null
            if (!reversed) bmp
            else Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, Matrix().apply { postRotate(180f) }, true)
        } catch (_: Exception) {
            null
        }
    }
}

class DailyCardWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
        TarotWidgets.scheduleMidnight(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == TarotWidgets.ACTION_MIDNIGHT) {
            TarotWidgets.refreshAll(context)
            TarotWidgets.scheduleMidnight(context)
        }
    }

    companion object {
        fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val p = TarotWidgets.prefs(context)
            val drawn = p.getString("daily_day", "") == TarotWidgets.dayKey()
            val v = RemoteViews(context.packageName, R.layout.tarot_widget_daily)
            v.setTextViewText(R.id.tw_title, p.getString("daily_title", null) ?: context.getString(R.string.tarot_widget_daily))
            val art: Bitmap?
            if (drawn) {
                v.setTextViewText(R.id.tw_name, p.getString("daily_name", ""))
                val hint = p.getString("daily_hint", "") ?: ""
                v.setTextViewText(R.id.tw_hint, hint)
                v.setViewVisibility(R.id.tw_hint, if (hint.isEmpty()) View.GONE else View.VISIBLE)
                art = TarotWidgets.asset(context, p.getString("daily_art", null), p.getBoolean("daily_reversed", false))
            } else {
                v.setTextViewText(R.id.tw_name, p.getString("daily_prompt", null) ?: context.getString(R.string.tarot_widget_daily))
                v.setViewVisibility(R.id.tw_hint, View.GONE)
                art = TarotWidgets.asset(context, p.getString("daily_back", null))
            }
            if (art != null) v.setImageViewBitmap(R.id.tw_card, art) else v.setImageViewResource(R.id.tw_card, R.mipmap.ic_launcher)
            v.setOnClickPendingIntent(R.id.tw_root, TarotWidgets.openApp(context, "daily", 7702))
            for (id in ids) manager.updateAppWidget(id, v)
        }
    }
}

class NumdayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
        TarotWidgets.scheduleMidnight(context)
    }

    companion object {
        fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val p = TarotWidgets.prefs(context)
            val today = TarotWidgets.dayKey()
            // num_days：每行「日期<TAB>流日數字<TAB>主題」，App 每次開啟補到 45 天後
            val row = (p.getString("num_days", "") ?: "").lineSequence()
                .map { it.split('\t') }.firstOrNull { it.size >= 2 && it[0] == today }
            val v = RemoteViews(context.packageName, R.layout.tarot_widget_numday)
            val title = p.getString("num_title", null) ?: context.getString(R.string.tarot_widget_numday)
            if (row != null) {
                v.setTextViewText(R.id.tw_num, row[1])
                v.setViewVisibility(R.id.tw_num, View.VISIBLE)
                v.setTextViewText(R.id.tw_title, p.getString("num_label", null) ?: title)
                v.setTextViewText(R.id.tw_hint, row.getOrNull(2) ?: "")
            } else {
                v.setViewVisibility(R.id.tw_num, View.GONE)
                v.setTextViewText(R.id.tw_title, title)
                v.setTextViewText(R.id.tw_hint, p.getString("num_prompt", null) ?: "")
            }
            v.setOnClickPendingIntent(R.id.tw_root, TarotWidgets.openApp(context, "numerology", 7703))
            for (id in ids) manager.updateAppWidget(id, v)
        }
    }
}
