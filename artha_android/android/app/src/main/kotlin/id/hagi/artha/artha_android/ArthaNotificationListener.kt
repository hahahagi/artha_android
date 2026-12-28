package id.hagi.artha.artha_android

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import org.json.JSONObject
import java.io.File

class ArthaNotificationListener : NotificationListenerService() {
    companion object {
        private const val TAG = "ArthaNotifListener"
        const val PREFS_NAME = "artha_notif_prefs"
        const val KEY_ENABLED_PACKAGES = "enabled_packages"
        const val QUEUE_FILE_NAME = "pending_notif_queue.jsonl"
        private const val MAX_QUEUE_LINES = 200
        private val QUEUE_LOCK = Any()
        private val JUNK_KEYWORDS = listOf(
            "otp",
            "promo",
            "cashback",
            "voucher",
            "diskon",
            "gagal",
            "jatuh tempo",
        )
        private val APP_LABELS = mapOf(
            "com.gojek.app" to "GoPay / Gojek",
            "id.dana" to "DANA",
            "ovo.id" to "OVO",
            "com.shopee.id" to "ShopeePay",
            "id.co.bankbkemobile.digitalbank" to "SeaBank",
            "com.jago.digitalBanking" to "Bank Jago",
            "com.bca" to "BCA mobile",
            "com.bca.mybca.omni.android" to "myBCA",
            "id.bmri.livin" to "Livin' by Mandiri",
            "id.co.bri.brimo" to "BRImo",
        )

        private fun passesLightweightFilter(combinedText: String): Boolean {
            val lower = combinedText.lowercase()
            if (!lower.contains("rp") && !lower.contains("idr")) return false
            for (keyword in JUNK_KEYWORDS) {
                if (lower.contains(keyword)) return false
            }
            return true
        }

        private fun resolveAppLabel(packageName: String): String {
            return APP_LABELS[packageName] ?: packageName
        }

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

    override fun onListenerConnected() {
        super.onListenerConnected()
        val enabledCount = getEnabledPackages(applicationContext).size
        Log.d(TAG, "onListenerConnected enabledCount=$enabledCount")
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        Log.d(TAG, "onListenerDisconnected")
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val packageName = sbn.packageName ?: return
        if (sbn.isOngoing) {
            Log.d(TAG, "skipped ongoing pkg=$packageName")
            return
        }
        // Anti-loop guard: never process Artha's own notifications.
        if (packageName == applicationContext.packageName) {
            Log.d(TAG, "skipped self pkg=$packageName")
            return
        }
        val enabledPackages = getEnabledPackages(applicationContext)
        if (!enabledPackages.contains(packageName)) {
            Log.d(TAG, "skipped not in allowlist pkg=$packageName enabledCount=${enabledPackages.size}")
            return
        }

        Log.d(TAG, "received pkg=$packageName")
        val extras = sbn.notification?.extras ?: run {
            Log.d(TAG, "skipped empty extras pkg=$packageName")
            return
        }
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val bodyText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
        val text = if (bigText.isNotEmpty()) bigText else bodyText

        if (title.isEmpty() && text.isEmpty()) {
            Log.d(TAG, "skipped empty text pkg=$packageName")
            return
        }

        try {
            appendEvent(
                context = applicationContext,
                packageName = packageName,
                title = title,
                text = text,
                postedAtMillis = sbn.postTime,
            )
            Log.d(TAG, "saved to buffer pkg=$packageName")
        } catch (e: Exception) {
            Log.e(TAG, "appendEvent failed pkg=$packageName", e)
        }

        try {
            val combined = listOf(title, text).filter { it.isNotEmpty() }.joinToString(" - ")
            val passed = passesLightweightFilter(combined)
            Log.d(TAG, "lightweightFilter passed=$passed pkg=$packageName")
            if (passed) {
                ArthaLocalNotifier.showPendingCaptureNotification(
                    context = applicationContext,
                    appLabel = resolveAppLabel(packageName),
                    previewText = combined,
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "showPendingCaptureNotification failed pkg=$packageName", e)
        }
    }
}
