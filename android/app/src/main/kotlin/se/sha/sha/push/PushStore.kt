package se.sha.sha.push

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/**
 * What SHA keeps for notifications when the app is closed (F35, 0024): the
 * connection token for the distributor (UnifiedPush AND_3, "Connection
 * Token"), which distributor it is, the endpoint it gave, and the language
 * of the notice. Kept in the app's own private storage, not in the vault:
 * the receiver must read the token while the phone is locked (0024, question
 * 38 to the crypto expert). OGRANSKAT (0024).
 *
 * Notifications are on exactly when there is a token. Nothing here is a key,
 * and no message, name or mailbox is ever kept here.
 */
class PushStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences(NAME, Context.MODE_PRIVATE)

    var token: String?
        get() = prefs.getString(TOKEN, null)
        set(value) = prefs.edit().putString(TOKEN, value).apply()

    var distributor: String?
        get() = prefs.getString(DISTRIBUTOR, null)
        set(value) = prefs.edit().putString(DISTRIBUTOR, value).apply()

    var endpoint: String?
        get() = prefs.getString(ENDPOINT, null)
        set(value) = prefs.edit().putString(ENDPOINT, value).apply()

    /** The reason of the last REGISTRATION_FAILED, until the next try. */
    var failed: String?
        get() = prefs.getString(FAILED, null)
        set(value) = prefs.edit().putString(FAILED, value).apply()

    /** "sv" or "en", from the app's language when notifications were turned on. */
    var language: String
        get() = prefs.getString(LANGUAGE, null) ?: "sv"
        set(value) = prefs.edit().putString(LANGUAGE, value).apply()

    /** Notifications off: everything goes, except the last failure. */
    fun clear() {
        prefs.edit().remove(TOKEN).remove(DISTRIBUTOR).remove(ENDPOINT).apply()
    }

    companion object {
        private const val NAME = "sha_push"
        private const val TOKEN = "token"
        private const val DISTRIBUTOR = "distributor"
        private const val ENDPOINT = "endpoint"
        private const val FAILED = "failed"
        private const val LANGUAGE = "language"

        /**
         * The receiver and the service other apps can reach are off in the
         * manifest, and on only while notifications are (0024, question 38).
         */
        fun setComponents(context: Context, on: Boolean) {
            for (component in listOf(PushReceiver::class.java, PushRaiseService::class.java)) {
                context.packageManager.setComponentEnabledSetting(
                    ComponentName(context, component),
                    if (on) {
                        PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    } else {
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                    },
                    // Without it, Android ends the app's process.
                    PackageManager.DONT_KILL_APP,
                )
            }
        }
    }
}
