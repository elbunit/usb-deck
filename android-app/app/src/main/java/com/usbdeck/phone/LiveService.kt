package com.usbdeck.phone

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

/**
 * Keeps ONE quiet connection to the relay open and waits. The PC only writes when something
 * happens (render started / +5 % / done / failed, WeTransfer sent), so the phone sleeps in between.
 * Shows the live render progress in a notification and keeps the widget up to date.
 */
class LiveService : Service() {

    @Volatile private var running = false
    private var worker: Thread? = null
    @Volatile private var conn: HttpURLConnection? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        channels(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!Deck.paired(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        val n = liveNotification(this)
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(ID_LIVE, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(ID_LIVE, n)
        }
        if (worker?.isAlive != true) {
            running = true
            worker = Thread { loop() }.also { it.start() }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        try { conn?.disconnect() } catch (_: Exception) {}
        super.onDestroy()
    }

    private fun loop() {
        var backoff = 3000L
        while (running) {
            try {
                val p = Deck.prefs(this)
                val since = p.getString("since", "")?.ifEmpty { "2m" } ?: "2m"
                val url = URL(Deck.server(this) + "/" + Deck.topic(this, "pc") + "/json?since=" + since)
                val c = url.openConnection() as HttpURLConnection
                c.connectTimeout = 20000
                c.readTimeout = 120000          // the server sends a keepalive every ~45 s
                conn = c
                val reader = BufferedReader(InputStreamReader(c.inputStream, Charsets.UTF_8))
                setOnline(true)
                backoff = 3000L
                Deck.send(this, Deck.cmd("status"))      // fresh state after every (re)connect
                while (running) {
                    val line = reader.readLine() ?: break
                    if (line.isBlank()) continue
                    val ev = try { JSONObject(line) } catch (e: Exception) { continue }
                    if (ev.optString("event") != "message") continue
                    p.edit().putString("since", ev.optString("id")).apply()
                    val msg = try { JSONObject(ev.optString("message")) } catch (e: Exception) { continue }
                    handle(msg)
                    Deck.dispatch(msg)
                }
                reader.close()
            } catch (e: Exception) {
                setOnline(false)
            }
            if (!running) break
            try { Thread.sleep(backoff) } catch (_: InterruptedException) {}
            backoff = (backoff * 2).coerceAtMost(60000L)
        }
    }

    private fun setOnline(on: Boolean) {
        val p = Deck.prefs(this)
        if (p.getBoolean("online", false) != on) {
            p.edit().putBoolean("online", on).apply()
            DeckWidget.refresh(this)
            notifyLive()
        }
    }

    private fun handle(m: JSONObject) {
        when (m.optString("type")) {
            "render" -> {
                Deck.saveRender(this, m)
                notifyLive()
                DeckWidget.refresh(this)
                when (m.optString("state")) {
                    "done" -> doneNotification(m)
                    "failed" -> event("⚠️ Render-i dështoi", m.optString("name") + " – " + m.optString("reason"), null)
                }
            }
            "status" -> {
                val rs = m.optJSONArray("renders")
                val e = Deck.prefs(this).edit()
                if (rs != null && rs.length() > 0) {
                    val r = rs.getJSONObject(0)
                    e.putString("r_state", "progress")
                    e.putString("r_name", r.optString("name"))
                    e.putInt("r_pct", if (r.isNull("percent")) -1 else r.optDouble("percent", -1.0).toInt())
                    e.putString("r_eta", r.optString("eta"))
                } else if ((Deck.prefs(this).getString("r_state", "") ?: "") in listOf("started", "progress")) {
                    e.putString("r_state", "")
                }
                e.putString("pc", m.optString("pc", Deck.pcName(this)))
                e.apply()
                notifyLive()
                DeckWidget.refresh(this)
            }
            "pjob" -> {
                val st = m.optString("state")
                Deck.prefs(this).edit()
                    .putString("pj_state", st)
                    .putString("pj_line", m.optString("name") + ": " + m.optString("text"))
                    .apply()
                notifyLive()
                DeckWidget.refresh(this)
                when (st) {
                    "done", "scheduled", "delivering" -> event("🗂 " + m.optString("name"), m.optString("text"), null)
                    "failed" -> event("⚠️ " + m.optString("name"), m.optString("text"), null)
                }
            }
            "links" -> {
                val a = m.optJSONArray("links")
                val sb = StringBuilder()
                if (a != null) for (i in 0 until a.length()) {
                    val l = a.getJSONObject(i)
                    sb.append(l.optString("title")).append(": ").append(l.optString("link")).append("\n")
                }
                event("▶️ Linqet e YouTube-it", sb.toString().trim(), null)
            }
            "wt" -> {
                val st = m.optString("state")
                Deck.prefs(this).edit().putString("wt_line", m.optString("line")).apply()
                DeckWidget.refresh(this)
                if (st == "done") event("📤 U dërgua me WeTransfer ✓", m.optString("line"), null)
                if (st == "failed") event("⚠️ WeTransfer dështoi", m.optString("line"), null)
            }
        }
    }

    private fun notifyLive() {
        nm(this).notify(ID_LIVE, liveNotification(this))
    }

    private fun doneNotification(m: JSONObject) {
        val name = m.optString("name")
        val rule = m.optString("rule")
        if (m.optBoolean("auto")) {
            event("✅ Render-i mbaroi", "$name – po i dërgohet vetë me WeTransfer → $rule", null)
            return
        }
        val action: Notification.Action = if (rule.isNotEmpty()) {
            Notification.Action.Builder(null, "📤 WeTransfer → $rule",
                ActionReceiver.pending(this, ActionReceiver.DELIVER, m.optString("id"), rule)).build()
        } else {
            Notification.Action.Builder(null, "📤 Zgjidh marrësin",
                MainActivity.openFile(this, m.optString("id"))).build()
        }
        event("✅ Render-i mbaroi", name, action)
    }

    private fun event(title: String, text: String, action: Notification.Action?) {
        val b = Notification.Builder(this, CH_EVENTS)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(MainActivity.open(this))
        if (action != null) b.addAction(action)
        nm(this).notify((System.currentTimeMillis() % 100000).toInt() + 10, b.build())
    }

    companion object {
        const val ID_LIVE = 1
        const val CH_LIVE = "live"
        const val CH_EVENTS = "events"

        fun start(c: Context) {
            if (!Deck.paired(c)) return
            val i = Intent(c, LiveService::class.java)
            try { c.startForegroundService(i) } catch (_: Exception) {}
        }

        fun stop(c: Context) {
            c.stopService(Intent(c, LiveService::class.java))
        }

        fun nm(c: Context): NotificationManager =
            c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        fun channels(c: Context) {
            val m = nm(c)
            m.createNotificationChannel(NotificationChannel(CH_LIVE, "Render live", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shiriti i render-it dhe lidhja me PC-në"
                setShowBadge(false)
            })
            m.createNotificationChannel(NotificationChannel(CH_EVENTS, "Render-i mbaroi, dërgimet", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Kur mbaron ose dështon një render, kur dërgohet me WeTransfer"
            })
        }

        /** The quiet, always-there notification: the render progress bar, or "connected". */
        fun liveNotification(c: Context): Notification {
            val p = Deck.prefs(c)
            val st = p.getString("r_state", "") ?: ""
            val online = p.getBoolean("online", false)
            val b = Notification.Builder(c, CH_LIVE)
                .setSmallIcon(R.drawable.ic_stat)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(MainActivity.open(c))
            if (st == "started" || st == "progress") {
                val pct = p.getInt("r_pct", -1)
                val eta = p.getString("r_eta", "") ?: ""
                b.setContentTitle("🎬 " + (p.getString("r_name", "") ?: "") )
                b.setContentText((if (pct >= 0) "$pct%" else "Po renderohet…") + (if (eta.isNotEmpty()) " · edhe $eta" else ""))
                b.setProgress(100, pct.coerceAtLeast(0), pct < 0)
            } else if ((p.getString("pj_state", "") ?: "") in listOf("opening", "text")) {
                b.setContentTitle("🗂 Projekti")
                b.setContentText(p.getString("pj_line", "") ?: "")
                b.setProgress(100, 0, true)
            } else {
                val pc = Deck.pcName(c)
                b.setContentTitle(if (online) "USB Deck · i lidhur" + (if (pc.isNotEmpty()) " me $pc" else "") else "USB Deck · pa lidhje")
                b.setContentText(if (online) "Asnjë render tani" else "Po provoj prapë… (internet / PC i fikur?)")
            }
            return b.build()
        }
    }
}
