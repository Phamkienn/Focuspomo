package io.github.phamkienn.pomo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Fired by the exact alarms: the end of a focus cycle or break, or of a pause. */
class TimerDoneReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        PomoNotifier.ensureChannels(context)
        if (intent.getStringExtra(PomoNotifier.EXTRA_KIND) == PomoNotifier.KIND_PAUSE) {
            PomoNotifier.showPauseOver(
                context,
                title = intent.getStringExtra(PomoNotifier.EXTRA_TITLE) ?: "Pomo",
                body = intent.getStringExtra(PomoNotifier.EXTRA_BODY) ?: "",
                endMs = intent.getLongExtra(PomoNotifier.EXTRA_END, 0L),
                runningTitle = intent.getStringExtra(PomoNotifier.EXTRA_RUNNING_TITLE) ?: "Pomo",
                runningText = intent.getStringExtra(PomoNotifier.EXTRA_RUNNING_TEXT) ?: "",
            )
            return
        }
        PomoNotifier.showDone(
            context,
            title = intent.getStringExtra(PomoNotifier.EXTRA_TITLE) ?: "Pomo",
            body = intent.getStringExtra(PomoNotifier.EXTRA_BODY) ?: "",
        )
    }
}
