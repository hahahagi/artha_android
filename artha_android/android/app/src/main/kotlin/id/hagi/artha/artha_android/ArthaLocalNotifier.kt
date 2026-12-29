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
import java.util.UUID

object ArthaLocalNotifier {
    private const val TAG = "ArthaLocalNotifier"
    const val CHANNEL_PENDING_CAPTURE = "artha_pending_capture_v2"
    const val CHANNEL_RECURRING_REMINDER = "artha_recurring_reminder_v2"
    private const val LEGACY_CHANNEL_PENDING_CAPTURE = "artha_pending_capture"
    private const val LEGACY_CHANNEL_RECURRING_REMINDER = "artha_recurring_reminder"
    const val EXTRA_OPEN_PENDING_INBOX = "open_pending_inbox"
    const val EXTRA_CANCEL_NOTIFICATION_ID = "cancel_notification_id"
    const val EXTRA_TARGET_EVENT_ID = "target_event_id"

    private const val NOTIFICATION_ID_PENDING_MIN = 10_000
    private const val NOTIFICATION_ID_PENDING_RANGE = 900_000
    private const val NOTIFICATION_ID_PENDING_MAX =
        NOTIFICATION_ID_PENDING_MIN + NOTIFICATION_ID_PENDING_RANGE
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

    fun computePendingNotificationId(eventId: String): Int {
        val positiveHash = eventId.hashCode() and 0x7FFFFFFF
        return NOTIFICATION_ID_PENDING_MIN + (positiveHash % NOTIFICATION_ID_PENDING_RANGE)
    }

    fun cancelNotification(context: Context, notificationId: Int) {
        if (notificationId <= 0) return
        try {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.cancel(notificationId)
        } catch (e: Exception) {
            Log.w(TAG, "cancelNotification failed id=$notificationId", e)
        }
    }

    fun cancelAllPendingCaptureNotifications(context: Context) {
        try {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                for (sbn in manager.activeNotifications) {
                    val isPendingChannel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        sbn.notification?.channelId == CHANNEL_PENDING_CAPTURE
                    } else {
                        false
                    }
                    val isPendingIdRange = sbn.id in NOTIFICATION_ID_PENDING_MIN until NOTIFICATION_ID_PENDING_MAX
                    if (isPendingChannel || isPendingIdRange) {
                        manager.cancel(sbn.id)
                    }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "cancelAllPendingCaptureNotifications failed", e)
        }
    }

    fun showPendingCaptureNotification(
        context: Context,
        appLabel: String,
        previewText: String,
        eventId: String = UUID.randomUUID().toString(),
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

            val safeEventId = eventId.trim().ifEmpty { UUID.randomUUID().toString() }
            val notifId = computePendingNotificationId(safeEventId)
            val summary = ArthaNotificationSummaryFormatter.format(
                appLabel = appLabel,
                rawText = previewText,
            )

            val bodyIntent = createOpenPendingInboxIntent(
                context = context,
                requestCode = notifId * 3,
                cancelNotificationId = notifId,
                targetEventId = safeEventId,
            )
            val reviewIntent = createOpenPendingInboxIntent(
                context = context,
                requestCode = notifId * 3 + 1,
                cancelNotificationId = notifId,
                targetEventId = safeEventId,
            )
            val dismissIntent = createDismissPendingIntent(
                context = context,
                requestCode = notifId * 3 + 2,
                eventId = safeEventId,
                notificationId = notifId,
            )

            val actions = listOf(
                buildAction("Tinjau", reviewIntent),
                buildAction("Abaikan", dismissIntent),
            )

            val notification = buildNotification(
                context = context,
                channelId = CHANNEL_PENDING_CAPTURE,
                title = summary.title,
                body = summary.body,
                pendingIntent = bodyIntent,
                actions = actions,
            )
            manager.notify(notifId, notification)
            Log.d(TAG, "showPendingCaptureNotification posted id=$notifId source=${summary.title}")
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
        actions: List<Notification.Action> = emptyList(),
    ): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }

        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)

        for (action in actions) {
            builder.addAction(action)
        }

        return builder.build()
    }

    private fun buildAction(label: String, intent: PendingIntent): Notification.Action {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Notification.Action.Builder(null, label, intent).build()
        } else {
            @Suppress("DEPRECATION")
            Notification.Action.Builder(0, label, intent).build()
        }
    }

    private fun createOpenPendingInboxIntent(
        context: Context,
        requestCode: Int,
        cancelNotificationId: Int? = null,
        targetEventId: String? = null,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_PENDING_INBOX, true)
            if (cancelNotificationId != null && cancelNotificationId > 0) {
                putExtra(EXTRA_CANCEL_NOTIFICATION_ID, cancelNotificationId)
            }
            if (!targetEventId.isNullOrBlank()) {
                putExtra(EXTRA_TARGET_EVENT_ID, targetEventId)
            }
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, requestCode, intent, flags)
    }

    private fun createDismissPendingIntent(
        context: Context,
        requestCode: Int,
        eventId: String,
        notificationId: Int,
    ): PendingIntent {
        val intent = Intent(context, ArthaNotificationActionReceiver::class.java).apply {
            action = ArthaNotificationActionReceiver.ACTION_DISMISS_PENDING_NOTIF
            putExtra(ArthaNotificationActionReceiver.EXTRA_EVENT_ID, eventId)
            putExtra(ArthaNotificationActionReceiver.EXTRA_NOTIFICATION_ID, notificationId)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(context, requestCode, intent, flags)
    }
}
