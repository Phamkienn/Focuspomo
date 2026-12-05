package io.github.phamkienn.pomo

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent

/**
 * The App Blocker on Samsung. It only hears which app comes to the front
 * (window state changes, see res/xml/pomo_blocker.xml): it cannot read what
 * is on screen, type or tap. When an app on the block list comes up during a
 * focus, Pomo's block screen covers it.
 */
class PomoBlockerService : AccessibilityService() {
    companion object {
        /** Connected and listening (the switch in Accessibility is on). */
        @Volatile
        var connected = false
            private set
    }

    private var lastPackage: String? = null
    private var lastShownAt = 0L

    override fun onServiceConnected() {
        connected = true
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        if (pkg == packageName) return
        val session = BlockerStore.active(this) ?: return
        if (pkg !in session.ids) return
        // Calls, messages, the home screen and the keyboard: never.
        if (AlwaysAllowed.contains(this, pkg)) return
        // An app opening often sends a few events in a row: one block screen.
        val now = SystemClock.elapsedRealtime()
        if (pkg == lastPackage && now - lastShownAt < 800) return
        lastPackage = pkg
        lastShownAt = now
        BlockActivity.show(this, pkg, session)
    }

    override fun onInterrupt() {}

    override fun onUnbind(intent: Intent?): Boolean {
        connected = false
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        connected = false
        super.onDestroy()
    }
}
