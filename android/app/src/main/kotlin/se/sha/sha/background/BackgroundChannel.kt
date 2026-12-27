package se.sha.sha.background

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The check in the background (F37, 0030 (M1)) as the app turns it on and
 * off, with Android's own job scheduler and no library.
 *
 * - `status`: on, and how often.
 * - `enable`: saves the state and asks Android to run [BackgroundJob] every
 *   `minutes` (15 or more), with any network, also after a restart of the
 *   phone. Android decides when it really runs.
 * - `saveState`: a new state, and the notice's language, from the app while
 *   the check is on.
 * - `disable`: the job, the saved state and the notice go.
 * - `canNotify`, `askPermission`: POST_NOTIFICATIONS (Android 13 and later).
 * - `clearNotice`: the notice goes.
 *
 * There is no call that gives the saved state back to the app (0030, "Egna
 * markörer"). Errors give a fixed code only.
 */
class BackgroundChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val context: Context = activity.applicationContext
    private var asking: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "status" -> {
                    val store = BackgroundStore(context)
                    // Android drops the job when the app is force-stopped:
                    // it is asked for again when the app is opened.
                    if (store.on && pending() == null) schedule(store.minutes)
                    result.success(mapOf("on" to store.on, "minutes" to store.minutes))
                }
                "enable" -> {
                    val minutes = call.argument<Int>("minutes")
                    val language = call.argument<String>("language")
                    val state = call.argument<String>("state")
                    if (minutes == null || minutes < BackgroundStore.MIN_MINUTES ||
                        minutes > BackgroundStore.MAX_MINUTES ||
                        (language != "sv" && language != "en") ||
                        state.isNullOrEmpty() || state.length > MAX_STATE
                    ) {
                        result.error(INVALID, null, null)
                        return
                    }
                    if (!schedule(minutes)) {
                        result.error(UNAVAILABLE, null, null)
                        return
                    }
                    BackgroundStore(context).enable(minutes, language, state)
                    result.success(null)
                }
                "saveState" -> {
                    val state = call.argument<String>("state")
                    val language = call.argument<String>("language")
                    if (state.isNullOrEmpty() || state.length > MAX_STATE ||
                        (language != "sv" && language != "en")
                    ) {
                        result.error(INVALID, null, null)
                        return
                    }
                    BackgroundStore(context).saveFromApp(state, language)
                    result.success(null)
                }
                "disable" -> {
                    disable(context)
                    result.success(null)
                }
                "canNotify" -> result.success(canNotify())
                "askPermission" -> askPermission(result)
                "clearNotice" -> {
                    NewMessageNotice.cancel(context)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error(UNAVAILABLE, null, null)
        }
    }

    private fun pending(): JobInfo? =
        context.getSystemService(JobScheduler::class.java)?.getPendingJob(BackgroundJob.JOB_ID)

    private fun schedule(minutes: Int): Boolean {
        val scheduler = context.getSystemService(JobScheduler::class.java) ?: return false
        val job = JobInfo.Builder(BackgroundJob.JOB_ID, ComponentName(context, BackgroundJob::class.java))
            .setPeriodic(minutes * 60_000L)
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setPersisted(true)
            .build()
        return scheduler.schedule(job) == JobScheduler.RESULT_SUCCESS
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
        const val NAME = "se.sha.sha/background"
        private const val REQUEST = 0x5AF3
        private const val INVALID = "invalid"
        private const val BUSY = "busy"
        private const val UNAVAILABLE = "unavailable"

        /** Far above any real state: about 100 characters a mailbox. */
        private const val MAX_STATE = 4 shl 20

        fun disable(context: Context) {
            context.getSystemService(JobScheduler::class.java)?.cancel(BackgroundJob.JOB_ID)
            BackgroundStore(context).clear()
            NewMessageNotice.cancel(context)
        }
    }
}
