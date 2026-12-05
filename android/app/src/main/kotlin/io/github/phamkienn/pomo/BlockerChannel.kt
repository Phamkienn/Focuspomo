package io.github.phamkienn.pomo

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/** The "pomo/blocker" channel (see lib/services/app_blocker.dart). */
class BlockerChannel(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        /** One background thread for the whole app, not one per screen. */
        private val worker = Executors.newSingleThreadExecutor()
    }

    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, "pomo/blocker").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(
                        mapOf(
                            "allowed" to serviceEnabled(),
                            "running" to PomoBlockerService.connected,
                            "restricted" to (Build.VERSION.SDK_INT >= 33),
                        ),
                    )
                    "apps" -> worker.execute {
                        val apps = try {
                            launcherApps()
                        } catch (e: RuntimeException) {
                            emptyList()
                        }
                        main.post { result.success(apps) }
                    }
                    "apply" -> {
                        val until = call.argument<Number>("untilMs")?.toLong()
                        if (until == null) {
                            result.error("bad_args", "untilMs is missing", null)
                        } else {
                            BlockerStore.save(
                                activity,
                                BlockerStore.Session(
                                    untilMs = until,
                                    endsAtMs = call.argument<Number>("endsAtMs")?.toLong(),
                                    title = call.argument<String>("title") ?: "",
                                    paused = call.argument<Boolean>("paused") ?: false,
                                    ids = call.argument<List<String>>("ids")?.toSet() ?: emptySet(),
                                ),
                            )
                            result.success(null)
                        }
                    }
                    "clear" -> {
                        BlockerStore.clear(activity)
                        result.success(null)
                    }
                    "openAccessibility" -> {
                        open(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.success(null)
                    }
                    "openAppInfo" -> {
                        open(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", activity.packageName, null),
                            ),
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: RuntimeException) {
                result.error("blocker_failed", e.message, null)
            }
        }
    }

    private fun open(intent: Intent) {
        activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    /** The user switched on Pomo in Settings → Accessibility. */
    private fun serviceEnabled(): Boolean {
        val mine = ComponentName(activity, PomoBlockerService::class.java)
        val manager = activity.getSystemService(AccessibilityManager::class.java)
        return manager
            ?.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            ?.any {
                val info = it.resolveInfo?.serviceInfo
                info != null && info.packageName == mine.packageName && info.name == mine.className
            } ?: false
    }

    /** Apps on the home screen, with a small icon each. */
    private fun launcherApps(): List<Map<String, Any?>> {
        val pm = activity.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val found = if (Build.VERSION.SDK_INT >= 33) {
            pm.queryIntentActivities(launcher, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(launcher, 0)
        }
        val allowed = AlwaysAllowed.all(activity)
        val seen = HashSet<String>()
        val apps = ArrayList<Map<String, Any?>>()
        for (info in found) {
            val pkg = info.activityInfo?.packageName ?: continue
            if (!seen.add(pkg) || pkg == activity.packageName) continue
            apps.add(
                mapOf(
                    "id" to pkg,
                    "label" to info.loadLabel(pm).toString(),
                    "icon" to iconPng(info.loadIcon(pm)),
                    "allowed" to (pkg in allowed),
                ),
            )
        }
        return apps
    }

    private fun iconPng(drawable: android.graphics.drawable.Drawable): ByteArray? = try {
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        bitmap.recycle()
        out.toByteArray()
    } catch (e: RuntimeException) {
        null
    }
}
