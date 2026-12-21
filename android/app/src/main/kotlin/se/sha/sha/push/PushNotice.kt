package se.sha.sha.push

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import se.sha.sha.R

/**
 * The one notice SHA shows when the app is closed (F35, 0024): only the
 * words "Nytt meddelande" (or "New message"), never a name, text, count or
 * contact. Nothing on the lock screen (VISIBILITY_SECRET, the owner's answer
 * 6), the same id every time, and a tap opens SHA, where the app lock asks
 * as usual. Taken away when SHA opens, when notifications are turned off,
 * at "Radera alla chattar" and when the identity is reset.
 */
object PushNotice {
    private const val CHANNEL = "sha_new_messages"
    private const val ID = 1

    /**
     * True while SHA is in front (MainActivity): then the app fetches by
     * itself, and no notice is shown over it.
     */
    @Volatile
    var inFront = false

    fun title(language: String): String =
        if (language == "en") "New message" else "Nytt meddelande"

    private fun channelName(language: String): String =
        if (language == "en") "New messages" else "Nya meddelanden"

    fun show(context: Context, language: String) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val channel = NotificationChannel(CHANNEL, channelName(language), NotificationManager.IMPORTANCE_DEFAULT)
        channel.lockscreenVisibility = Notification.VISIBILITY_SECRET
        manager.createNotificationChannel(channel)
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        val tap = PendingIntent.getActivity(
            context,
            0,
            open,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notice = Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_sha)
            .setContentTitle(title(language))
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setVisibility(Notification.VISIBILITY_SECRET)
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build()
        try {
            manager.notify(ID, notice)
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS was taken back: nothing is shown.
        }
    }

    fun cancel(context: Context) {
        context.getSystemService(NotificationManager::class.java)?.cancel(ID)
    }
}
