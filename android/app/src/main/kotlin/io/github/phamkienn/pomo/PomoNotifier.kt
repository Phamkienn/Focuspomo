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

    private const val ID_RUNNING = 1
    private const val ID_DONE = 2
    private const val REQUEST_ALARM = 10
    private const val REQUEST_OPEN = 11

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

    fun schedule(
        context: Context,
        endMs: Long,
        runningTitle: String,
        runningText: String,
        doneTitle: String,
        doneBody: String,
    ) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(ID_DONE)
        scheduleAlarm(context, endMs, doneTitle, doneBody)

        val builder = builder(context, CHANNEL_RUNNING)
            .setSmallIcon(R.drawable.ic_stat_pomo)
            .setContentTitle(runningTitle)
            .setContentText(runningText)
            .setContentIntent(openApp(context))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(true)
            .setWhen(endMs)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(
                // Lock screen: the countdown, but not the task name.
                builder(context, CHANNEL_RUNNING)
                    .setSmallIcon(R.drawable.ic_stat_pomo)
                    .setContentTitle("Pomo")
                    .setContentText("Đang chạy")
                    .setShowWhen(true)
                    .setWhen(endMs)
                    .setUsesChronometer(true)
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
        val alarms = context.getSystemService(AlarmManager::class.java)
        val exactAllowed = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
        try {
            if (exactAllowed) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endMs, pending)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endMs, pending)
            }
        } catch (e: SecurityException) {
            // Exact alarms were revoked: a slightly late alert is still useful.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endMs, pending)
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
