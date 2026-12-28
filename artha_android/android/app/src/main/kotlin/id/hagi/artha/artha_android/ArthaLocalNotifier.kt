package id.hagi.artha.artha_android

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log

object ArthaLocalNotifier {
    private const val TAG = "ArthaLocalNotifier"
    const val CHANNEL_PENDING_CAPTURE = "artha_pending_capture_v2"
    const val CHANNEL_RECURRING_REMINDER = "artha_recurring_reminder_v2"
    private const val LEGACY_CHANNEL_PENDING_CAPTURE = "artha_pending_capture"
    private const val LEGACY_CHANNEL_RECURRING_REMINDER = "artha_recurring_reminder"
    const val EXTRA_OPEN_PENDING_INBOX = "open_pending_inbox"

    private const val NOTIFICATION_ID_PENDING_BASE = 4100
    private const val NOTIFICATION_ID_RECURRING_BASE = 5100

    fun isPostNotificationGranted(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        }
        return true
    }

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return

        try {
            manager.deleteNotificationChannel(LEGACY_CHANNEL_PENDING_CAPTURE)
            manager.deleteNotificationChannel(LEGACY_CHANNEL_RECURRING_REMINDER)
        } catch (e: Exception) {
            Log.w(TAG, "ensureChannels: failed to delete legacy v1 channels", e)
        }

        val captureChannel = NotificationChannel(
            CHANNEL_PENDING_CAPTURE,
            "Deteksi Transaksi",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Pemberitahuan saat Artha mendeteksi transaksi dari e-wallet atau m-banking."
        }

        val recurringChannel = NotificationChannel(
            CHANNEL_RECURRING_REMINDER,
            "Pengingat Transaksi Rutin",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Pengingat bulanan untuk jadwal transaksi rutin Artha."
        }

        manager.createNotificationChannel(captureChannel)
        manager.createNotificationChannel(recurringChannel)
        Log.d(TAG, "ensureChannels: $CHANNEL_PENDING_CAPTURE, $CHANNEL_RECURRING_REMINDER (IMPORTANCE_HIGH)")
    }

    fun showPendingCaptureNotification(
        context: Context,
        appLabel: String,
        previewText: String,
    ) {
        if (!isPostNotificationGranted(context)) {
            Log.d(TAG, "showPendingCaptureNotification skipped: POST_NOTIFICATIONS denied")
            return
        }
        try {
            ensureChannels(context)
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (manager == null) {
                Log.e(TAG, "showPendingCaptureNotification skipped: NotificationManager null")
                return
            }

            val safePreview = previewText.trim().take(120)
            val title = "Draf transaksi dari $appLabel"
            val body = if (safePreview.isNotEmpty()) safePreview else "Ketuk untuk meninjau di Antrean Verifikasi."

            val notification = buildNotification(
                context = context,
                channelId = CHANNEL_PENDING_CAPTURE,
                title = title,
                body = body,
                pendingIntent = createOpenPendingInboxIntent(context, requestCode = NOTIFICATION_ID_PENDING_BASE),
            )
            val notifId = NOTIFICATION_ID_PENDING_BASE + ((System.currentTimeMillis() / 1000L) % 500L).toInt()
            manager.notify(notifId, notification)
            Log.d(TAG, "showPendingCaptureNotification posted id=$notifId source=$appLabel")
        } catch (e: Exception) {
            Log.e(TAG, "showPendingCaptureNotification failed source=$appLabel", e)
        }
    }

    fun showRecurringReminderNotification(
        context: Context,
        ruleId: Int,
        title: String,
        amountFormatted: String,
        autoPost: Boolean,
    ) {
        if (!isPostNotificationGranted(context)) {
            Log.d(TAG, "showRecurringReminderNotification skipped: POST_NOTIFICATIONS denied")
            return
        }
        try {
            ensureChannels(context)
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (manager == null) {
                Log.e(TAG, "showRecurringReminderNotification skipped: NotificationManager null")
                return
            }

            val notifTitle = if (autoPost) {
                "Jadwal rutin dicatat: $title"
            } else {
                "Pengingat rutin: $title"
            }
            val body = if (autoPost) {
                "$amountFormatted siap dicatat otomatis saat aplikasi dibuka."
            } else {
                "$amountFormatted menunggu verifikasi di Antrean Verifikasi."
            }

            val notification = buildNotification(
                context = context,
                channelId = CHANNEL_RECURRING_REMINDER,
                title = notifTitle,
                body = body,
                pendingIntent = createOpenPendingInboxIntent(
                    context,
                    requestCode = NOTIFICATION_ID_RECURRING_BASE + ruleId,
                ),
            )
            manager.notify(NOTIFICATION_ID_RECURRING_BASE + ruleId, notification)
            Log.d(TAG, "showRecurringReminderNotification posted ruleId=$ruleId autoPost=$autoPost")
        } catch (e: Exception) {
            Log.e(TAG, "showRecurringReminderNotification failed ruleId=$ruleId", e)
        }
    }

    private fun buildNotification(
        context: Context,
        channelId: String,
        title: String,
        body: String,
        pendingIntent: PendingIntent,
    ): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }

        return builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .build()
    }

    private fun createOpenPendingInboxIntent(
        context: Context,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_PENDING_INBOX, true)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, requestCode, intent, flags)
    }
}
