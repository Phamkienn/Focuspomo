package io.github.phamkienn.pomo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Fired by the exact alarm at the end of a focus cycle or break. */
class TimerDoneReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        PomoNotifier.ensureChannels(context)
        PomoNotifier.showDone(
            context,
            title = intent.getStringExtra(PomoNotifier.EXTRA_TITLE) ?: "Pomo",
            body = intent.getStringExtra(PomoNotifier.EXTRA_BODY) ?: "",
        )
    }
}
