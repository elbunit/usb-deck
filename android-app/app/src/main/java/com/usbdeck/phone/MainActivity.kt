package com.usbdeck.phone

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.app.PendingIntent
import android.app.TimePickerDialog
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject

/**
 * Search MediaArchive, browse folders, send with WeTransfer (MediaSender on the PC),
 * see the render, lock the PC. Everything goes through the PC – the phone only asks.
 */
class MainActivity : Activity() {

    private val bg = Color.parseColor("#0F1217")
    private val card = Color.parseColor("#1A1F27")
    private val accent = Color.parseColor("#4F7BFF")
    private val dim = Color.parseColor("#9AA3B2")

    private lateinit var content: LinearLayout
    private lateinit var statusTitle: TextView
    private lateinit var statusLine: TextView
    private lateinit var bar: ProgressBar
    private lateinit var results: LinearLayout
    private var search: EditText? = null

    private val main = Handler(Looper.getMainLooper())
    private val pending = HashMap<String, (JSONObject) -> Unit>()
    private val listener: (JSONObject) -> Unit = { m -> onMessage(m) }
    private var openFileAfter: String = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        LiveService.channels(this)
        build()
        handle(intent)
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handle(intent)
    }

    override fun onResume() {
        super.onResume()
        Deck.addListener(listener)
        if (Deck.paired(this)) {
            LiveService.start(this)          // replies arrive through the service's connection
            request(Deck.cmd("status")) { }
            if (openFileAfter.isNotEmpty()) {
                val id = openFileAfter
                openFileAfter = ""
                showFile(id)
            }
        }
        updateStatus()
    }

    override fun onPause() {
        Deck.removeListener(listener)
        if (!Deck.prefs(this).getBoolean("live", true)) LiveService.stop(this)
        super.onPause()
    }

    private fun handle(i: Intent?) {
        if (i == null) return
        val data = i.data
        if (data != null && data.scheme == "usbdeck") {
            if (Deck.pair(this, data.toString())) {
                toast("✅ U lidhe me " + Deck.pcName(this).ifEmpty { "PC-në" })
                LiveService.start(this)
                build()
            } else {
                toast("⚠ Kodi nuk është i saktë")
            }
        }
        val f = i.getStringExtra("file")
        if (!f.isNullOrEmpty()) {
            openFileAfter = f
            i.removeExtra("file")
        }
    }

    // ------------------------------------------------------------------ UI

    private fun build() {
        val scroll = ScrollView(this)
        scroll.setBackgroundColor(bg)
        scroll.isFillViewport = true
        content = LinearLayout(this)
        content.orientation = LinearLayout.VERTICAL
        content.setPadding(dp(18), dp(22), dp(18), dp(30))
        scroll.addView(content)
        setContentView(scroll)

        content.addView(text("USB Deck", 26f, Color.WHITE, true))
        if (!Deck.paired(this)) {
            buildPairing()
            return
        }

        // status card: the render on the PC
        val st = box()
        statusTitle = text("", 17f, Color.WHITE, true)
        statusLine = text("", 13f, dim, false)
        bar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal)
        bar.max = 100
        st.addView(statusTitle)
        st.addView(statusLine)
        st.addView(bar, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(10)).apply { topMargin = dp(8) })
        val row = LinearLayout(this)
        row.orientation = LinearLayout.HORIZONTAL
        row.addView(button("📤 Dorëzo të fundit", accent) { deliverLast() }, weight(1.4f))
        row.addView(button("🔒 Kyç PC", card) { confirmLock() }, weight(1f).apply { leftMargin = dp(8) })
        row.addView(button("↻", card) { request(Deck.cmd("status")) { } }, weight(0.5f).apply { leftMargin = dp(8) })
        st.addView(row, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(12) })
        content.addView(st, blockParams())

        // search
        content.addView(text("🔍 Kërko në arkiv", 15f, Color.WHITE, true), blockParams())
        val sr = LinearLayout(this)
        sr.orientation = LinearLayout.HORIZONTAL
        val e = EditText(this)
        e.hint = "p.sh. airfryer ultra 30"
        e.setHintTextColor(dim)
        e.setTextColor(Color.WHITE)
        e.inputType = InputType.TYPE_CLASS_TEXT
        e.imeOptions = EditorInfo.IME_ACTION_SEARCH
        e.background = rounded(card)
        e.setPadding(dp(14), dp(12), dp(14), dp(12))
        e.setOnEditorActionListener { _, id, ev ->
            if (id == EditorInfo.IME_ACTION_SEARCH || (ev != null && ev.keyCode == KeyEvent.KEYCODE_ENTER)) { doSearch(); true } else false
        }
        search = e
        sr.addView(e, weight(1f))
        sr.addView(button("Kërko", accent) { doSearch() }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { leftMargin = dp(8) })
        content.addView(sr, blockParams())
        val br = LinearLayout(this)
        br.orientation = LinearLayout.HORIZONTAL
        br.addView(button("📁 Shfleto arkivin", card) { browse("") }, weight(1f))
        br.addView(button("🗂 Projektet", card) { projects() }, weight(1f).apply { leftMargin = dp(8) })
        content.addView(br, blockParams())

        // PC control panel (power, screen, cache, volume, close app)
        content.addView(button("⚙️ Kontrolli i PC-së", card) {
            startActivity(Intent(this, ControlActivity::class.java))
        }, blockParams())

        results = LinearLayout(this)
        results.orientation = LinearLayout.VERTICAL
        content.addView(results, blockParams())

        // settings
        val s = box()
        s.addView(text("Lidhja", 15f, Color.WHITE, true))
        s.addView(text("PC: " + Deck.pcName(this).ifEmpty { "–" } + "\nServeri: " + Deck.server(this), 12f, dim, false))
        val sw = Switch(this)
        sw.text = "Live në sfond (njoftimi dhe widget-i)"
        sw.setTextColor(Color.WHITE)
        sw.isChecked = Deck.prefs(this).getBoolean("live", true)
        sw.setOnCheckedChangeListener { _, on ->
            Deck.prefs(this).edit().putBoolean("live", on).apply()
            if (on) LiveService.start(this) else LiveService.stop(this)
        }
        s.addView(sw, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(8) })
        s.addView(button("🔋 Lejo punën në sfond (bateria)", card) { askBattery() }, blockParams())
        s.addView(button("Shkëput nga PC-ja", card) {
            AlertDialog.Builder(this).setMessage("Ta shkëpus telefonin nga PC-ja?")
                .setPositiveButton("Po") { _, _ -> LiveService.stop(this); Deck.unpair(this); build() }
                .setNegativeButton("Jo", null).show()
        }, blockParams())
        content.addView(s, blockParams())
        updateStatus()
    }

    private fun buildPairing() {
        val b = box()
        b.addView(text("Lidhu me PC-në", 18f, Color.WHITE, true))
        b.addView(text("1. Në PC hap editorin e USB Deck → 📱 Telefoni → ndiz “aplikacionin Android”.\n" +
            "2. Skano kodin QR me kamerën e telefonit – hapet ky aplikacion dhe lidhet vetë.\n\n" +
            "Ose kopjo linkun poshtë kodit dhe ngjite këtu:", 14f, dim, false))
        val e = EditText(this)
        e.hint = "usbdeck://pair?…"
        e.setHintTextColor(dim)
        e.setTextColor(Color.WHITE)
        e.background = rounded(bg)
        e.setPadding(dp(12), dp(12), dp(12), dp(12))
        b.addView(e, blockParams())
        b.addView(button("Lidhu", accent) {
            if (Deck.pair(this, e.text.toString())) { LiveService.start(this); build() } else toast("⚠ Linku nuk është i saktë")
        }, blockParams())
        content.addView(b, blockParams())
    }

    private fun updateStatus() {
        if (!::statusTitle.isInitialized || !Deck.paired(this)) return
        val p = Deck.prefs(this)
        val st = p.getString("r_state", "") ?: ""
        val pct = p.getInt("r_pct", -1)
        val online = p.getBoolean("online", false)
        val name = p.getString("r_name", "") ?: ""
        when (st) {
            "started", "progress" -> {
                statusTitle.text = "🎬 $name"
                val eta = p.getString("r_eta", "") ?: ""
                statusLine.text = (if (pct >= 0) "$pct%" else "Po renderohet…") + (if (eta.isNotEmpty()) " · edhe $eta" else "")
                bar.isIndeterminate = pct < 0
                bar.progress = pct.coerceAtLeast(0)
                bar.visibility = View.VISIBLE
            }
            "done" -> {
                statusTitle.text = "✅ $name"
                val rule = p.getString("last_rule", "") ?: ""
                statusLine.text = if (rule.isNotEmpty()) "Gati – dorëzo me WeTransfer → $rule" else "Render-i mbaroi"
                bar.isIndeterminate = false
                bar.progress = 100
                bar.visibility = View.VISIBLE
            }
            else -> {
                statusTitle.text = if (online) "🖥 " + Deck.pcName(this).ifEmpty { "PC" } + " · i lidhur" else "○ Po lidhem me PC-në…"
                val wt = p.getString("wt_line", "") ?: ""
                statusLine.text = if (st == "failed") "⚠️ Render-i i fundit dështoi: $name" else if (wt.isNotEmpty()) wt else "Asnjë render tani"
                bar.visibility = View.GONE
            }
        }
    }

    // ------------------------------------------------------------------ talking to the PC

    private fun request(cmd: JSONObject, cb: (JSONObject) -> Unit) {
        val rid = Deck.send(this, cmd) { ok -> if (!ok) toast("⚠ Nuk arrita te serveri (internet?)") }
        pending[rid] = cb
        main.postDelayed({
            if (pending.remove(rid) != null && cmd.optString("cmd") != "status") {
                toast("PC-ja nuk u përgjigj – a është ndezur dhe USB Deck hapur?")
            }
        }, 25000)
    }

    private fun onMessage(m: JSONObject) {
        val rid = m.optString("rid")
        if (rid.isNotEmpty()) pending.remove(rid)?.invoke(m)
        when (m.optString("type")) {
            "render", "status", "wt", "pjob" -> updateStatus()
        }
    }

    private fun doSearch() {
        val q = search?.text?.toString()?.trim() ?: ""
        if (q.isEmpty()) return
        results.removeAllViews()
        results.addView(text("⏳ Po kërkoj “$q”…", 14f, dim, false))
        request(Deck.cmd("search").put("q", q).put("n", 20)) { r -> showResults(r) }
    }

    private fun showResults(r: JSONObject) {
        results.removeAllViews()
        val items = r.optJSONArray("items") ?: JSONArray()
        if (items.length() == 0) {
            results.addView(text(if (r.optBoolean("indexing")) "Arkivi po indeksohet në PC – provo pas pak." else "Asgjë nuk u gjet.", 14f, dim, false))
            return
        }
        results.addView(text("${items.length()} më të rejat:", 13f, dim, false))
        for (i in 0 until items.length()) addFileRow(items.getJSONObject(i))
    }

    private fun browse(id: String) {
        results.removeAllViews()
        results.addView(text("⏳ Po hap…", 14f, dim, false))
        val c = Deck.cmd("browse")
        if (id.isNotEmpty()) c.put("id", id)
        request(c) { r -> showBrowse(r) }
    }

    private fun showBrowse(r: JSONObject) {
        results.removeAllViews()
        results.addView(text("📁 " + r.optString("title"), 16f, Color.WHITE, true))
        if (r.has("error")) results.addView(text("⚠ " + r.optString("error"), 13f, dim, false))
        if (r.has("up") && !r.isNull("up") && r.optString("path").isNotEmpty()) {
            results.addView(row("⬆️ Lart", "") { browse(r.optString("up")) }, rowParams())
        }
        val fl = r.optJSONArray("files") ?: JSONArray()
        var withRule = 0
        for (i in 0 until fl.length()) if (fl.getJSONObject(i).optString("rule").isNotEmpty()) withRule++
        if (withRule > 0 && r.optString("id").isNotEmpty()) {
            results.addView(button("📤 Dërgo të gjitha ($withRule) sipas rregullave", accent) { sendFolder(r.optString("id")) }, rowParams())
        }
        val dirs = r.optJSONArray("dirs") ?: JSONArray()
        for (i in 0 until dirs.length()) {
            val d = dirs.getJSONObject(i)
            results.addView(row("📁 " + d.optString("name"), "") { browse(d.optString("id")) }, rowParams())
        }
        val files = r.optJSONArray("files") ?: JSONArray()
        for (i in 0 until files.length()) addFileRow(files.getJSONObject(i))
        if (dirs.length() == 0 && files.length() == 0 && r.optString("path").isEmpty()) {
            results.addView(text("Arkivi s'është vendosur ende në PC (editori → 📱 Telefoni → Arkivi).", 13f, dim, false))
        }
    }

    private fun sendFolder(id: String) {
        request(Deck.cmd("folder_plan").put("id", id)) { r ->
            if (r.optString("type") == "error") { toast(r.optString("text")); return@request }
            val items = r.optJSONArray("items") ?: JSONArray()
            val sb = StringBuilder()
            for (i in 0 until items.length()) {
                val x = items.getJSONObject(i)
                sb.append("🎬 ").append(x.optString("name")).append(" → ").append(x.optString("rule")).append("\n")
            }
            val skip = join(r.optJSONArray("skip"))
            if (skip.isNotEmpty()) sb.append("\n⏭ Pa rregull: ").append(skip)
            AlertDialog.Builder(this)
                .setTitle("Dërgo ${items.length()} skedarë me WeTransfer?")
                .setMessage(sb.toString())
                .setPositiveButton("Po, dërgoji") { _, _ ->
                    request(Deck.cmd("send_folder").put("id", id)) { x -> toast(x.optString("text")) }
                }
                .setNegativeButton("Jo", null)
                .show()
        }
    }

    private fun addFileRow(f: JSONObject) {
        val rule = f.optString("rule")
        val sub = f.optString("folder") + " · " + f.optString("size") + " · " + f.optString("date") +
            (if (rule.isNotEmpty()) "  → $rule" else "")
        results.addView(row("🎬 " + f.optString("name"), sub) { showFile(f.optString("id")) }, rowParams())
    }

    private fun showFile(id: String) {
        if (id.isEmpty()) { toast("Asnjë render i fundit"); return }
        request(Deck.cmd("file").put("id", id)) { r ->
            if (r.optString("type") == "error") { toast(r.optString("text")); return@request }
            if (!r.optBoolean("available")) { toast("MediaSender nuk u gjet në PC"); return@request }
            val labels = ArrayList<String>()
            val actions = ArrayList<() -> Unit>()
            val name = r.optString("name")
            val rule = r.optString("rule")
            if (rule.isNotEmpty()) {
                val emails = join(r.optJSONArray("rule_emails"))
                labels.add("📤 WeTransfer → $rule")
                actions.add { confirmSend(name, "$rule ($emails)", Deck.cmd("send").put("ids", JSONArray().put(id)).put("mode", "rules")) }
            }
            val sc = r.optJSONArray("shortcuts") ?: JSONArray()
            for (i in 0 until sc.length()) {
                val s = sc.getJSONObject(i)
                val n = s.optString("name")
                labels.add("👤 $n")
                actions.add { confirmSend(name, n + " (" + join(s.optJSONArray("emails")) + ")",
                    Deck.cmd("send").put("ids", JSONArray().put(id)).put("mode", "shortcut").put("shortcut", n)) }
            }
            if (labels.isEmpty()) { toast("S'ka rregull as kontakte te MediaSender"); return@request }
            AlertDialog.Builder(this)
                .setTitle(name)
                .setItems(labels.toTypedArray()) { _, which -> actions[which]() }
                .setNegativeButton("Anulo", null)
                .show()
        }
    }

    private fun confirmSend(name: String, to: String, cmd: JSONObject) {
        AlertDialog.Builder(this)
            .setTitle("Ta dërgoj me WeTransfer?")
            .setMessage("$name\n→ $to")
            .setPositiveButton("Po, dërgo") { _, _ -> request(cmd) { r -> toast(r.optString("text")) } }
            .setNegativeButton("Jo", null)
            .show()
    }

    // ------------------------------------------------------------------ saved projects (numbers -> versions)

    private fun projects() {
        results.removeAllViews()
        results.addView(text("⏳ Po marr projektet…", 14f, dim, false))
        request(Deck.cmd("projects")) { r -> showProjects(r) }
    }

    private fun showProjects(r: JSONObject) {
        results.removeAllViews()
        results.addView(text("🗂 Projektet", 16f, Color.WHITE, true))
        val st = r.optJSONObject("status")
        if (r.optBoolean("busy") && st != null) {
            results.addView(row("⏳ " + st.optString("name"), st.optString("text") + "\nPrek për ta ndaluar") {
                AlertDialog.Builder(this).setMessage("Ta ndaloj projektin që po renderohet?")
                    .setPositiveButton("Ndalo") { _, _ -> request(Deck.cmd("pjob_stop")) { x -> toast(x.optString("text")) } }
                    .setNegativeButton("Jo", null).show()
            }, rowParams())
        }
        val items = r.optJSONArray("items") ?: JSONArray()
        if (items.length() == 0) {
            results.addView(text("Asnjë projekt i ruajtur – shtoji te editori në PC (🗂 Projektet).", 13f, dim, false))
        }
        val shortcuts = ArrayList<String>()
        val sc = r.optJSONArray("shortcuts") ?: JSONArray()
        for (i in 0 until sc.length()) shortcuts.add(sc.getJSONObject(i).optString("name"))
        for (i in 0 until items.length()) {
            val p = items.getJSONObject(i)
            val nums = p.optJSONArray("numbers") ?: JSONArray()
            results.addView(row("🎬 " + p.optString("name"), "${nums.length()} numra · " + join(nums)) {
                editNumbers(p, shortcuts)
            }, rowParams())
        }
        val sch = r.optJSONArray("scheduled") ?: JSONArray()
        for (i in 0 until sch.length()) {
            val e = sch.getJSONObject(i)
            results.addView(text("🕒 " + e.optString("label") + " – " + e.optString("mode") + " " + e.optString("at"), 12f, dim, false))
        }
    }

    private fun editNumbers(p: JSONObject, shortcuts: List<String>) {
        val e = EditText(this)
        e.setText(join(p.optJSONArray("numbers")).replace(", ", "\n"))
        e.setTextColor(Color.WHITE)
        e.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
        e.minLines = 3
        val sufs = join(p.optJSONArray("suffixes"))
        AlertDialog.Builder(this)
            .setTitle(p.optString("name") + " – numrat")
            .setMessage("Një numër për rresht (radha e stacioneve: $sufs). Ndryshimet ruhen.")
            .setView(e)
            .setPositiveButton("Vazhdo") { _, _ ->
                val nums = e.text.toString().split("\n").map { it.trim() }.filter { it.isNotEmpty() }
                if (nums.isEmpty()) toast("Shkruaj të paktën një numër") else chooseDelivery(p, nums, shortcuts)
            }
            .setNegativeButton("Anulo", null)
            .show()
    }

    private fun chooseDelivery(p: JSONObject, nums: List<String>, shortcuts: List<String>) {
        val labels = ArrayList<String>()
        val modes = ArrayList<Pair<String, String>>()
        labels.add("📤 WeTransfer sipas rregullave"); modes.add(Pair("rules", ""))
        for (n in shortcuts) { labels.add("👤 WeTransfer → $n"); modes.add(Pair("shortcut", n)) }
        labels.add("▶️ YouTube (linqet vijnë këtu)"); modes.add(Pair("youtube", ""))
        labels.add("🎬 Vetëm render"); modes.add(Pair("none", ""))
        AlertDialog.Builder(this)
            .setTitle("${nums.size} versione – pastaj?")
            .setItems(labels.toTypedArray()) { _, w ->
                val (mode, shortcut) = modes[w]
                if (mode == "none") startProject(p, nums, mode, shortcut, "") else chooseTime(p, nums, mode, shortcut)
            }
            .setNegativeButton("Anulo", null)
            .show()
    }

    private fun chooseTime(p: JSONObject, nums: List<String>, mode: String, shortcut: String) {
        val labels = arrayOf("Menjëherë sa të jenë gati", "Pas 1 ore", "Sot 18:00", "Nesër 08:00", "Zgjidh orën…")
        val values = arrayOf("", "+60", "18:00", "neser 08:00", "pick")
        AlertDialog.Builder(this)
            .setTitle("Kur ta dërgoj?")
            .setItems(labels) { _, w ->
                if (values[w] == "pick") {
                    val now = java.util.Calendar.getInstance()
                    TimePickerDialog(this, { _, h, m ->
                        startProject(p, nums, mode, shortcut, String.format("%02d:%02d", h, m))
                    }, now.get(java.util.Calendar.HOUR_OF_DAY), now.get(java.util.Calendar.MINUTE), true).show()
                } else {
                    startProject(p, nums, mode, shortcut, values[w])
                }
            }
            .setNegativeButton("Anulo", null)
            .show()
    }

    private fun startProject(p: JSONObject, nums: List<String>, mode: String, shortcut: String, at: String) {
        val arr = JSONArray()
        for (n in nums) arr.put(n)
        val c = Deck.cmd("pjob").put("pid", p.optString("id")).put("numbers", arr)
            .put("mode", mode).put("shortcut", shortcut).put("at", at)
        request(c) { r -> toast(r.optString("text")); projects() }
    }

    private fun deliverLast() {
        val p = Deck.prefs(this)
        val id = p.getString("last_id", "") ?: ""
        if (id.isEmpty()) { toast("Ende asnjë render i mbaruar"); return }
        showFile(id)
    }

    private fun confirmLock() {
        AlertDialog.Builder(this).setMessage("Ta kyç PC-në?")
            .setPositiveButton("Kyçe") { _, _ -> request(Deck.cmd("lock")) { r -> toast(r.optString("text")) } }
            .setNegativeButton("Jo", null).show()
    }

    private fun askBattery() {
        try {
            startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
        } catch (e: Exception) {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    // ------------------------------------------------------------------ small view helpers

    private fun join(a: JSONArray?): String {
        if (a == null) return ""
        val out = ArrayList<String>()
        for (i in 0 until a.length()) out.add(a.optString(i))
        return out.joinToString(", ")
    }

    private fun toast(s: String) = Toast.makeText(this, s, Toast.LENGTH_LONG).show()

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun rounded(color: Int): GradientDrawable =
        GradientDrawable().apply { setColor(color); cornerRadius = dp(14).toFloat() }

    private fun text(s: String, size: Float, color: Int, bold: Boolean): TextView {
        val t = TextView(this)
        t.text = s
        t.textSize = size
        t.setTextColor(color)
        if (bold) t.setTypeface(t.typeface, Typeface.BOLD)
        return t
    }

    private fun button(label: String, color: Int, onClick: () -> Unit): Button {
        val b = Button(this)
        b.text = label
        b.isAllCaps = false
        b.setTextColor(Color.WHITE)
        b.background = rounded(color)
        b.setPadding(dp(14), dp(10), dp(14), dp(10))
        b.setOnClickListener { onClick() }
        return b
    }

    private fun row(title: String, sub: String, onClick: () -> Unit): LinearLayout {
        val r = LinearLayout(this)
        r.orientation = LinearLayout.VERTICAL
        r.background = rounded(card)
        r.setPadding(dp(14), dp(12), dp(14), dp(12))
        val t = text(title, 15f, Color.WHITE, true)
        t.maxLines = 2
        r.addView(t)
        if (sub.isNotEmpty()) r.addView(text(sub, 12f, dim, false))
        r.isClickable = true
        r.setOnClickListener { onClick() }
        return r
    }

    private fun box(): LinearLayout {
        val b = LinearLayout(this)
        b.orientation = LinearLayout.VERTICAL
        b.background = rounded(card)
        b.setPadding(dp(16), dp(14), dp(16), dp(14))
        b.gravity = Gravity.START
        return b
    }

    private fun weight(w: Float) = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, w)

    private fun blockParams() = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(12) }

    private fun rowParams() = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT,
        LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(6) }

    companion object {
        fun open(c: Context): PendingIntent =
            PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        fun openFile(c: Context, id: String): PendingIntent =
            PendingIntent.getActivity(c, 1 + id.hashCode(), Intent(c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra("file", id),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}
