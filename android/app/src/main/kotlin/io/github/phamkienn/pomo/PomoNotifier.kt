package io.github.phamkienn.pomo

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

/**
 * Timer notifications, without any library:
 * - a quiet ongoing notification counting down to the end of the segment,
 * - an exact alarm that fires [TimerDoneReceiver] at the end, which shows
 *   the "time's up" notification even if the app was closed.
 *
 * Everything stays on the device; the app has no internet permission.
 */
object PomoNotifier {
    const val CHANNEL_DONE = "timer_done"
    const val CHANNEL_RUNNING = "timer_running"
    const val EXTRA_TITLE = "title"
    const val EXTRA_BODY = "body"
    const val EXTRA_KIND = "kind"
    const val EXTRA_END = "endMs"
    const val EXTRA_RUNNING_TITLE = "runningTitle"
    const val EXTRA_RUNNING_TEXT = "runningText"
    const val KIND_PAUSE = "pause"

    private const val ID_RUNNING = 1
    private const val ID_DONE = 2
    private const val ID_PAUSE = 3
    private const val REQUEST_ALARM = 10
    private const val REQUEST_OPEN = 11
    private const val REQUEST_PAUSE = 12

    /** A paused focus: when the pause runs out, and what to show then. */
    data class Pause(
        val untilMs: Long,
        val title: String,
        val body: String,
        val runningTitle: String,
        val runningText: String,
    )

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_DONE, "Hết giờ", NotificationManager.IMPORTANCE_HIGH)
                .apply {
                    description = "Báo khi hết giờ tập trung hoặc giờ nghỉ"
                    enableVibration(true)
                },
        )
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_RUNNING, "Đang chạy", NotificationManager.IMPORTANCE_LOW)
                .apply {
                    description = "Thời gian còn lại của cycle hoặc giờ nghỉ"
                    setShowBadge(false)
                },
        )
    }

    /**
     * The segment ends at [endMs]. With [pause], the focus is paused: the
     * running notification shows no countdown until the pause runs out,
     * when an alarm alerts the user and brings the countdown back.
     */
    fun schedule(
        context: Context,
        endMs: Long,
        runningTitle: String,
        runningText: String,
        doneTitle: String,
        doneBody: String,
        pause: Pause? = null,
    ) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(ID_DONE)
        manager.cancel(ID_PAUSE)
        scheduleAlarm(context, endMs, doneTitle, doneBody)
        if (pause != null) {
            schedulePauseAlarm(context, pause, endMs)
        } else {
            cancelPauseAlarm(context)
        }
        postRunning(context, endMs, runningTitle, runningText, countdown = pause == null)
    }

    /** Called by [TimerDoneReceiver] when a pause runs out. */
    fun showPauseOver(
        context: Context,
        title: String,
        body: String,
        endMs: Long,
        runningTitle: String,
        runningText: String,
    ) {
        postRunning(context, endMs, runningTitle, runningText, countdown = true)
        val builder = builder(context, CHANNEL_DONE)
            .setSmallIcon(R.drawable.ic_stat_pomo)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(openApp(context))
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(
                builder(context, CHANNEL_DONE)
                    .setSmallIcon(R.drawable.ic_stat_pomo)
                    .setContentTitle("Pomo")
                    .setContentText("Hết giờ tạm dừng")
                    .build(),
            )
        if (Build.VERSION.SDK_INT < 26) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_LIGHTS)
        }
        post(context, ID_PAUSE, builder.build())
    }

    /** The ongoing notification: a countdown to [endMs], or still (paused). */
    private fun postRunning(
        context: Context,
        endMs: Long,
        runningTitle: String,
        runningText: String,
        countdown: Boolean,
    ) {
        val builder = builder(context, CHANNEL_RUNNING)
            .setSmallIcon(R.drawable.ic_stat_pomo)
            .setContentTitle(runningTitle)
            .setContentText(runningText)
            .setContentIntent(openApp(context))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(countdown)
            .setWhen(endMs)
            .setUsesChronometer(countdown)
            .setChronometerCountDown(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(
                // Lock screen: the countdown, but not the task name.
                builder(context, CHANNEL_RUNNING)
                    .setSmallIcon(R.drawable.ic_stat_pomo)
                    .setContentTitle("Pomo")
                    .setContentText(if (countdown) "Đang chạy" else "Tạm dừng")
                    .setShowWhen(countdown)
                    .setWhen(endMs)
                    .setUsesChronometer(countdown)
                    .setChronometerCountDown(true)
                    .build(),
            )
        if (Build.VERSION.SDK_INT < 26) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_LOW)
        }
        post(context, ID_RUNNING, builder.build())
    }

    /** Called by [TimerDoneReceiver] when the segment ends. */
    fun showDone(context: Context, title: String, body: String) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(ID_RUNNING)
        val builder = builder(context, CHANNEL_DONE)
            .setSmallIcon(R.drawable.ic_stat_pomo)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(openApp(context))
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(
                builder(context, CHANNEL_DONE)
                    .setSmallIcon(R.drawable.ic_stat_pomo)
                    .setContentTitle("Pomo")
                    .setContentText("Hết giờ")
                    .build(),
            )
        if (Build.VERSION.SDK_INT < 26) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_LIGHTS)
        }
        post(context, ID_DONE, builder.build())
    }

    fun cancel(context: Context) {
        cancelPauseAlarm(context)
        val alarms = context.getSystemService(AlarmManager::class.java)
        val pending = PendingIntent.getBroadcast(
            context,
            REQUEST_ALARM,
            Intent(context, TimerDoneReceiver::class.java),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pending != null) {
            alarms.cancel(pending)
            pending.cancel()
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(ID_RUNNING)
        manager.cancel(ID_DONE)
        manager.cancel(ID_PAUSE)
    }

    private fun scheduleAlarm(context: Context, endMs: Long, title: String, body: String) {
        val intent = Intent(context, TimerDoneReceiver::class.java)
            .putExtra(EXTRA_TITLE, title)
            .putExtra(EXTRA_BODY, body)
        val pending = PendingIntent.getBroadcast(
            context,
            REQUEST_ALARM,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        setAlarm(context, endMs, pending)
    }

    private fun schedulePauseAlarm(context: Context, pause: Pause, endMs: Long) {
        val intent = Intent(context, TimerDoneReceiver::class.java)
            .putExtra(EXTRA_KIND, KIND_PAUSE)
            .putExtra(EXTRA_TITLE, pause.title)
            .putExtra(EXTRA_BODY, pause.body)
            .putExtra(EXTRA_END, endMs)
            .putExtra(EXTRA_RUNNING_TITLE, pause.runningTitle)
            .putExtra(EXTRA_RUNNING_TEXT, pause.runningText)
        val pending = PendingIntent.getBroadcast(
            context,
            REQUEST_PAUSE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        setAlarm(context, pause.untilMs, pending)
    }

    private fun cancelPauseAlarm(context: Context) {
        val pending = PendingIntent.getBroadcast(
            context,
            REQUEST_PAUSE,
            Intent(context, TimerDoneReceiver::class.java),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pending != null) {
            context.getSystemService(AlarmManager::class.java).cancel(pending)
            pending.cancel()
        }
    }

    private fun setAlarm(context: Context, atMs: Long, pending: PendingIntent) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val exactAllowed = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
        try {
            if (exactAllowed) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pending)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pending)
            }
        } catch (e: SecurityException) {
            // Exact alarms were revoked: a slightly late alert is still useful.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pending)
        }
    }

    private fun openApp(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(
            context,
            REQUEST_OPEN,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun builder(context: Context, channel: String): Notification.Builder =
        if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

    /** Without the permission (Android 13+), the alert is dropped quietly. */
    private fun post(context: Context, id: Int, notification: Notification) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        context.getSystemService(NotificationManager::class.java).notify(id, notification)
    }
}
