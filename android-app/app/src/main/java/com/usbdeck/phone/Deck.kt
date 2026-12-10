package com.usbdeck.phone

import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Handler
import android.os.Looper
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.CopyOnWriteArrayList

/**
 * Shared bits: the pairing (server + key from the QR code), sending commands to the PC and
 * passing the PC's replies to whoever listens (the screen, the widget, the notification).
 *
 * The PC and the phone never talk directly: both use ntfy (https://ntfy.sh) topics whose names
 * contain a long secret key. Phone -> PC: topic "usbdeck-KEY-ph", PC -> phone: "usbdeck-KEY-pc".
 */
object Deck {
    private const val PREFS = "usbdeck"
    private val main = Handler(Looper.getMainLooper())
    private val listeners = CopyOnWriteArrayList<(JSONObject) -> Unit>()

    fun prefs(c: Context): SharedPreferences = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun server(c: Context): String = (prefs(c).getString("server", "") ?: "").trimEnd('/')
    fun key(c: Context): String = prefs(c).getString("key", "") ?: ""
    fun pcName(c: Context): String = prefs(c).getString("pc", "") ?: ""
    fun paired(c: Context): Boolean = server(c).isNotEmpty() && key(c).isNotEmpty()
    fun topic(c: Context, side: String): String = "usbdeck-" + key(c) + "-" + side

    /** usbdeck://pair?s=https://ntfy.sh&k=abc…&n=PC-NAME  (from the QR code in the editor) */
    fun pair(c: Context, link: String): Boolean {
        val u = try { Uri.parse(link.trim()) } catch (e: Exception) { return false }
        if (u.scheme != "usbdeck") return false
        val s = u.getQueryParameter("s") ?: return false
        val k = u.getQueryParameter("k") ?: return false
        if (!s.startsWith("https://") || k.length < 12) return false
        prefs(c).edit()
            .putString("server", s)
            .putString("key", k)
            .putString("pc", u.getQueryParameter("n") ?: "")
            .putString("since", "")
            .apply()
        return true
    }

    fun unpair(c: Context) {
        prefs(c).edit().remove("server").remove("key").remove("pc").apply()
    }

    fun addListener(l: (JSONObject) -> Unit) { listeners.add(l) }
    fun removeListener(l: (JSONObject) -> Unit) { listeners.remove(l) }

    fun dispatch(msg: JSONObject) {
        main.post { for (l in listeners) try { l(msg) } catch (_: Exception) {} }
    }

    private fun newRid(): String = java.lang.Long.toHexString(System.nanoTime() xor (Math.random() * 1e12).toLong())

    /** Sends a command to the PC in the background; returns its request id (the reply carries it). */
    fun send(c: Context, cmd: JSONObject, done: ((Boolean) -> Unit)? = null): String {
        val rid = newRid()
        cmd.put("rid", rid)
        val app = c.applicationContext
        Thread {
            val ok = post(app, cmd)
            if (done != null) main.post { done(ok) }
        }.start()
        return rid
    }

    /** Blocking – only from a background thread. */
    fun post(c: Context, cmd: JSONObject): Boolean {
        if (!paired(c)) return false
        if (!cmd.has("rid")) cmd.put("rid", newRid())
        return try {
            val con = URL(server(c) + "/" + topic(c, "ph")).openConnection() as HttpURLConnection
            con.requestMethod = "POST"
            con.connectTimeout = 15000
            con.readTimeout = 15000
            con.doOutput = true
            con.setRequestProperty("Content-Type", "text/plain; charset=utf-8")
            con.outputStream.use { it.write(cmd.toString().toByteArray(Charsets.UTF_8)) }
            val code = con.responseCode
            con.disconnect()
            code in 200..299
        } catch (e: Exception) {
            false
        }
    }

    fun cmd(name: String): JSONObject = JSONObject().put("cmd", name)

    // ---- the last known state (for the widget, which has no memory of its own) ----

    fun saveRender(c: Context, m: JSONObject) {
        val e = prefs(c).edit()
        val st = m.optString("state")
        e.putString("r_state", st)
        e.putString("r_name", m.optString("name"))
        e.putInt("r_pct", if (m.isNull("percent")) -1 else m.optDouble("percent", -1.0).toInt())
        e.putString("r_eta", m.optString("eta"))
        if (st == "done") {
            e.putString("last_id", m.optString("id"))
            e.putString("last_name", m.optString("name"))
            e.putString("last_rule", if (m.optBoolean("auto")) "" else m.optString("rule"))
        }
        e.putLong("r_at", System.currentTimeMillis())
        e.apply()
    }
}
