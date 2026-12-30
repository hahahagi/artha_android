package id.hagi.artha.artha_android

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class NotificationBridgeHandler(
    private val activity: Activity,
    private val consumeOpenPendingInbox: () -> Boolean,
) : MethodChannel.MethodCallHandler {
    private val context: Context = activity.applicationContext
    private var pendingPermissionResult: MethodChannel.Result? = null

    companion object {
        private const val TAG = "ArthaNotifBridge"
        const val CHANNEL_NAME = "id.artha.app/notifications"
        const val REQ_POST_NOTIFICATIONS = 9001
        private const val ENABLED_NOTIFICATION_LISTENERS = "enabled_notification_listeners"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isPermissionGranted" -> {
                val granted = isNotificationListenerEnabled()
                if (granted) {
                    requestListenerRebind()
                }
                result.success(granted)
            }

            "openNotificationListenerSettings" -> {
                result.success(openSettings(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)))
            }

            "openAppDetailsSettings" -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:${context.packageName}")
                }
                result.success(openSettings(intent))
            }

            "setEnabledPackages" -> {
                val rawPackages = call.argument<List<*>>("packages") ?: emptyList<Any?>()
                val packages = rawPackages.filterIsInstance<String>()
                val saved = ArthaNotificationListener.setEnabledPackages(context, packages)
                Log.d(TAG, "setEnabledPackages count=${packages.size} saved=$saved")
                if (saved) {
                    requestListenerRebind()
                }
                result.success(saved)
            }

            "getInstalledLauncherApps" -> {
                result.success(queryInstalledLauncherApps())
            }

            "getCustomAllowedPackages" -> {
                val packages = ArthaNotificationListener.getCustomAllowedPackages(context)
                    .toList()
                    .sorted()
                result.success(packages)
            }

            "setCustomAllowedPackages" -> {
                val rawPackages = call.argument<List<*>>("packages") ?: emptyList<Any?>()
                val packages = rawPackages.filterIsInstance<String>()
                val saved = ArthaNotificationListener.setCustomAllowedPackages(context, packages)
                Log.d(TAG, "setCustomAllowedPackages count=${packages.size} saved=$saved")
                if (saved) {
                    requestListenerRebind()
                }
                result.success(saved)
            }

            "getFilterPromoEnabled" -> {
                result.success(ArthaNotificationListener.getFilterPromoEnabled(context))
            }

            "setFilterPromoEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: true
                val saved = ArthaNotificationListener.setFilterPromoEnabled(context, enabled)
                Log.d(TAG, "setFilterPromoEnabled enabled=$enabled saved=$saved")
                result.success(saved)
            }

            "drainBufferedEvents" -> {
                result.success(ArthaNotificationListener.drainEvents(context))
            }

            "isPostNotificationGranted" -> {
                result.success(ArthaLocalNotifier.isPostNotificationGranted(context))
            }

            "requestPostNotificationPermission" -> {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                    result.success(true)
                    return
                }
                if (ArthaLocalNotifier.isPostNotificationGranted(context)) {
                    result.success(true)
                    return
                }
                pendingPermissionResult?.success(false)
                pendingPermissionResult = result
                activity.requestPermissions(
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQ_POST_NOTIFICATIONS,
                )
            }

            "syncRecurringAlarms" -> {
                val rawRules = call.argument<List<*>>("rules") ?: emptyList<Any?>()
                val rules = rawRules.mapNotNull { item ->
                    val map = item as? Map<*, *> ?: return@mapNotNull null
                    val id = (map["id"] as? Number)?.toInt() ?: return@mapNotNull null
                    if (id <= 0) return@mapNotNull null
                    val title = (map["title"] as? String)?.trim().orEmpty()
                        .ifEmpty { "Transaksi Rutin" }
                    val amount = (map["amount"] as? Number)?.toLong() ?: 0L
                    val dayOfMonth = ((map["dayOfMonth"] as? Number)?.toInt() ?: 1).coerceIn(1, 31)
                    val autoPost = (map["autoPost"] as? Boolean) ?: false
                    RecurringAlarmRule(
                        id = id,
                        title = title,
                        amount = amount,
                        dayOfMonth = dayOfMonth,
                        autoPost = autoPost,
                    )
                }
                result.success(ArthaRecurringAlarmScheduler.syncRules(context, rules))
            }

            "consumeOpenPendingInboxFlag" -> {
                result.success(consumeOpenPendingInbox())
            }

            "clearPendingCaptureNotifications" -> {
                ArthaLocalNotifier.cancelAllPendingCaptureNotifications(context)
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQ_POST_NOTIFICATIONS) return false
        val pending = pendingPermissionResult ?: return false
        pendingPermissionResult = null
        pending.success(ArthaLocalNotifier.isPostNotificationGranted(context))
        return true
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val enabled = Settings.Secure.getString(
            context.contentResolver,
            ENABLED_NOTIFICATION_LISTENERS,
        ) ?: return false
        return enabled.split(':').any { entry ->
            val component = ComponentName.unflattenFromString(entry)
            component?.packageName == context.packageName
        }
    }

    private fun requestListenerRebind() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        if (!isNotificationListenerEnabled()) return
        try {
            val component = ComponentName(context, ArthaNotificationListener::class.java)
            NotificationListenerService.requestRebind(component)
            Log.d(TAG, "requestRebind requested for ${component.flattenToShortString()}")
        } catch (e: Exception) {
            Log.e(TAG, "requestRebind failed", e)
        }
    }

    private fun queryInstalledLauncherApps(): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val pm = context.packageManager
        val resolveInfos = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(intent, 0)
            }
        } catch (e: Exception) {
            Log.e(TAG, "queryInstalledLauncherApps failed", e)
            return emptyList()
        }

        val appsByPackage = linkedMapOf<String, String>()
        for (info in resolveInfos) {
            val pkg = info.activityInfo?.packageName?.trim().orEmpty()
            if (pkg.isEmpty() || pkg == context.packageName) continue
            if (appsByPackage.containsKey(pkg)) continue
            val label = try {
                info.loadLabel(pm).toString().trim()
            } catch (_: Exception) {
                pkg
            }.ifEmpty { pkg }
            appsByPackage[pkg] = label
        }

        return appsByPackage.entries
            .sortedWith(compareBy({ it.value.lowercase() }, { it.key }))
            .map { mapOf("packageName" to it.key, "appName" to it.value) }
    }

    private fun openSettings(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }
}
