package io.github.phamkienn.pomo

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private companion object {
        val notifyWork = Executors.newSingleThreadExecutor()
    }

    private var sounds: PomoSounds? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PomoNotifier.ensureChannels(this)
        BlockerChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        // How the screen is turned (the tomato pile's gravity), and keeping
        // it on while a focus or break runs.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pomo/screen")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "rotation" -> result.success(screenRotation())
                    "keepOn" -> {
                        // Only while this window is on screen: Android drops
                        // the flag's effect when Pomo is in the background.
                        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.arguments == true) {
                            window.addFlags(flag)
                        } else {
                            window.clearFlags(flag)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        val pomoSounds = PomoSounds(this).also { sounds = it }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pomo/sound")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "load" -> {
                            val assets = (call.arguments as? Map<*, *>)
                                ?.entries
                                ?.associate { (asset, kind) -> asset.toString() to kind.toString() }
                                ?: emptyMap()
                            pomoSounds.load(assets)
                            result.success(null)
                        }
                        "play" -> {
                            (call.arguments as? String)?.let(pomoSounds::play)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("sound_failed", e.message, null)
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
                                val runningTitle = call.argument<String>("runningTitle") ?: ""
                                val runningText = call.argument<String>("runningText") ?: ""
                                val doneTitle = call.argument<String>("doneTitle") ?: ""
                                val doneBody = call.argument<String>("doneBody") ?: ""
                                val pause = pauseUntilMs?.let {
                                    PomoNotifier.Pause(
                                        untilMs = it,
                                        title = call.argument<String>("pauseTitle") ?: "",
                                        body = call.argument<String>("pauseBody") ?: "",
                                        runningTitle = call.argument<String>("resumedTitle") ?: "",
                                        runningText = call.argument<String>("resumedText") ?: "",
                                    )
                                }
                                val app = applicationContext
                                inBackground {
                                    PomoNotifier.schedule(
                                        app,
                                        endMs = endMs,
                                        runningTitle = runningTitle,
                                        runningText = runningText,
                                        doneTitle = doneTitle,
                                        doneBody = doneBody,
                                        pause = pause,
                                    )
                                }
                                result.success(null)
                            }
                        }
                        "cancel" -> {
                            val app = applicationContext
                            inBackground { PomoNotifier.cancel(app) }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: RuntimeException) {
                    result.error("notify_failed", e.message, null)
                }
            }
    }

    override fun onResume() {
        super.onResume()
        PomoNotifier.appVisible = true
    }

    override fun onPause() {
        PomoNotifier.appVisible = false
        super.onPause()
    }

    override fun onDestroy() {
        sounds?.release()
        sounds = null
        super.onDestroy()
    }

    /**
     * Posting the notification and setting the alarms take a few
     * milliseconds of system calls. Flutter runs the app's Dart code on this
     * same main thread, so doing them here held up the first frames of
     * Start, Pause and time's up. One worker keeps them in order.
     */
    private fun inBackground(work: () -> Unit) {
        notifyWork.execute {
            try {
                work()
            } catch (_: RuntimeException) {
                // The notification is a convenience: the timer keeps running.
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
