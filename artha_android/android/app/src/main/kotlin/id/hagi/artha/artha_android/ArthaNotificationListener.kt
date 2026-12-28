package id.hagi.artha.artha_android

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject
import java.io.File

class ArthaNotificationListener : NotificationListenerService() {
    companion object {
        const val PREFS_NAME = "artha_notif_prefs"
        const val KEY_ENABLED_PACKAGES = "enabled_packages"
        const val QUEUE_FILE_NAME = "pending_notif_queue.jsonl"
        private const val MAX_QUEUE_LINES = 200
        private val QUEUE_LOCK = Any()

        fun getEnabledPackages(context: Context): Set<String> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.getStringSet(KEY_ENABLED_PACKAGES, emptySet())?.toSet() ?: emptySet()
        }

        fun setEnabledPackages(context: Context, packages: List<String>): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val cleaned = packages.map { it.trim() }.filter { it.isNotEmpty() }.toSet()
            return prefs.edit()
                .putStringSet(KEY_ENABLED_PACKAGES, HashSet(cleaned))
                .commit()
        }

        fun appendEvent(
            context: Context,
            packageName: String,
            title: String,
            text: String,
            postedAtMillis: Long,
        ) {
            val payload = JSONObject().apply {
                put("packageName", packageName)
                put("title", title)
                put("text", text)
                put("postedAtMillis", postedAtMillis)
            }.toString()

            synchronized(QUEUE_LOCK) {
                val queueFile = File(context.filesDir, QUEUE_FILE_NAME)
                val existing = if (queueFile.exists()) {
                    queueFile.readLines(Charsets.UTF_8).filter { it.isNotBlank() }
                } else {
                    emptyList()
                }
                val updated = (existing + payload).takeLast(MAX_QUEUE_LINES)
                queueFile.writeText(
                    updated.joinToString(separator = "\n", postfix = "\n"),
                    Charsets.UTF_8,
                )
            }
        }

        fun drainEvents(context: Context): List<Map<String, Any?>> {
            val rawLines: List<String> = synchronized(QUEUE_LOCK) {
                val queueFile = File(context.filesDir, QUEUE_FILE_NAME)
                if (!queueFile.exists()) {
                    return emptyList()
                }
                val lines = queueFile.readLines(Charsets.UTF_8).filter { it.isNotBlank() }
                queueFile.writeText("", Charsets.UTF_8)
                lines
            }

            val events = mutableListOf<Map<String, Any?>>()
            for (line in rawLines) {
                try {
                    val obj = JSONObject(line)
                    events.add(
                        mapOf(
                            "packageName" to obj.optString("packageName", ""),
                            "title" to obj.optString("title", ""),
                            "text" to obj.optString("text", ""),
                            "postedAtMillis" to obj.optLong("postedAtMillis", 0L),
                        ),
                    )
                } catch (_: Exception) {
                    // Lewati baris JSON yang korup agar event lain tetap terbaca.
                }
            }
            return events
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null || sbn.isOngoing) return

        val packageName = sbn.packageName ?: return
        val enabledPackages = getEnabledPackages(applicationContext)
        if (!enabledPackages.contains(packageName)) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val bodyText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val text = if (bigText.isNotEmpty()) bigText else bodyText

        if (title.isEmpty() && text.isEmpty()) return

        appendEvent(
            context = applicationContext,
            packageName = packageName,
            title = title,
            text = text,
            postedAtMillis = sbn.postTime,
        )
    }
}
