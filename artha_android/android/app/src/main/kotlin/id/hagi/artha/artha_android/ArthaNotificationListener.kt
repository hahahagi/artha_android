package id.hagi.artha.artha_android

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.util.UUID

class ArthaNotificationListener : NotificationListenerService() {
    companion object {
        private const val TAG = "ArthaNotifListener"
        const val PREFS_NAME = "artha_notif_prefs"
        const val KEY_ENABLED_PACKAGES = "enabled_packages"
        const val KEY_CUSTOM_PACKAGES = "custom_packages"
        const val KEY_FILTER_PROMO_ENABLED = "filter_promo_enabled"
        const val KEY_DISMISSED_EVENT_IDS = "dismissed_event_ids"
        const val QUEUE_FILE_NAME = "pending_notif_queue.jsonl"
        private const val MAX_QUEUE_LINES = 200
        private const val MAX_DISMISSED_IDS = 200
        private val QUEUE_LOCK = Any()
        private val OTP_WORD_REGEX = Regex("\\botp\\b")
        private val SECURITY_KEYWORDS = listOf(
            "kode verifikasi",
            "verification code",
            "kode rahasia",
            "jangan bagikan",
            "jangan berikan",
            "pin transaksi",
        )
        private val FAILED_KEYWORDS = listOf(
            "gagal",
            "dibatalkan",
            "kadaluarsa",
            "expired",
            "jatuh tempo",
            "menunggu pembayaran",
            "belum dibayar",
        )
        private val PROMO_KEYWORDS = listOf(
            "promo",
            "cashback",
            "diskon",
            "voucher",
            "kupon",
            "bonus",
            "hadiah",
            "klaim sekarang",
            "klaim",
            "serbu",
            "spesial untukmu",
            "s.d.",
            "hingga rp",
            "hemat hingga",
            "kode promo",
            "menangkan",
            "undian",
            "gratis ongkir",
        )
        private val STRONG_TX_PHRASES = listOf(
            "pembayaran berhasil",
            "transaksi berhasil",
            "transfer berhasil",
            "pembelian berhasil",
            "berhasil dibayar",
            "dana masuk",
            "uang masuk",
            "berhasil diterima",
            "qris berhasil",
            "debit berhasil",
            "kredit berhasil",
        )
        private val STRONG_TX_REGEX = Regex(
            "\\b(?:pembayaran|transaksi|transfer|pembelian|qris|debit|kredit)\\b(?:(?!\\.\\s|[!?]).){0,60}\\b(?:berhasil|sukses)\\b",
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

        private fun passesLightweightFilter(combinedText: String, filterPromo: Boolean): Boolean {
            val lower = combinedText.lowercase()
            if (!lower.contains("rp") && !lower.contains("idr")) return false
            if (OTP_WORD_REGEX.containsMatchIn(lower)) return false
            for (keyword in SECURITY_KEYWORDS) {
                if (lower.contains(keyword)) return false
            }
            for (keyword in FAILED_KEYWORDS) {
                if (lower.contains(keyword)) return false
            }
            if (filterPromo) {
                val isStrongTx = STRONG_TX_PHRASES.any { lower.contains(it) } ||
                    STRONG_TX_REGEX.containsMatchIn(lower)
                if (!isStrongTx && PROMO_KEYWORDS.any { lower.contains(it) }) {
                    return false
                }
            }
            return true
        }

        private fun resolveAppLabel(context: Context, packageName: String): String {
            APP_LABELS[packageName]?.let { return it }
            return try {
                val pm = context.packageManager
                val appInfo = pm.getApplicationInfo(packageName, 0)
                pm.getApplicationLabel(appInfo).toString().trim().ifEmpty { packageName }
            } catch (_: Exception) {
                packageName
            }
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

        fun getCustomAllowedPackages(context: Context): Set<String> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.getStringSet(KEY_CUSTOM_PACKAGES, emptySet())?.toSet() ?: emptySet()
        }

        fun setCustomAllowedPackages(context: Context, packages: List<String>): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val cleaned = packages
                .map { it.trim() }
                .filter { it.isNotEmpty() && it != context.packageName }
                .toSet()
            return prefs.edit()
                .putStringSet(KEY_CUSTOM_PACKAGES, HashSet(cleaned))
                .commit()
        }

        fun getFilterPromoEnabled(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.getBoolean(KEY_FILTER_PROMO_ENABLED, true)
        }

        fun setFilterPromoEnabled(context: Context, enabled: Boolean): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.edit()
                .putBoolean(KEY_FILTER_PROMO_ENABLED, enabled)
                .commit()
        }

