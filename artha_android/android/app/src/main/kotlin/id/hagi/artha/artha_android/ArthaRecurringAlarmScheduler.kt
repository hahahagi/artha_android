package id.hagi.artha.artha_android

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.util.Calendar
import java.util.Locale
import kotlin.math.min

data class RecurringAlarmRule(
    val id: Int,
    val title: String,
    val amount: Long,
    val dayOfMonth: Int,
    val autoPost: Boolean,
)

object ArthaRecurringAlarmScheduler {
    const val PREFS_NAME = "artha_recurring_prefs"
    const val KEY_ACTIVE_RULES = "active_rules_json"
    const val ACTION_RECURRING_REMINDER = "id.hagi.artha.ACTION_RECURRING_REMINDER"

    const val EXTRA_RULE_ID = "rule_id"
    const val EXTRA_RULE_TITLE = "rule_title"
    const val EXTRA_RULE_AMOUNT = "rule_amount"
    const val EXTRA_RULE_DAY_OF_MONTH = "rule_day_of_month"
    const val EXTRA_RULE_AUTO_POST = "rule_auto_post"

    private const val ALARM_REQUEST_CODE_BASE = 7000
    private const val DEFAULT_HOUR = 8
    private const val DEFAULT_MINUTE = 0

    fun syncRules(context: Context, rules: List<RecurringAlarmRule>): Boolean {
        val existingRules = loadRules(context)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager

        // Cancel alarms for rules that were removed or deactivated.
        if (alarmManager != null) {
            val incomingIds = rules.map { it.id }.toSet()
            for (old in existingRules) {
                if (!incomingIds.contains(old.id)) {
                    alarmManager.cancel(buildAlarmPendingIntent(context, old))
                }
            }
        }

        val jsonArray = JSONArray()
        for (rule in rules) {
            val obj = JSONObject().apply {
                put("id", rule.id)
                put("title", rule.title)
                put("amount", rule.amount)
                put("dayOfMonth", rule.dayOfMonth)
                put("autoPost", rule.autoPost)
            }
            jsonArray.put(obj)
        }

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val saved = prefs.edit().putString(KEY_ACTIVE_RULES, jsonArray.toString()).commit()

        for (rule in rules) {
            scheduleRule(context, rule)
        }
        return saved
    }

    fun rescheduleAll(context: Context) {
        for (rule in loadRules(context)) {
            scheduleRule(context, rule)
        }
    }

    fun scheduleRule(
        context: Context,
        rule: RecurringAlarmRule,
        nowMillis: Long = System.currentTimeMillis(),
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return
        val triggerAt = computeNextTriggerMillis(rule.dayOfMonth, nowMillis)
        val pendingIntent = buildAlarmPendingIntent(context, rule)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAt,
                pendingIntent,
            )
        } else {
            alarmManager.set(
                AlarmManager.RTC_WAKEUP,
                triggerAt,
                pendingIntent,
            )
        }
    }

    fun computeNextTriggerMillis(
        dayOfMonth: Int,
        nowMillis: Long = System.currentTimeMillis(),
    ): Long {
        val safeDay = dayOfMonth.coerceIn(1, 31)
        val candidate = Calendar.getInstance().apply {
            timeInMillis = nowMillis
            set(Calendar.DAY_OF_MONTH, 1)
            set(Calendar.HOUR_OF_DAY, DEFAULT_HOUR)
            set(Calendar.MINUTE, DEFAULT_MINUTE)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            val maxDay = getActualMaximum(Calendar.DAY_OF_MONTH)
            set(Calendar.DAY_OF_MONTH, min(safeDay, maxDay))
        }

        if (candidate.timeInMillis <= nowMillis) {
            candidate.set(Calendar.DAY_OF_MONTH, 1)
            candidate.add(Calendar.MONTH, 1)
            val nextMaxDay = candidate.getActualMaximum(Calendar.DAY_OF_MONTH)
            candidate.set(Calendar.DAY_OF_MONTH, min(safeDay, nextMaxDay))
        }

        return candidate.timeInMillis
    }

    fun loadRules(context: Context): List<RecurringAlarmRule> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_ACTIVE_RULES, null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            val result = mutableListOf<RecurringAlarmRule>()
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val id = obj.optInt("id", -1)
                if (id <= 0) continue
                result.add(
                    RecurringAlarmRule(
                        id = id,
                        title = obj.optString("title", "Transaksi Rutin"),
                        amount = obj.optLong("amount", 0L),
                        dayOfMonth = obj.optInt("dayOfMonth", 1).coerceIn(1, 31),
                        autoPost = obj.optBoolean("autoPost", false),
                    ),
                )
            }
            result
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun formatRupiah(amount: Long): String {
        val formatter = NumberFormat.getIntegerInstance(Locale("in", "ID"))
        return "Rp ${formatter.format(amount)}"
    }

    private fun buildAlarmPendingIntent(
        context: Context,
        rule: RecurringAlarmRule,
    ): PendingIntent {
        val intent = Intent(context, ArthaRecurringAlarmReceiver::class.java).apply {
            action = ACTION_RECURRING_REMINDER
            putExtra(EXTRA_RULE_ID, rule.id)
            putExtra(EXTRA_RULE_TITLE, rule.title)
            putExtra(EXTRA_RULE_AMOUNT, rule.amount)
            putExtra(EXTRA_RULE_DAY_OF_MONTH, rule.dayOfMonth)
            putExtra(EXTRA_RULE_AUTO_POST, rule.autoPost)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE_BASE + rule.id,
            intent,
            flags,
        )
    }
}
