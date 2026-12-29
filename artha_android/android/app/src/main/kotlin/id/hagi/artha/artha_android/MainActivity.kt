package id.hagi.artha.artha_android

import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val THEME_CHANNEL = "id.hagi.artha/theme"
    }

    private var openPendingInboxFlag = false
    private var notificationBridgeHandler: NotificationBridgeHandler? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ArthaLocalNotifier.ensureChannels(this)
        captureOpenPendingInboxIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureOpenPendingInboxIntent(intent)
    }

    private fun captureOpenPendingInboxIntent(incomingIntent: Intent?) {
        if (incomingIntent == null) return
        val cancelNotifId = incomingIntent.getIntExtra(
            ArthaLocalNotifier.EXTRA_CANCEL_NOTIFICATION_ID,
            -1,
        )
        if (cancelNotifId > 0) {
            ArthaLocalNotifier.cancelNotification(this, cancelNotifId)
            incomingIntent.removeExtra(ArthaLocalNotifier.EXTRA_CANCEL_NOTIFICATION_ID)
        }
        if (incomingIntent.hasExtra(ArthaLocalNotifier.EXTRA_TARGET_EVENT_ID)) {
            incomingIntent.removeExtra(ArthaLocalNotifier.EXTRA_TARGET_EVENT_ID)
        }
        if (incomingIntent.getBooleanExtra(ArthaLocalNotifier.EXTRA_OPEN_PENDING_INBOX, false)) {
            openPendingInboxFlag = true
            incomingIntent.removeExtra(ArthaLocalNotifier.EXTRA_OPEN_PENDING_INBOX)
        }
    }

    private fun consumeOpenPendingInboxFlag(): Boolean {
        val flag = openPendingInboxFlag
        openPendingInboxFlag = false
        return flag
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, THEME_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "setApplicationNightMode") {
                    val modeName = call.argument<String>("mode")
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val uiModeManager =
                            getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
                        val nightMode = when (modeName) {
                            "light" -> UiModeManager.MODE_NIGHT_NO
                            "dark" -> UiModeManager.MODE_NIGHT_YES
                            else -> UiModeManager.MODE_NIGHT_AUTO
                        }
                        uiModeManager.setApplicationNightMode(nightMode)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        val handler = NotificationBridgeHandler(
            activity = this,
            consumeOpenPendingInbox = ::consumeOpenPendingInboxFlag,
        )
        notificationBridgeHandler = handler
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NotificationBridgeHandler.CHANNEL_NAME,
        ).setMethodCallHandler(handler)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ArthaSecureStorageHandler.CHANNEL_NAME,
        ).setMethodCallHandler(ArthaSecureStorageHandler(applicationContext))
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (notificationBridgeHandler?.onRequestPermissionsResult(requestCode) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
}
