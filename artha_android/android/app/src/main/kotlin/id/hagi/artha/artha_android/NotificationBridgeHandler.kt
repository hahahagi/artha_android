package id.hagi.artha.artha_android

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class NotificationBridgeHandler(
    private val context: Context,
) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "id.artha.app/notifications"
        private const val ENABLED_NOTIFICATION_LISTENERS = "enabled_notification_listeners"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isPermissionGranted" -> {
                result.success(isNotificationListenerEnabled())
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
                result.success(ArthaNotificationListener.setEnabledPackages(context, packages))
            }

            "drainBufferedEvents" -> {
                result.success(ArthaNotificationListener.drainEvents(context))
            }

            else -> result.notImplemented()
        }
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
