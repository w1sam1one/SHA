package se.sha.sha.push

import android.Manifest
import android.app.Activity
import android.app.BroadcastOptions
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

/**
 * Notifications when the app is closed (F35, 0024): the app's own code for
 * UnifiedPush AND_3 (B1, no library), and the permission to show them.
 *
 * - `distributors`: the apps that take UnifiedPush registrations (ntfy).
 * - `status`: on, the endpoint, the distributor and the last failure.
 * - `register`: turns them on with the distributor and language given, or
 *   registers again with the same token (AND_3: "from time to time").
 *   The endpoint comes later to [PushReceiver]; ask `status`.
 * - `unregister`: off. The distributor is told, and the notice goes.
 * - `canNotify`, `askPermission`: POST_NOTIFICATIONS (Android 13 and later).
 * - `clearNotice`: the notice goes.
 *
 * Errors give a fixed code only.
 */
class PushChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val context: Context = activity.applicationContext
    private var asking: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "distributors" -> result.success(distributors())
                "status" -> result.success(status())
                "register" -> {
                    val distributor = call.argument<String>("distributor")
                    val language = call.argument<String>("language")
                    if (distributor == null || distributor !in distributors() ||
                        (language != "sv" && language != "en")
                    ) {
                        result.error(INVALID, null, null)
                        return
                    }
                    register(distributor, language)
                    result.success(null)
                }
                "unregister" -> {
                    unregister()
                    result.success(null)
                }
                "canNotify" -> result.success(canNotify())
                "askPermission" -> askPermission(result)
                "clearNotice" -> {
                    PushNotice.cancel(context)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error(UNAVAILABLE, null, null)
        }
    }

    private fun distributors(): List<String> {
        @Suppress("DEPRECATION") // the ResolveInfoFlags form needs API 33
        val found = context.packageManager.queryBroadcastReceivers(Intent(PushReceiver.ACTION_REGISTER), 0)
        return found.mapNotNull { it.activityInfo?.packageName }
            .filter { it != context.packageName }
            .distinct()
            .sorted()
    }

    private fun status(): Map<String, Any?> {
        val store = PushStore(context)
        return mapOf(
            "on" to (store.token != null),
            "distributor" to store.distributor,
            "endpoint" to store.endpoint,
            "failed" to store.failed,
            "language" to store.language,
        )
    }

    private fun register(distributor: String, language: String) {
        val store = PushStore(context)
        // Another distributor than before: the old one is let go first.
        val old = store.distributor
        if (store.token != null && old != null && old != distributor) unregister()
        val token = store.token ?: UUID.randomUUID().toString()
        store.token = token
        store.distributor = distributor
        store.language = language
        store.failed = null
        PushStore.setComponents(context, true)
        send(Intent(PushReceiver.ACTION_REGISTER).setPackage(distributor).putExtra(PushReceiver.EXTRA_TOKEN, token))
    }

    private fun unregister() {
        val store = PushStore(context)
        val token = store.token
        val distributor = store.distributor
        store.clear()
        PushNotice.cancel(context)
        PushStore.setComponents(context, false)
        if (token != null && distributor != null) {
            send(Intent(PushReceiver.ACTION_UNREGISTER).setPackage(distributor).putExtra(PushReceiver.EXTRA_TOKEN, token))
        }
    }

    /**
     * AND_3: from Android 14 the app shares its identity with the broadcast;
     * before that it sends an immutable PendingIntent the distributor reads
     * the package name from.
     */
    private fun send(intent: Intent) {
        if (Build.VERSION.SDK_INT >= 34) {
            val options = BroadcastOptions.makeBasic().setShareIdentityEnabled(true)
            context.sendBroadcast(intent, null, options.toBundle())
        } else {
            val dummy = Intent("org.unifiedpush.dummy_app").setPackage("org.unifiedpush.dummy_app")
            intent.putExtra(
                PushReceiver.EXTRA_PI,
                PendingIntent.getBroadcast(context, 0, dummy, PendingIntent.FLAG_IMMUTABLE),
            )
            context.sendBroadcast(intent)
        }
    }

    private fun canNotify(): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return false
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
    }

    private fun askPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || canNotify()) {
            result.success(canNotify())
            return
        }
        if (asking != null) {
            result.error(BUSY, null, null)
            return
        }
        asking = result
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST)
    }

    /** True if the answer was this channel's. */
    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        val result = asking ?: return true
        asking = null
        result.success(canNotify())
        return true
    }

    companion object {
        const val NAME = "se.sha.sha/push"
        private const val REQUEST = 0x5AF2
        private const val INVALID = "invalid"
        private const val BUSY = "busy"
        private const val UNAVAILABLE = "unavailable"
    }
}
