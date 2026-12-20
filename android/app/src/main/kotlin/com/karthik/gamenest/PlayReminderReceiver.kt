package com.karthik.gamenest

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar

class PlayReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != REMIND) {
            scheduleBoth(context)
            return
        }
        val hour = intent.getIntExtra("hour", -1)
        if (hour != 10 && hour != 16) return
        val now = Calendar.getInstance()
        schedule(context, hour, now)
        // A delayed morning alarm must not replace the afternoon reminder.
        val due = Calendar.getInstance().apply { timeInMillis = intent.getLongExtra("scheduledAt", 0) }
        if (due.get(Calendar.YEAR) != now.get(Calendar.YEAR) ||
            due.get(Calendar.DAY_OF_YEAR) != now.get(Calendar.DAY_OF_YEAR) ||
            (hour == 10 && now.get(Calendar.HOUR_OF_DAY) >= 16)) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (manager.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val (title, body) = if (hour == 10) {
            "Morning puzzle break ☀️" to "Start with a Sudoku grid or spot a few words in Word Search."
        } else {
            "Ready for an arcade break? 🎮" to "Fly through Sky Dash or line up your next shot in Brick Breaker."
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        val tap = PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE)
        manager.notify(REMINDER_ID, builder.setSmallIcon(R.drawable.ic_play_reminder)
            .setColor(0xff673ab7.toInt()).setContentTitle(title).setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body)).setContentIntent(tap)
            .setAutoCancel(true).build())
    }

    companion object {
        private const val REMIND = "com.karthik.gamenest.PLAY_REMINDER"
        private const val CHANNEL = "daily_play_reminders"
        private const val REMINDER_ID = 10416

        fun scheduleBoth(context: Context, keepExisting: Boolean = false) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(CHANNEL, "Daily play reminders", NotificationManager.IMPORTANCE_DEFAULT)
                        .apply { description = "Morning puzzles and afternoon arcade breaks" }
                )
            }
            val now = Calendar.getInstance()
            for (hour in listOf(10, 16)) {
                val intent = Intent(context, PlayReminderReceiver::class.java).setAction(REMIND)
                if (keepExisting && PendingIntent.getBroadcast(context, hour, intent,
                        PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE) != null) continue
                schedule(context, hour, now)
            }
        }

        private fun schedule(context: Context, hour: Int, now: Calendar) {
            val next = (now.clone() as Calendar).apply {
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (!after(now)) add(Calendar.DATE, 1)
            }
            val intent = Intent(context, PlayReminderReceiver::class.java).setAction(REMIND)
                .putExtra("hour", hour).putExtra("scheduledAt", next.timeInMillis)
            val alarm = PendingIntent.getBroadcast(context, hour, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            context.getSystemService(AlarmManager::class.java)
                .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, alarm)
        }
    }
}
