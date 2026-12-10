package com.usbdeck.phone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.widget.RemoteViews

/** Home-screen widget: the render on the PC (name, %, bar) + Dorëzo / Kyç / ↻. */
class DeckWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context))
        if (Deck.prefs(context).getBoolean("live", true)) LiveService.start(context)
    }

    companion object {
        fun refresh(c: Context) {
            val m = AppWidgetManager.getInstance(c)
            val ids = m.getAppWidgetIds(ComponentName(c, DeckWidget::class.java))
            if (ids.isEmpty()) return
            val v = views(c)
            for (id in ids) m.updateAppWidget(id, v)
        }

        fun views(c: Context): RemoteViews {
            val p = Deck.prefs(c)
            val v = RemoteViews(c.packageName, R.layout.widget)
            val st = p.getString("r_state", "") ?: ""
            val pct = p.getInt("r_pct", -1)
            val online = p.getBoolean("online", false)
            val lastName = p.getString("last_name", "") ?: ""
            val lastRule = p.getString("last_rule", "") ?: ""

            when {
                !Deck.paired(c) -> {
                    v.setTextViewText(R.id.w_title, "USB Deck")
                    v.setTextViewText(R.id.w_pct, "")
                    v.setTextViewText(R.id.w_line, "Hap aplikacionin dhe lidhu me PC-në")
                    v.setProgressBar(R.id.w_bar, 100, 0, false)
                }
                st == "started" || st == "progress" -> {
                    v.setTextViewText(R.id.w_title, "🎬 " + (p.getString("r_name", "") ?: ""))
                    v.setTextViewText(R.id.w_pct, if (pct >= 0) "$pct%" else "…")
                    val eta = p.getString("r_eta", "") ?: ""
                    v.setTextViewText(R.id.w_line, if (eta.isNotEmpty()) "Render · edhe $eta" else "Po renderohet")
                    v.setProgressBar(R.id.w_bar, 100, pct.coerceAtLeast(0), pct < 0)
                }
                st == "done" -> {
                    v.setTextViewText(R.id.w_title, "✅ " + (p.getString("r_name", "") ?: ""))
                    v.setTextViewText(R.id.w_pct, "GATI")
                    v.setTextViewText(R.id.w_line, if (lastRule.isNotEmpty()) "Dorëzo → $lastRule" else "Render-i mbaroi")
                    v.setProgressBar(R.id.w_bar, 100, 100, false)
                }
                st == "failed" -> {
                    v.setTextViewText(R.id.w_title, "⚠️ " + (p.getString("r_name", "") ?: ""))
                    v.setTextViewText(R.id.w_pct, "")
                    v.setTextViewText(R.id.w_line, "Render-i dështoi")
                    v.setProgressBar(R.id.w_bar, 100, 0, false)
                }
                else -> {
                    val pc = Deck.pcName(c)
                    v.setTextViewText(R.id.w_title, "USB Deck" + if (pc.isNotEmpty()) " · $pc" else "")
                    v.setTextViewText(R.id.w_pct, if (online) "●" else "○")
                    val wt = p.getString("wt_line", "") ?: ""
                    val pj = p.getString("pj_state", "") ?: ""
                    v.setTextViewText(R.id.w_line, when {
                        !online -> "Pa lidhje me PC-në"
                        pj in listOf("opening", "text", "scheduled", "delivering", "failed") -> p.getString("pj_line", "") ?: ""
                        wt.isNotEmpty() -> wt
                        lastName.isNotEmpty() -> "I fundit: $lastName"
                        else -> "Asnjë render tani"
                    })
                    v.setProgressBar(R.id.w_bar, 100, 0, false)
                }
            }
            v.setTextViewText(R.id.w_deliver, if (lastRule.isNotEmpty()) "📤 → $lastRule" else "📤 Dorëzo")
            val lastId = p.getString("last_id", "") ?: ""
            // with a MediaSender rule: send straight away; without: open the app to choose the recipient
            v.setOnClickPendingIntent(R.id.w_deliver,
                if (lastRule.isNotEmpty() && lastId.isNotEmpty()) ActionReceiver.pending(c, ActionReceiver.DELIVER)
                else MainActivity.openFile(c, lastId))
            v.setOnClickPendingIntent(R.id.w_lock, ActionReceiver.pending(c, ActionReceiver.LOCK))
            v.setOnClickPendingIntent(R.id.w_refresh, ActionReceiver.pending(c, ActionReceiver.REFRESH))
            v.setOnClickPendingIntent(R.id.w_title, MainActivity.open(c))
            v.setOnClickPendingIntent(R.id.w_line, MainActivity.open(c))
            return v
        }
    }
}
