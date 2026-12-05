package io.github.phamkienn.pomo

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PomoNotifier.ensureChannels(this)
        BlockerChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // How the screen is turned, for the tomato pile's gravity.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pomo/screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "rotation") {
                    result.success(screenRotation())
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pomo/notify")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "requestPermission" -> {
                            requestNotificationPermission()
                            result.success(null)
                        }
                        "schedule" -> {
                            val endMs = call.argument<Number>("endMs")?.toLong()
                            if (endMs == null) {
                                result.error("bad_args", "endMs is missing", null)
                            } else {
                                val pauseUntilMs = call.argument<Number>("pauseUntilMs")?.toLong()
                                PomoNotifier.schedule(
                                    this,
                                    endMs = endMs,
                                    runningTitle = call.argument<String>("runningTitle") ?: "",
                                    runningText = call.argument<String>("runningText") ?: "",
                                    doneTitle = call.argument<String>("doneTitle") ?: "",
                                    doneBody = call.argument<String>("doneBody") ?: "",
                                    pause = pauseUntilMs?.let {
                                        PomoNotifier.Pause(
                                            untilMs = it,
                                            title = call.argument<String>("pauseTitle") ?: "",
                                            body = call.argument<String>("pauseBody") ?: "",
                                            runningTitle = call.argument<String>("resumedTitle") ?: "",
                                            runningText = call.argument<String>("resumedText") ?: "",
                                        )
                                    },
                                )
                                result.success(null)
                            }
                        }
                        "cancel" -> {
                            PomoNotifier.cancel(this)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: RuntimeException) {
                    result.error("notify_failed", e.message, null)
                }
            }
    }

    /** Surface.ROTATION_0 … ROTATION_270 as 0 … 3. */
    private fun screenRotation(): Int {
        val display = if (Build.VERSION.SDK_INT >= 30) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        }
        return display?.rotation ?: 0
    }

    /** Android 13+ asks the user once; older versions allow by default. */
    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < 33) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(permission), 1)
        }
    }
}
