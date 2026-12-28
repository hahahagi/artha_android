package id.hagi.artha.artha_android

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class ArthaRecurringAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        when (action) {
            Intent.ACTION_BOOT_COMPLETED -> {
                ArthaRecurringAlarmScheduler.rescheduleAll(context)
            }

            ArthaRecurringAlarmScheduler.ACTION_RECURRING_REMINDER -> {
                val ruleId = intent.getIntExtra(ArthaRecurringAlarmScheduler.EXTRA_RULE_ID, -1)
                if (ruleId <= 0) return
                val title = intent.getStringExtra(ArthaRecurringAlarmScheduler.EXTRA_RULE_TITLE)
                    ?.takeIf { it.isNotBlank() } ?: "Transaksi Rutin"
                val amount = intent.getLongExtra(ArthaRecurringAlarmScheduler.EXTRA_RULE_AMOUNT, 0L)
                val dayOfMonth = intent
                    .getIntExtra(ArthaRecurringAlarmScheduler.EXTRA_RULE_DAY_OF_MONTH, 1)
                    .coerceIn(1, 31)
                val autoPost = intent.getBooleanExtra(
                    ArthaRecurringAlarmScheduler.EXTRA_RULE_AUTO_POST,
                    false,
                )

                ArthaLocalNotifier.showRecurringReminderNotification(
                    context = context,
                    ruleId = ruleId,
                    title = title,
                    amountFormatted = ArthaRecurringAlarmScheduler.formatRupiah(amount),
                    autoPost = autoPost,
                )

                // Automatically schedule the next month's reminder.
                val nextRule = RecurringAlarmRule(
                    id = ruleId,
                    title = title,
                    amount = amount,
                    dayOfMonth = dayOfMonth,
                    autoPost = autoPost,
                )
                // Advance anchor by 1 minute so computeNextTriggerMillis moves to next month.
                ArthaRecurringAlarmScheduler.scheduleRule(
                    context = context,
                    rule = nextRule,
                    nowMillis = System.currentTimeMillis() + 60_000L,
                )
            }
        }
    }
}
