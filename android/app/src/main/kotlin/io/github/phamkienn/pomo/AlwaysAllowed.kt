package io.github.phamkienn.pomo

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.provider.Telephony
import android.telecom.TelecomManager

/**
 * Apps that are never blocked, whatever the block list says: calls (and
 * emergency calls), messages, the home screen, the keyboard, Settings, the
 * system's own screens, maps and authenticator apps, and Pomo itself.
 * The picker greys these out; the blocker checks again before covering
 * anything, so a stale list can never cover a call or the home screen.
 */
object AlwaysAllowed {
    private val fixed = setOf(
        "android",
        "com.android.systemui",
        "com.android.settings",
        "com.android.phone",
        "com.android.server.telecom",
        "com.android.incallui",
        "com.android.emergency",
        "com.android.dialer",
        "com.google.android.dialer",
        "com.google.android.apps.messaging",
        "com.android.permissioncontroller",
        "com.google.android.permissioncontroller",
        "com.android.packageinstaller",
        "com.google.android.packageinstaller",
        "com.samsung.android.incallui",
        "com.samsung.android.dialer",
        "com.samsung.android.messaging",
        "com.samsung.android.emergency",
        "com.sec.android.app.launcher",
        "com.google.android.apps.maps",
        "com.google.android.apps.authenticator2",
        "com.azure.authenticator",
    )

    /** Recomputed now and then: the default apps can change. */
    @Volatile
    private var cached: Set<String>? = null

    @Volatile
    private var cachedAt = 0L

    fun contains(context: Context, pkg: String): Boolean {
        if (pkg == context.packageName || pkg in fixed) return true
        return pkg in defaults(context)
    }

    fun all(context: Context): Set<String> = fixed + defaults(context) + context.packageName

    /** The user's default dialer, SMS app, home screen and keyboard. */
    private fun defaults(context: Context): Set<String> {
        val now = System.currentTimeMillis()
        cached?.let { if (now - cachedAt < 60_000) return it }
        val set = HashSet<String>()
        try {
            if (Build.VERSION.SDK_INT >= 23) {
                context.getSystemService(TelecomManager::class.java)
                    ?.defaultDialerPackage?.let { set.add(it) }
            }
            Telephony.Sms.getDefaultSmsPackage(context)?.let { set.add(it) }
            val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
            @Suppress("DEPRECATION")
            context.packageManager.resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)
                ?.activityInfo?.packageName?.let { set.add(it) }
            Settings.Secure.getString(context.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
                ?.substringBefore('/')?.let { set.add(it) }
        } catch (e: RuntimeException) {
            // Keep what was found; the fixed list still applies.
        }
        cached = set
        cachedAt = now
        return set
    }
}
