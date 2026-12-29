package id.hagi.artha.artha_android

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class ArthaNotificationActionReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "ArthaNotifAction"
        const val ACTION_DISMISS_PENDING_NOTIF = "id.artha.app.ACTION_DISMISS_PENDING_NOTIF"
        const val EXTRA_EVENT_ID = "event_id"
        const val EXTRA_NOTIFICATION_ID = "notification_id"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_DISMISS_PENDING_NOTIF) return

        val notificationId = intent.getIntExtra(EXTRA_NOTIFICATION_ID, -1)
        if (notificationId > 0) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.cancel(notificationId)
        }

        val eventId = intent.getStringExtra(EXTRA_EVENT_ID)?.trim().orEmpty()
        if (eventId.isEmpty()) {
            Log.d(TAG, "dismiss skipped: empty eventId notifId=$notificationId")
            return
        }

        try {
            val removed = ArthaNotificationListener.removeEventById(context, eventId)
            if (!removed) {
                ArthaNotificationListener.markEventDismissed(context, eventId)
            }
            Log.d(TAG, "dismiss handled notifId=$notificationId removedFromQueue=$removed")
        } catch (e: Exception) {
            Log.e(TAG, "dismiss failed notifId=$notificationId", e)
        }
    }
}