        private fun writeLinesAtomic(queueFile: File, lines: List<String>) {
            val content = if (lines.isEmpty()) {
                ""
            } else {
                lines.joinToString(separator = "\n", postfix = "\n")
            }
            val tmpFile = File(queueFile.parentFile, "${queueFile.name}.tmp")
            tmpFile.writeText(content, Charsets.UTF_8)
            if (!tmpFile.renameTo(queueFile)) {
                queueFile.writeText(content, Charsets.UTF_8)
                tmpFile.delete()
            }
        }

        fun appendEvent(
            context: Context,
            packageName: String,
            title: String,
            text: String,
            postedAtMillis: Long,
            eventId: String = UUID.randomUUID().toString(),
        ): String {
            val payload = JSONObject().apply {
                put("eventId", eventId)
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
                writeLinesAtomic(queueFile, updated)
            }
            return eventId
        }

        fun removeEventById(context: Context, eventId: String): Boolean {
            val target = eventId.trim()
            if (target.isEmpty()) return false

            synchronized(QUEUE_LOCK) {
                val queueFile = File(context.filesDir, QUEUE_FILE_NAME)
                if (!queueFile.exists()) return false
                val existing = queueFile.readLines(Charsets.UTF_8).filter { it.isNotBlank() }
                if (existing.isEmpty()) return false

                var removed = false
                val remaining = existing.filter { line ->
                    try {
                        val obj = JSONObject(line)
                        val lineEventId = obj.optString("eventId", "")
                        if (lineEventId == target) {
                            removed = true
                            false
                        } else {
                            true
                        }
                    } catch (_: Exception) {
                        true
                    }
                }
                if (removed) {
                    writeLinesAtomic(queueFile, remaining)
                }
                return removed
            }
        }

        fun markEventDismissed(context: Context, eventId: String) {
            val target = eventId.trim()
            if (target.isEmpty()) return
            synchronized(QUEUE_LOCK) {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val existing = prefs.getStringSet(KEY_DISMISSED_EVENT_IDS, emptySet())
                    ?.toMutableList()
                    ?: mutableListOf()
                if (!existing.contains(target)) {
                    existing.add(target)
                }
                val trimmed = existing.takeLast(MAX_DISMISSED_IDS).toSet()
                prefs.edit()
                    .putStringSet(KEY_DISMISSED_EVENT_IDS, HashSet(trimmed))
                    .commit()
            }
        }

        fun getDismissedEventIds(context: Context): Set<String> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.getStringSet(KEY_DISMISSED_EVENT_IDS, emptySet())?.toSet() ?: emptySet()
        }

        fun drainEvents(context: Context): List<Map<String, Any?>> {
            val rawLines: List<String> = synchronized(QUEUE_LOCK) {
                val queueFile = File(context.filesDir, QUEUE_FILE_NAME)
                if (!queueFile.exists()) {
                    return emptyList()
                }
                val lines = queueFile.readLines(Charsets.UTF_8).filter { it.isNotBlank() }
                writeLinesAtomic(queueFile, emptyList())
                lines
            }

            val events = mutableListOf<Map<String, Any?>>()
            for (line in rawLines) {
                try {
                    val obj = JSONObject(line)
                    val eventId = obj.optString("eventId", "").trim().ifEmpty { null }
                    events.add(
                        mapOf(
                            "eventId" to eventId,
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
        val customCount = getCustomAllowedPackages(applicationContext).size
        Log.d(TAG, "onListenerConnected enabledCount=$enabledCount customCount=$customCount")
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
        val customPackages = getCustomAllowedPackages(applicationContext)
        if (!enabledPackages.contains(packageName) && !customPackages.contains(packageName)) {
            Log.d(
                TAG,
                "skipped not in allowlist pkg=$packageName enabledCount=${enabledPackages.size} customCount=${customPackages.size}",
            )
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

        val eventId = try {
            appendEvent(
                context = applicationContext,
                packageName = packageName,
                title = title,
                text = text,
                postedAtMillis = sbn.postTime,
            ).also {
                Log.d(TAG, "saved to buffer pkg=$packageName")
            }
        } catch (e: Exception) {
            Log.e(TAG, "appendEvent failed pkg=$packageName", e)
            UUID.randomUUID().toString()
        }

        try {
            val combined = listOf(title, text).filter { it.isNotEmpty() }.joinToString(" - ")
            val filterPromo = getFilterPromoEnabled(applicationContext)
            val passed = passesLightweightFilter(combined, filterPromo)
            Log.d(TAG, "lightweightFilter passed=$passed filterPromo=$filterPromo pkg=$packageName")
            if (passed) {
                ArthaLocalNotifier.showPendingCaptureNotification(
                    context = applicationContext,
                    appLabel = resolveAppLabel(applicationContext, packageName),
                    previewText = combined,
                    eventId = eventId,
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "showPendingCaptureNotification failed pkg=$packageName", e)
        }
    }
}
