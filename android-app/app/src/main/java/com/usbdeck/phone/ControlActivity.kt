package com.usbdeck.phone

import android.app.Activity
import android.app.AlertDialog
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import org.json.JSONObject

/** PC control panel: power, screen, cache, volume, load, close app. Each button just sends a
 *  command to the PC over the same relay; the PC runs it and replies with a short status line. */
class ControlActivity : Activity() {

    private val bg = Color.parseColor("#0F1217")
    private val card = Color.parseColor("#1A1F27")
    private val accent = Color.parseColor("#4F7BFF")
    private val danger = Color.parseColor("#C0392B")
    private val dim = Color.parseColor("#9AA3B2")
    private val main = Handler(Looper.getMainLooper())
    private lateinit var out: TextView

    private val listener: (JSONObject) -> Unit = { m ->
        val t = m.optString("type")
        if (t == "info" || t == "error") main.post {
            out.text = m.optString("text").ifEmpty { if (t == "error") "Gabim" else "U krye" }
        }
    }

    override fun onCreate(s: Bundle?) {
        super.onCreate(s)
        val scroll = ScrollView(this); scroll.setBackgroundColor(bg)
        val c = LinearLayout(this); c.orientation = LinearLayout.VERTICAL
        c.setPadding(dp(16), dp(20), dp(16), dp(20))
        scroll.addView(c)

        c.addView(text("Kontrolli i PC-së", 24f, Color.WHITE, true))
        out = text("Gati.", 13f, dim, false); c.addView(out, gap())

        c.addView(section("Energji"))
        c.addView(twoRow(
            button("🔒 Kyç", card) { send(cmd("lock")) },
            button("🖵 Fik ekranin", card) { send(cmd("monitors_off")) }))
        c.addView(twoRow(
            button("😴 Sleep", card) { send(power("sleep")) },
            button("⏻ Shutdown", danger) { confirm("Të fik PC-në?") { send(power("shutdown")) } }))
        c.addView(button("🔄 Restart", danger) {
            confirm("Të rinis PC-në? Pas restartit s'e kontrollon dot derisa të kyçesh fizikisht.") { send(power("restart")) }
        }, gap())

        c.addView(section("Zëri"))
        c.addView(threeRow(
            button("🔉 −", card) { send(audio("down")) },
            button("🔇", card) { send(audio("mute")) },
            button("🔊 +", card) { send(audio("up")) }))

        c.addView(section("Mirëmbajtje"))
        c.addView(button("🧹 Pastro media cache", card) { send(cmd("clear_cache")) }, gap())
        c.addView(button("📊 Çfarë e ngarkon PC-në", card) { send(cmd("pc_load")) }, gap())
        c.addView(button("✖ Mbyll një program…", card) { askClose() }, gap())

        setContentView(scroll)
    }

    override fun onResume() { super.onResume(); Deck.addListener(listener) }
    override fun onPause() { super.onPause(); Deck.removeListener(listener) }

    // ---- commands ----
    private fun cmd(n: String) = Deck.cmd(n)
    private fun power(a: String) = Deck.cmd("power").put("action", a)
    private fun audio(a: String) = Deck.cmd("audio").put("action", a)

    private fun send(j: JSONObject) {
        if (!Deck.paired(this)) { toast("Lidhu me PC-në së pari"); return }
        out.text = "Po dërgoj…"
        Deck.send(this, j)
    }

    private fun askClose() {
        val e = EditText(this); e.hint = "p.sh. premiere, chrome"; e.setTextColor(Color.WHITE)
        AlertDialog.Builder(this).setTitle("Mbyll program").setView(e)
            .setPositiveButton("Mbyll") { _, _ ->
                val q = e.text.toString().trim()
                if (q.isNotEmpty()) confirm("Të mbyll \"$q\"? (ruaj punën para)") {
                    send(Deck.cmd("close_app").put("q", q))
                }
            }.setNegativeButton("Anulo", null).show()
    }

    private fun confirm(msg: String, ok: () -> Unit) {
        AlertDialog.Builder(this).setMessage(msg)
            .setPositiveButton("Po") { _, _ -> ok() }
            .setNegativeButton("Jo", null).show()
    }

    // ---- tiny UI helpers (self-contained) ----
    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()
    private fun toast(s: String) = Toast.makeText(this, s, Toast.LENGTH_SHORT).show()

    private fun text(s: String, size: Float, color: Int, bold: Boolean): TextView {
        val t = TextView(this); t.text = s; t.textSize = size; t.setTextColor(color)
        if (bold) t.setTypeface(t.typeface, Typeface.BOLD); return t
    }

    private fun section(title: String): TextView =
        text(title, 15f, Color.WHITE, true).apply { setPadding(0, dp(18), 0, dp(8)) }

    private fun button(label: String, color: Int, onClick: () -> Unit): Button {
        val b = Button(this); b.text = label; b.isAllCaps = false
        b.setTextColor(Color.WHITE); b.textSize = 15f
        val bgd = GradientDrawable(); bgd.cornerRadius = dp(14).toFloat(); bgd.setColor(color)
        b.background = bgd; b.setPadding(dp(12), dp(14), dp(12), dp(14))
        b.setOnClickListener { onClick() }
        return b
    }

    private fun gap() = LinearLayout.LayoutParams(
        LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
    ).apply { topMargin = dp(8) }

    private fun twoRow(a: View, b: View): LinearLayout {
        val r = LinearLayout(this); r.orientation = LinearLayout.HORIZONTAL
        r.layoutParams = gap()
        r.addView(a, lp(1f)); r.addView(b, lp(1f).apply { leftMargin = dp(8) }); return r
    }

    private fun threeRow(a: View, b: View, c: View): LinearLayout {
        val r = LinearLayout(this); r.orientation = LinearLayout.HORIZONTAL
        r.layoutParams = gap()
        r.addView(a, lp(1f)); r.addView(b, lp(1f).apply { leftMargin = dp(8) })
        r.addView(c, lp(1f).apply { leftMargin = dp(8) }); return r
    }

    private fun lp(w: Float) = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, w)
}
