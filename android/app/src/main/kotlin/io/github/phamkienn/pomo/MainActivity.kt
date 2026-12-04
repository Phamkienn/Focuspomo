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
                                PomoNotifier.schedule(
                                    this,
                                    endMs = endMs,
                                    runningTitle = call.argument<String>("runningTitle") ?: "",
                                    runningText = call.argument<String>("runningText") ?: "",
                                    doneTitle = call.argument<String>("doneTitle") ?: "",
                                    doneBody = call.argument<String>("doneBody") ?: "",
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

    /** Android 13+ asks the user once; older versions allow by default. */
    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < 33) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(permission), 1)
        }
    }
}
