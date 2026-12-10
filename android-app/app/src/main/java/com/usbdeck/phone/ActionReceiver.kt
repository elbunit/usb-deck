package com.usbdeck.phone

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import org.json.JSONArray

/** Buttons in the notification and in the widget: deliver, lock the PC, refresh. */
class ActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val action = intent.action ?: return
        val id = intent.getStringExtra("id") ?: ""
        val rule = intent.getStringExtra("rule") ?: ""

        if (action == DELIVER) {
            // the widget's "Dorëzo": the last finished render
            val fileId = id.ifEmpty { Deck.prefs(app).getString("last_id", "") ?: "" }
            val fileRule = if (id.isEmpty()) Deck.prefs(app).getString("last_rule", "") ?: "" else rule
            if (fileId.isEmpty() || fileRule.isEmpty()) {
                // (the widget opens the app directly in this case – this is only a fallback)
                Toast.makeText(app, "Hap USB Deck për të zgjedhur marrësin", Toast.LENGTH_SHORT).show()
                return
            }
        }

        val pending = goAsync()
        Thread {
            val cmd = when (action) {
                DELIVER -> {
                    val fileId = id.ifEmpty { Deck.prefs(app).getString("last_id", "") ?: "" }
                    Deck.cmd("send").put("ids", JSONArray().put(fileId)).put("mode", "rules")
                }
                LOCK -> Deck.cmd("lock")
                else -> Deck.cmd("status")
            }
            val ok = Deck.post(app, cmd)
            Handler(Looper.getMainLooper()).post {
                val text = when {
                    !ok -> "⚠ Nuk arrita te PC-ja (internet?)"
                    action == DELIVER -> "📤 U nis dërgimi me WeTransfer"
                    action == LOCK -> "🔒 PC-ja po kyçet"
                    else -> "↻ Po rifreskoj…"
                }
                Toast.makeText(app, text, Toast.LENGTH_SHORT).show()
                pending.finish()
            }
        }.start()
    }

    companion object {
        const val DELIVER = "com.usbdeck.phone.DELIVER"
        const val LOCK = "com.usbdeck.phone.LOCK"
        const val REFRESH = "com.usbdeck.phone.REFRESH"

        fun pending(c: Context, action: String, id: String = "", rule: String = ""): PendingIntent {
            val i = Intent(c, ActionReceiver::class.java).setAction(action)
                .putExtra("id", id).putExtra("rule", rule)
            val code = (action + id).hashCode()
            return PendingIntent.getBroadcast(c, code, i,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
    }
}
