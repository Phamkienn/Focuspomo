package io.github.phamkienn.pomo

import android.content.Context

/**
 * What to block now, as handed over by the app (see lib/services/app_blocker.dart).
 * Kept in the app's private storage so blocking goes on when the app is closed,
 * and stops by itself at [Session.untilMs]. Holds only package names and the
 * task's title; nothing leaves the device.
 */
object BlockerStore {
    private const val FILE = "pomo_blocker"
    private const val UNTIL = "untilMs"
    private const val ENDS_AT = "endsAtMs"
    private const val TITLE = "title"
    private const val PAUSED = "paused"
    private const val IDS = "ids"

    data class Session(
        val untilMs: Long,
        /** The countdown on the block screen; null while paused. */
        val endsAtMs: Long?,
        val title: String,
        val paused: Boolean,
        val ids: Set<String>,
    )

    fun save(context: Context, session: Session) {
        val allowed = AlwaysAllowed.all(context)
        prefs(context).edit()
            .putLong(UNTIL, session.untilMs)
            .putLong(ENDS_AT, session.endsAtMs ?: -1L)
            .putString(TITLE, session.title)
            .putBoolean(PAUSED, session.paused)
            .putStringSet(IDS, session.ids.filterNot { it in allowed }.toSet())
            .apply()
    }

    fun clear(context: Context) {
        prefs(context).edit().clear().apply()
    }

    /** The session blocking now, or null. */
    fun active(context: Context, nowMs: Long = System.currentTimeMillis()): Session? {
        val p = prefs(context)
        val until = p.getLong(UNTIL, 0L)
        if (until <= nowMs) {
            // Over: forget which apps were blocked and the task's name.
            if (p.contains(UNTIL)) clear(context)
            return null
        }
        val endsAt = p.getLong(ENDS_AT, -1L)
        return Session(
            untilMs = until,
            endsAtMs = if (endsAt > 0) endsAt else null,
            title = p.getString(TITLE, null) ?: "",
            paused = p.getBoolean(PAUSED, false),
            ids = p.getStringSet(IDS, null)?.toSet() ?: emptySet(),
        )
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
}
