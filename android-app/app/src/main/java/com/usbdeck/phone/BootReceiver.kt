package com.usbdeck.phone

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** After the phone restarts: start listening again (if "Live" is on). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED && Deck.prefs(context).getBoolean("live", true)) {
            LiveService.start(context)
        }
    }
}
